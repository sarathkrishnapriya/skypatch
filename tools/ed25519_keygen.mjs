#!/usr/bin/env node
// SkyPatch Ed25519 Keygen, Sign, and Verify utility (zero external dependencies).
// Uses Node.js built-in `crypto` matching Supabase Edge Functions (WebCrypto)
// and iOS CryptoKit / Android JCA / Dart `cryptography`.

import crypto from "node:crypto";
import fs from "node:fs";

function canonicalizeJson(value) {
  if (value === null || typeof value !== "object") {
    return JSON.stringify(value);
  }
  if (Array.isArray(value)) {
    return `[${value.map(canonicalizeJson).join(",")}]`;
  }
  const keys = Object.keys(value).sort();
  return `{${keys
    .filter((k) => value[k] !== undefined)
    .map((k) => `${JSON.stringify(k)}:${canonicalizeJson(value[k])}`)
    .join(",")}}`;
}

function stripSignature(manifest) {
  const clone = { ...manifest };
  delete clone.signature;
  return clone;
}

function printUsage() {
  console.log(`SkyPatch Ed25519 Utility

Usage:
  node tools/ed25519_keygen.mjs keygen
  node tools/ed25519_keygen.mjs sign <manifest.json> <pkcs8_private_b64> [out.json]
  node tools/ed25519_keygen.mjs verify <signed_manifest.json> <spki_public_b64>
`);
}

const [cmd, arg1, arg2, arg3] = process.argv.slice(2);

if (!cmd || cmd === "--help" || cmd === "-h") {
  printUsage();
  process.exit(0);
}

if (cmd === "keygen") {
  const { publicKey, privateKey } = crypto.generateKeyPairSync("ed25519");
  const pkcs8 = privateKey.export({ type: "pkcs8", format: "der" });
  const spki = publicKey.export({ type: "spki", format: "der" });
  // SPKI Ed25519 DER has a 12-byte ASN.1 prefix before the 32-byte raw public key.
  const rawPublic = spki.subarray(spki.length - 32);

  console.log(
    JSON.stringify(
      {
        public_key_id: `skypatch-ed25519-${new Date().toISOString().slice(0, 10)}`,
        SKYPATCH_ED25519_PRIVATE_KEY_PKCS8_B64: pkcs8.toString("base64"),
        SKYPATCH_ED25519_PUBLIC_KEY_SPKI_B64: spki.toString("base64"),
        SKYPATCH_ED25519_PUBLIC_KEY_RAW_B64: rawPublic.toString("base64"),
      },
      null,
      2
    )
  );
  process.exit(0);
}

if (cmd === "sign") {
  if (!arg1 || !arg2) {
    console.error("Error: manifest.json and pkcs8_private_b64 are required.");
    process.exit(2);
  }
  const manifest = JSON.parse(fs.readFileSync(arg1, "utf8"));
  const payload = Buffer.from(canonicalizeJson(stripSignature(manifest)), "utf8");
  const privateKey = crypto.createPrivateKey({
    key: Buffer.from(arg2, "base64"),
    format: "der",
    type: "pkcs8",
  });
  const sigB64 = crypto.sign(null, payload, privateKey).toString("base64");
  const signed = { ...manifest, signature: sigB64 };
  const output = JSON.stringify(signed, null, 2);

  if (arg3) {
    fs.writeFileSync(arg3, output + "\n", "utf8");
    console.log(JSON.stringify({ signed_file: arg3, signature: sigB64 }));
  } else {
    console.log(output);
  }
  process.exit(0);
}

if (cmd === "verify") {
  if (!arg1 || !arg2) {
    console.error("Error: signed_manifest.json and spki_public_b64 are required.");
    process.exit(2);
  }
  const manifest = JSON.parse(fs.readFileSync(arg1, "utf8"));
  if (!manifest.signature) {
    console.error("INVALID: manifest has no signature field.");
    process.exit(1);
  }
  const payload = Buffer.from(canonicalizeJson(stripSignature(manifest)), "utf8");
  const publicKey = crypto.createPublicKey({
    key: Buffer.from(arg2, "base64"),
    format: "der",
    type: "spki",
  });
  const valid = crypto.verify(
    null,
    payload,
    publicKey,
    Buffer.from(manifest.signature, "base64")
  );
  const sha256 = crypto.createHash("sha256").update(payload).digest("hex");
  console.log(JSON.stringify({ valid, sha256, public_key_id: manifest.public_key_id ?? null }));
  process.exit(valid ? 0 : 1);
}

console.error(`Unknown command: ${cmd}`);
printUsage();
process.exit(2);

