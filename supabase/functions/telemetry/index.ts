// SkyPatch Edge Function: /telemetry
// Accepts batched device telemetry events, runs Fleet Crash-Guard evaluation,
// auto-pauses unhealthy rollouts, and fires free Slack/Discord webhook alerts.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

interface TelemetryEventInput {
  release_id: string;
  device_hash: string;
  event_type: "download" | "apply_success" | "boot_healthy" | "rollback_crash";
  app_version: string;
  metadata?: Record<string, unknown>;
}

async function sendWebhookAlert(webhookUrl: string, payload: Record<string, unknown>) {
  const message =
    `🚨 *SkyPatch Crash-Guard Alert*\n` +
    `Release \`${payload.release_id}\` auto-paused!\n` +
    `Crash rate: *${payload.crash_pct}%* (threshold: ${payload.threshold_pct}%, ` +
    `${payload.crashes}/${payload.total_boots} boots)`;

  const body = webhookUrl.includes("discord.com")
    ? { content: message }
    : { text: message };

  await fetch(webhookUrl, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const fallbackWebhook = Deno.env.get("SKYPATCH_ALERT_WEBHOOK_URL") ?? "";
    const admin = createClient(supabaseUrl, serviceRoleKey);

    const { events } = (await req.json()) as { events: TelemetryEventInput[] };
    if (!Array.isArray(events) || events.length === 0) {
      return new Response(JSON.stringify({ error: "events array is required" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const sanitized = events.slice(0, 200).map((e) => ({
      release_id: e.release_id,
      device_hash: e.device_hash,
      event_type: e.event_type,
      app_version: e.app_version,
      metadata: e.metadata ?? {},
    }));

    const { error: insErr } = await admin.from("telemetry_events").insert(sanitized);
    if (insErr) throw insErr;

    const impactedReleaseIds = [
      ...new Set(
        sanitized
          .filter((e) => e.event_type === "rollback_crash")
          .map((e) => e.release_id)
      ),
    ];

    const guardResults: Record<string, unknown>[] = [];
    for (const releaseId of impactedReleaseIds) {
      const { data: result } = await admin.rpc("evaluate_crash_guard", {
        p_release_id: releaseId,
      });
      if (result) {
        guardResults.push(result);
        if (result.auto_paused) {
          const { data: rel } = await admin
            .from("releases")
            .select("apps(organizations(alert_webhook_url))")
            .eq("id", releaseId)
            .single();

          const orgWebhook =
            (rel as any)?.apps?.organizations?.alert_webhook_url || fallbackWebhook;
          if (orgWebhook) {
            await sendWebhookAlert(orgWebhook, result);
          }
        }
      }
    }

    return new Response(
      JSON.stringify({
        accepted: sanitized.length,
        crash_guard: guardResults,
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

