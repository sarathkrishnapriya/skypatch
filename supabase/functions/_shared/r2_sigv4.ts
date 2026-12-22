// Zero-dependency AWS SigV4 uploader for Cloudflare R2 (WebCrypto standard).
// Works in Supabase Edge Functions (Deno) and Node.js 20+.

export interface R2UploadConfig {
  accountId: string;
  bucket: string;
  accessKeyId: string;
  secretAccessKey: string;
  publicBaseUrl: string;
}

export interface R2UploadResult {
  objectKey: string;
  publicUrl: string;
  status: number;
  etag: string | null;
}

function toHex(bytes: Uint8Array): string {
  return Array.from(bytes)
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

async function sha256HexBytes(data: Uint8Array): Promise<string> {
  const hash = await crypto.subtle.digest("SHA-256", data);
  return toHex(new Uint8Array(hash));
}

async function hmacSha256(key: Uint8Array | string, message: string): Promise<Uint8Array> {
  const rawKey = typeof key === "string" ? new TextEncoder().encode(key) : key;
  const cryptoKey = await crypto.subtle.importKey(
    "raw",
    rawKey,
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"]
  );
  const sig = await crypto.subtle.sign("HMAC", cryptoKey, new TextEncoder().encode(message));
  return new Uint8Array(sig);
}

function formatAmzDate(date: Date): { amzDate: string; dateStamp: string } {
  const iso = date.toISOString().replace(/[:-]|\.\d{3}/g, "");
  return {
    amzDate: iso,
    dateStamp: iso.slice(0, 8),
  };
}

function encodeR2Path(objectKey: string): string {
  return objectKey
    .replace(/^\/+/, "")
    .split("/")
    .map((seg) => encodeURIComponent(seg))
    .join("/");
}

/** Builds signed AWS SigV4 headers for a Cloudflare R2 PUT request. */
export async function buildR2PutHeaders(params: {
  config: R2UploadConfig;
  objectKey: string;
  body: Uint8Array;
  contentType: string;
  cacheControl?: string;
  now?: Date;
}): Promise<{ url: string; headers: Record<string, string> }> {
  const { config, objectKey, body, contentType } = params;
  const now = params.now ?? new Date();
  const { amzDate, dateStamp } = formatAmzDate(now);
  const region = "auto";
  const service = "s3";

  const host = `${config.accountId}.r2.cloudflarestorage.com`;
  const encodedKey = encodeR2Path(objectKey);
  const canonicalUri = `/${encodeURIComponent(config.bucket)}/${encodedKey}`;
  const url = `https://${host}${canonicalUri}`;

  const payloadHash = await sha256HexBytes(body);
  const cacheControl = params.cacheControl ?? "public, max-age=31536000, immutable";

  const canonicalHeaders =
    `cache-control:${cacheControl}\n` +
    `content-type:${contentType}\n` +
    `host:${host}\n` +
    `x-amz-content-sha256:${payloadHash}\n` +
    `x-amz-date:${amzDate}\n`;

  const signedHeaders = "cache-control;content-type;host;x-amz-content-sha256;x-amz-date";

  const canonicalRequest = [
    "PUT",
    canonicalUri,
    "",
    canonicalHeaders,
    signedHeaders,
    payloadHash,
  ].join("\n");

  const credentialScope = `${dateStamp}/${region}/${service}/aws4_request`;
  const canonicalRequestHash = await sha256HexBytes(new TextEncoder().encode(canonicalRequest));
  const stringToSign = [
    "AWS4-HMAC-SHA256",
    amzDate,
    credentialScope,
    canonicalRequestHash,
  ].join("\n");

  const kDate = await hmacSha256(`AWS4${config.secretAccessKey}`, dateStamp);
  const kRegion = await hmacSha256(kDate, region);
  const kService = await hmacSha256(kRegion, service);
  const kSigning = await hmacSha256(kService, "aws4_request");
  const signature = toHex(await hmacSha256(kSigning, stringToSign));

  const authorization =
    `AWS4-HMAC-SHA256 Credential=${config.accessKeyId}/${credentialScope}, ` +
    `SignedHeaders=${signedHeaders}, Signature=${signature}`;

  return {
    url,
    headers: {
      Authorization: authorization,
      "Cache-Control": cacheControl,
      "Content-Type": contentType,
      "x-amz-content-sha256": payloadHash,
      "x-amz-date": amzDate,
    },
  };
}

/** Uploads immutable bytes directly to Cloudflare R2 via SigV4 PUT. */
export async function uploadToR2(params: {
  config: R2UploadConfig;
  objectKey: string;
  body: Uint8Array;
  contentType: string;
  cacheControl?: string;
}): Promise<R2UploadResult> {
  const { url, headers } = await buildR2PutHeaders(params);
  const res = await fetch(url, {
    method: "PUT",
    headers,
    body: params.body,
  });

  if (!res.ok) {
    const errText = await res.text().catch(() => "");
    throw new Error(`R2 upload failed (${res.status}): ${errText}`);
  }

  const publicUrl = `${params.config.publicBaseUrl.replace(/\/$/, "")}/${params.objectKey.replace(/^\/+/, "")}`;
  return {
    objectKey: params.objectKey,
    publicUrl,
    status: res.status,
    etag: res.headers.get("etag"),
  };
}

