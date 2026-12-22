# skypatch_core

Pure Dart core contract for the **SkyPatch** store-safe unified OTA platform (zero external dependencies).

## Features
- **Manifest v1.0 parsing & validation** (`SkyPatchManifest`)
- **Pure-Dart SHA-256** (`SkyPatchSha256`)
- **Canonical JSON serialization** for Ed25519 signing/verification parity with WebCrypto/CryptoKit/JCA
- **Shared 7-widget SDUI models** (`column`, `row`, `text`, `image`, `button`, `card`, `banner`)
- **Deterministic rollout bucketing** (`0..99`), semver comparison & QR `skypatch://preview` deep-link parser
- **Fleet Crash-Guard** evaluation (`evaluateCrashGuard`)
- **Trial-boot auto-rollback state machine** (`SkyPatchBootStateMachine`)

## Usage

```dart
import 'package:skypatch_core/skypatch_core.dart';

void main() {
  final digest = SkyPatchSha256.hexString('hello');
  final bucket = computeRolloutBucket('device-123', 'release-uuid');
  final sm = SkyPatchBootStateMachine();
  sm.onStartDownload('rel-2');
  sm.onDownloadComplete();
  sm.onVerificationSucceeded();
}
```

