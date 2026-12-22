# Changelog

## 0.1.0

- Initial release of `skypatch_core`.
- Pure-Dart FIPS 180-4 SHA-256 (`SkyPatchSha256`).
- Deterministic canonical JSON serializer (`canonicalizeJson`, `stripSignatureField`).
- Unified OTA manifest v1.0 parser and validator (`SkyPatchManifest`).
- Shared 7-widget SDUI models (`SduiScreen`, `SduiNode`, `SduiAction`).
- Deterministic rollout bucketing (`0..99`), semver comparison, QR preview link parser, and `evaluateCrashGuard`.
- Crash-safe trial-boot state machine (`SkyPatchBootStateMachine`).
- Pluggable Ed25519 verifier interface (`SignatureVerifier`).

