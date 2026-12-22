// SkyPatch Edge Function: /billing-webhook
// Supports both Razorpay (X-Razorpay-Signature) and Stripe (Stripe-Signature)
// HMAC-SHA256 webhook verification with zero external dependencies (WebCrypto).
// Updates public.organizations.plan & monthly_download_limit and records an audit log.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const PLAN_LIMITS: Record<string, number> = {
  free: 25_000,
  starter: 250_000,
  pro: 1_000_000,
  team: 5_000_000,
  enterprise: 999_999_999,
};

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type, x-razorpay-signature, stripe-signature",
};

function toHex(bytes: Uint8Array): string {
  return Array.from(bytes)
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

function timingSafeEqualHex(a: string, b: string): boolean {
  const normA = a.toLowerCase();
  const normB = b.toLowerCase();
  if (normA.length !== normB.length) return false;
  let diff = 0;
  for (let i = 0; i < normA.length; i++) {
    diff |= normA.charCodeAt(i) ^ normB.charCodeAt(i);
  }
  return diff === 0;
}

async function hmacSha256Hex(secret: string, message: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"]
  );
  const sig = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(message));
  return toHex(new Uint8Array(sig));
}

async function verifyRazorpaySignature(
  rawBody: string,
  signatureHeader: string,
  secret: string
): Promise<boolean> {
  const expected = await hmacSha256Hex(secret, rawBody);
  return timingSafeEqualHex(expected, signatureHeader.trim());
}

async function verifyStripeSignature(
  rawBody: string,
  stripeHeader: string,
  secret: string
): Promise<boolean> {
  const parts = stripeHeader.split(",").reduce<Record<string, string>>((acc, item) => {
    const [k, v] = item.split("=", 2);
    if (k && v) acc[k.trim()] = v.trim();
    return acc;
  }, {});
  const timestamp = parts.t;
  const v1 = parts.v1;
  if (!timestamp || !v1) return false;
  const expected = await hmacSha256Hex(secret, `${timestamp}.${rawBody}`);
  return timingSafeEqualHex(expected, v1);
}

interface ParsedPlanEvent {
  provider: "razorpay" | "stripe";
  eventType: string;
  orgId: string | null;
  plan: string | null;
}

function parseRazorpayEvent(payload: Record<string, unknown>): ParsedPlanEvent {
  const eventType = String(payload.event ?? "unknown");
  const pl = (payload.payload as Record<string, any> | undefined) ?? {};
  const entity =
    pl.subscription?.entity ?? pl.payment?.entity ?? pl.order?.entity ?? {};
  const notes = (entity.notes as Record<string, unknown> | undefined) ?? {};
  const cancelled =
    eventType === "subscription.cancelled" || eventType === "subscription.halted";

  return {
    provider: "razorpay",
    eventType,
    orgId: notes.org_id ? String(notes.org_id) : null,
    plan: cancelled ? "free" : notes.plan ? String(notes.plan).toLowerCase() : null,
  };
}

function parseStripeEvent(payload: Record<string, unknown>): ParsedPlanEvent {
  const eventType = String(payload.type ?? "unknown");
  const obj = ((payload.data as Record<string, any> | undefined)?.object ?? {}) as Record<
    string,
    any
  >;
  const metadata = (obj.metadata as Record<string, unknown> | undefined) ?? {};
  const cancelled = eventType === "customer.subscription.deleted";

  return {
    provider: "stripe",
    eventType,
    orgId: metadata.org_id ? String(metadata.org_id) : null,
    plan: cancelled ? "free" : metadata.plan ? String(metadata.plan).toLowerCase() : null,
  };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const razorpaySecret = Deno.env.get("RAZORPAY_WEBHOOK_SECRET") ?? "";
    const stripeSecret = Deno.env.get("STRIPE_WEBHOOK_SECRET") ?? "";

    const rawBody = await req.text();
    const razorpaySig = req.headers.get("x-razorpay-signature");
    const stripeSig = req.headers.get("stripe-signature");

    let parsed: ParsedPlanEvent;
    if (razorpaySig) {
      if (!razorpaySecret) {
        return new Response(JSON.stringify({ error: "RAZORPAY_WEBHOOK_SECRET not configured" }), {
          status: 500,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      const ok = await verifyRazorpaySignature(rawBody, razorpaySig, razorpaySecret);
      if (!ok) {
        return new Response(JSON.stringify({ error: "Invalid Razorpay signature" }), {
          status: 401,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      parsed = parseRazorpayEvent(JSON.parse(rawBody));
    } else if (stripeSig) {
      if (!stripeSecret) {
        return new Response(JSON.stringify({ error: "STRIPE_WEBHOOK_SECRET not configured" }), {
          status: 500,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      const ok = await verifyStripeSignature(rawBody, stripeSig, stripeSecret);
      if (!ok) {
        return new Response(JSON.stringify({ error: "Invalid Stripe signature" }), {
          status: 401,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      parsed = parseStripeEvent(JSON.parse(rawBody));
    } else {
      return new Response(JSON.stringify({ error: "Missing webhook signature header" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (!parsed.orgId || !parsed.plan || !(parsed.plan in PLAN_LIMITS)) {
      return new Response(
        JSON.stringify({
          ignored: true,
          reason: "Missing or unsupported org_id / plan metadata",
          event: parsed,
        }),
        { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const monthlyLimit = PLAN_LIMITS[parsed.plan];
    const admin = createClient(supabaseUrl, serviceRoleKey);

    const { error: updErr } = await admin
      .from("organizations")
      .update({
        plan: parsed.plan,
        monthly_download_limit: monthlyLimit,
      })
      .eq("id", parsed.orgId);

    if (updErr) throw updErr;

    await admin.from("audit_logs").insert({
      org_id: parsed.orgId,
      user_id: null,
      entity_table: "organizations",
      entity_id: parsed.orgId,
      action: `BILLING_${parsed.provider.toUpperCase()}_${parsed.eventType.toUpperCase()}`,
      diff_payload: {
        provider: parsed.provider,
        event: parsed.eventType,
        plan: parsed.plan,
        monthly_download_limit: monthlyLimit,
      },
    });

    return new Response(
      JSON.stringify({
        updated: true,
        provider: parsed.provider,
        event: parsed.eventType,
        org_id: parsed.orgId,
        plan: parsed.plan,
        monthly_download_limit: monthlyLimit,
      }),
      { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (err) {
    return new Response(
      JSON.stringify({ error: err instanceof Error ? err.message : String(err) }),
      { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }
});

