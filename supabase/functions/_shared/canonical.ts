// Shared canonical JSON serialization, SHA-256 hashing, and Ed25519 helpers
// for SkyPatch Supabase Edge Functions (Deno / WebCrypto standard).

export function canonicalizeJson(value: unknown): string {
  if (value === null || typeof value !== "object") {
    return JSON.stringify(value);
  }
  if (Array.isArray(value)) {
    return `[${value.map((item) => canonicalizeJson(item)).join(",")}]`;
  }
  const obj = value as Record<string, unknown>;
  const keys = Object.keys(obj).sort();
  const entries = keys
    .filter((k) => obj[k] !== undefined)
    .map((k) => `${JSON.stringify(k)}:${canonicalizeJson(obj[k])}`);
  return `{${entries.join(",")}}`;
}

export function stripSignatureField(
  manifest: Record<string, unknown>
): Record<string, unknown> {
  const clone: Record<string, unknown> = { ...manifest };
  delete clone.signature;
  return clone;
}

export function bytesToBase64(bytes: Uint8Array): string {
  let binary = "";
  for (let i = 0; i < bytes.byteLength; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary);
}

export function base64ToBytes(b64: string): Uint8Array {
  const binary = atob(b64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

export function bytesToHex(bytes: Uint8Array): string {
  return Array.from(bytes)
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

export async function sha256Hex(input: string | Uint8Array): Promise<string> {
  const data = typeof input === "string" ? new TextEncoder().encode(input) : input;
  const digest = await crypto.subtle.digest("SHA-256", data);
  return bytesToHex(new Uint8Array(digest));
}

export async function signEd25519Manifest(
  manifest: Record<string, unknown>,
  pkcs8PrivateKeyBase64: string
): Promise<string> {
  const keyBytes = base64ToBytes(pkcs8PrivateKeyBase64);
  const privateKey = await crypto.subtle.importKey(
    "pkcs8",
    keyBytes,
    { name: "Ed25519" },
    false,
    ["sign"]
  );
  const payload = canonicalizeJson(stripSignatureField(manifest));
  const payloadBytes = new TextEncoder().encode(payload);
  const sig = await crypto.subtle.sign("Ed25519", privateKey, payloadBytes);
  return bytesToBase64(new Uint8Array(sig));
}

export async function verifyEd25519Manifest(
  manifest: Record<string, unknown>,
  signatureBase64: string,
  spkiPublicKeyBase64: string
): Promise<boolean> {
  const keyBytes = base64ToBytes(spkiPublicKeyBase64);
  const publicKey = await crypto.subtle.importKey(
    "spki",
    keyBytes,
    { name: "Ed25519" },
    false,
    ["verify"]
  );
  const payload = canonicalizeJson(stripSignatureField(manifest));
  const payloadBytes = new TextEncoder().encode(payload);
  const sigBytes = base64ToBytes(signatureBase64);
  return crypto.subtle.verify("Ed25519", publicKey, sigBytes, payloadBytes);
}

/** Deterministic bucket 0..99 from deviceHash + releaseId. */
export async function computeRolloutBucket(
  deviceHash: string,
  releaseId: string
): Promise<number> {
  const hex = await sha256Hex(`${deviceHash}:${releaseId}`);
  const first32 = parseInt(hex.slice(0, 8), 16);
  return first32 % 100;
}

/** Compare semantic versions a.b.c -> -1, 0, 1 */
export function compareSemver(a: string, b: string): number {
  const pa = a.split(/[+-]/)[0].split(".").map((n) => parseInt(n, 10) || 0);
  const pb = b.split(/[+-]/)[0].split(".").map((n) => parseInt(n, 10) || 0);
  for (let i = 0; i < 3; i++) {
    const da = pa[i] ?? 0;
    const db = pb[i] ?? 0;
    if (da < db) return -1;
    if (da > db) return 1;
  }
  return 0;
}

