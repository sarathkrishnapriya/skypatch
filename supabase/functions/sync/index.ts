// SkyPatch Edge Function: /sync
// Evaluates active rollouts, targeting rules, deterministic bucket percentage,
// min_app_version compatibility, and optional QR QA preview token.
// Returns the signed manifest + merged feature flags for the client SDK.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { compareSemver, computeRolloutBucket } from "../_shared/canonical.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

interface SyncRequest {
  app_id: string;
  platform: "flutter" | "react_native" | "ios" | "android";
  channel?: "dev" | "staging" | "beta" | "production";
  app_version: string;
  device_hash: string;
  current_release_id?: string | null;
  country?: string;
  os_version?: string;
  tenant?: string;
  preview_release_id?: string | null;
}

function matchesTargetRules(
  rules: Record<string, unknown> | null | undefined,
  req: SyncRequest
): boolean {
  if (!rules || Object.keys(rules).length === 0) return true;

  const deviceIds = rules.device_ids as string[] | undefined;
  if (Array.isArray(deviceIds) && deviceIds.length > 0) {
    if (!deviceIds.includes(req.device_hash)) return false;
  }

  const countries = rules.countries as string[] | undefined;
  if (Array.isArray(countries) && countries.length > 0) {
    if (!req.country || !countries.includes(req.country)) return false;
  }

  const tenants = rules.tenants as string[] | undefined;
  if (Array.isArray(tenants) && tenants.length > 0) {
    if (!req.tenant || !tenants.includes(req.tenant)) return false;
  }

  const minOs = rules.min_os_version as string | undefined;
  if (minOs && req.os_version && compareSemver(req.os_version, minOs) < 0) {
    return false;
  }

  return true;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const admin = createClient(supabaseUrl, serviceRoleKey);

    const body = (await req.json()) as SyncRequest;
    const channel = body.channel ?? "production";

    // Always include current feature flags.
    const { data: flagsRows } = await admin
      .from("feature_flags")
      .select("key, value, enabled")
      .eq("app_id", body.app_id);

    const featureFlags: Record<string, boolean> = {};
    for (const f of flagsRows ?? []) {
      featureFlags[f.key] = Boolean(f.enabled);
    }

    // QR QA Preview shortcut: serve a specific release directly for testing.
    if (body.preview_release_id) {
      const { data: preview } = await admin
        .from("releases")
        .select("*")
        .eq("id", body.preview_release_id)
        .eq("app_id", body.app_id)
        .single();

      if (preview) {
        return new Response(
          JSON.stringify({
            update_available: true,
            preview: true,
            manifest: preview.manifest_json,
            feature_flags: featureFlags,
          }),
          { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }
    }

    const { data: rollouts, error: rErr } = await admin
      .from("rollouts")
      .select("*, releases!inner(*)")
      .eq("channel", channel)
      .eq("is_active", true)
      .eq("releases.app_id", body.app_id)
      .eq("releases.status", "approved")
      .order("updated_at", { ascending: false });

    if (rErr) throw rErr;

    for (const rollout of rollouts ?? []) {
      const rel = rollout.releases;
      if (compareSemver(body.app_version, rel.min_app_version) < 0) continue;
      if (!matchesTargetRules(rollout.target_rules, body)) continue;

      const bucket = await computeRolloutBucket(body.device_hash, rel.id);
      if (bucket >= rollout.percentage) continue;

      if (body.current_release_id === rel.id) {
        return new Response(
          JSON.stringify({
            update_available: false,
            up_to_date: true,
            release_id: rel.id,
            feature_flags: featureFlags,
          }),
          { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      const manifest = {
        ...(rel.manifest_json as Record<string, unknown>),
        feature_flags: {
          ...((rel.manifest_json as Record<string, unknown>).feature_flags as Record<string, boolean> | undefined ?? {}),
          ...featureFlags,
        },
        rollout: {
          percentage: rollout.percentage,
          crash_threshold_pct: rollout.crash_threshold_pct,
          boot_healthy_timeout_ms: 4000,
        },
      };

      return new Response(
        JSON.stringify({
          update_available: true,
          preview: false,
          bucket,
          manifest,
          feature_flags: featureFlags,
        }),
        { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    return new Response(
      JSON.stringify({
        update_available: false,
        manifest: null,
        feature_flags: featureFlags,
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

