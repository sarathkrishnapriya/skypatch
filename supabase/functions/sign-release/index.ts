// SkyPatch Edge Function: sign-release
// Verifies Maker-Checker approval, signs the canonical manifest with Ed25519,
// publishes the immutable manifest to Cloudflare R2 via SigV4 PUT,
// and persists the signature back to public.releases.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { canonicalizeJson, sha256Hex, signEd25519Manifest } from "../_shared/canonical.ts";
import { uploadToR2 } from "../_shared/r2_sigv4.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

interface SignRequest {
  release_id: string;
  publish_to_r2?: boolean;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const signingKeyB64 = Deno.env.get("SKYPATCH_ED25519_PRIVATE_KEY_PKCS8_B64") ?? "";
    const publicKeyId = Deno.env.get("SKYPATCH_PUBLIC_KEY_ID") ?? "skypatch-ed25519-2026-01";

    const r2AccountId = Deno.env.get("R2_ACCOUNT_ID") ?? "";
    const r2Bucket = Deno.env.get("R2_BUCKET") ?? "";
    const r2AccessKeyId = Deno.env.get("R2_ACCESS_KEY_ID") ?? "";
    const r2SecretAccessKey = Deno.env.get("R2_SECRET_ACCESS_KEY") ?? "";
    const r2PublicBaseUrl = Deno.env.get("R2_PUBLIC_BASE_URL") ?? "";

    if (!supabaseUrl || !serviceRoleKey) {
      throw new Error("Missing Supabase environment variables.");
    }
    if (!signingKeyB64) {
      throw new Error("Missing SKYPATCH_ED25519_PRIVATE_KEY_PKCS8_B64 secret.");
    }

    const body = (await req.json()) as SignRequest;
    if (!body.release_id) {
      return new Response(JSON.stringify({ error: "release_id is required" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const admin = createClient(supabaseUrl, serviceRoleKey);

    const { data: release, error: relErr } = await admin
      .from("releases")
      .select("*, apps(id, platform, org_id, public_key_id)")
      .eq("id", body.release_id)
      .single();

    if (relErr || !release) {
      return new Response(JSON.stringify({ error: "Release not found" }), {
        status: 404,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // Maker-Checker guard before signing.
    if (release.status !== "approved" || !release.approved_by) {
      return new Response(
        JSON.stringify({
          error: "Release must be approved via Maker-Checker before signing.",
          status: release.status,
        }),
        { status: 409, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    if (release.created_by && release.created_by === release.approved_by) {
      return new Response(
        JSON.stringify({ error: "Approver cannot match release creator." }),
        { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const baseManifest: Record<string, unknown> = {
      ...(release.manifest_json as Record<string, unknown>),
      manifest_version: "1.0",
      app_id: release.app_id,
      platform: release.apps.platform,
      release_id: release.id,
      version_label: release.version_label,
      release_type: release.release_type,
      update_mode: release.update_mode,
      min_app_version: release.min_app_version,
      created_at: release.created_at,
      public_key_id: release.apps.public_key_id ?? publicKeyId,
    };

    const signature = await signEd25519Manifest(baseManifest, signingKeyB64);
    const signedManifest = { ...baseManifest, signature };
    const manifestCanonical = canonicalizeJson(signedManifest);
    const manifestSha256 = await sha256Hex(manifestCanonical);

    let publishedUrl: string | null = null;
    let r2Uploaded = false;
    let r2Etag: string | null = null;
    let storageProvider: "r2" | "supabase_storage" | "postgres_only" = "postgres_only";

    const objectKey = `apps/${release.app_id}/releases/${release.version_label}/manifest.json`;
    const manifestBytes = new TextEncoder().encode(JSON.stringify(signedManifest));
    const hasR2 = Boolean(
      r2AccountId && r2Bucket && r2AccessKeyId && r2SecretAccessKey && r2PublicBaseUrl
    );

    if (body.publish_to_r2 && hasR2) {
      const upload = await uploadToR2({
        config: {
          accountId: r2AccountId,
          bucket: r2Bucket,
          accessKeyId: r2AccessKeyId,
          secretAccessKey: r2SecretAccessKey,
          publicBaseUrl: r2PublicBaseUrl,
        },
        objectKey,
        body: manifestBytes,
        contentType: "application/json; charset=utf-8",
      });
      publishedUrl = upload.publicUrl;
      r2Etag = upload.etag;
      r2Uploaded = true;
      storageProvider = "r2";
    } else if (body.publish_to_r2) {
      // Zero-card MVP fallback: publish to free Supabase Storage bucket `skypatch-releases`.
      const bucketName = Deno.env.get("SUPABASE_STORAGE_BUCKET") ?? "skypatch-releases";
      const { error: storageErr } = await admin.storage
        .from(bucketName)
        .upload(objectKey, manifestBytes, {
          contentType: "application/json; charset=utf-8",
          upsert: true,
        });
      if (storageErr) {
        throw new Error(`Supabase Storage fallback failed: ${storageErr.message}`);
      }
      const { data: pub } = admin.storage.from(bucketName).getPublicUrl(objectKey);
      publishedUrl = pub.publicUrl;
      storageProvider = "supabase_storage";
    }

    const { error: updErr } = await admin
      .from("releases")
      .update({
        signature,
        manifest_json: signedManifest,
        published_at: new Date().toISOString(),
      })
      .eq("id", release.id);

    if (updErr) {
      throw updErr;
    }

    return new Response(
      JSON.stringify({
        release_id: release.id,
        signature,
        manifest_sha256: manifestSha256,
        public_key_id: signedManifest.public_key_id,
        storage_provider: storageProvider,
        r2_uploaded: r2Uploaded,
        r2_manifest_url: publishedUrl,
        manifest_url: publishedUrl,
        r2_etag: r2Etag,
        manifest: signedManifest,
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
