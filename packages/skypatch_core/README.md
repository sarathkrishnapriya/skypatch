<p align="center">
  <img src="https://raw.githubusercontent.com/sarathkrishnapriya/skypatch/main/assets/skypatch_icon.png" width="96" height="96" alt="SkyPatch Logo" />
</p>

<h1 align="center">skypatch_core</h1>

<p align="center">
  <b>Pure-Dart core for SkyPatch — simple, safe, store-friendly OTA updates.</b><br/>
  Zero external dependencies • Works on Flutter, Dart CLI, Server &amp; Web.
</p>

<p align="center">
  <a href="https://pub.dev/packages/skypatch_core"><img src="https://img.shields.io/pub/v/skypatch_core?color=06B6D4" alt="pub package"/></a>
  <a href="https://github.com/sarathkrishnapriya/skypatch/blob/main/packages/skypatch_core/LICENSE"><img src="https://img.shields.io/badge/license-MIT-6366F1" alt="MIT License"/></a>
</p>

---

## ✨ Features

| Icon | Feature | Why it helps |
| :---: | :--- | :--- |
| 📦 | **Manifest v1.0** | One shared JSON format for Flutter, React Native, iOS & Android |
| 🔐 | **SHA-256 + Ed25519** | Built-in pure-Dart SHA-256 & canonical JSON for signature checks |
| 🎨 | **SDUI Models** | 7 simple widgets (`column`, `row`, `text`, `image`, `button`, `card`, `banner`) |
| 🎯 | **Safe Rollouts** | Deterministic `0–99` device buckets & semver checks |
| 🛡️ | **Auto-Rollback** | State machine reverts automatically if a new update crashes at boot |
| 🚨 | **Crash-Guard** | Simple helper to decide when to auto-pause a bad rollout |

---

## 🚀 Quick Start (3 Lines)

Add to `pubspec.yaml`:

```yaml
dependencies:
  skypatch_core: ^0.1.0
```

Use it in Dart:

```dart
import 'package:skypatch_core/skypatch_core.dart';

void main() {
  // 1. Verify file integrity with SHA-256
  final hash = SkyPatchSha256.hexString('hello-skypatch');

  // 2. Pick a consistent rollout bucket (0..99) for a phone
  final bucket = computeRolloutBucket('phone-123', 'release-v2');

  // 3. Parse a QR QA preview link
  final previewId = parsePreviewReleaseId(
    Uri.parse('skypatch://preview?release_id=rel-2026'),
  );

  print('hash=$hash | bucket=$bucket | preview=$previewId');
}
```

See the full runnable example in [`example/main.dart`](example/main.dart).

---

## 🛡️ Auto-Rollback in 4 Lines

```dart
final sm = SkyPatchBootStateMachine();
sm.onStartDownload('rel-2');      // Download update
sm.onDownloadComplete();          // Verify SHA-256 + Ed25519
sm.onVerificationSucceeded();     // Stage as trial boot

// On next launch, if markHealthy() was never called -> rolls back!
final result = sm.onAppLaunch();
print(result.state); // SkyPatchBootState.autoRollback
```

---

## 🔗 Ecosystem

- Flutter SDK & SDUI renderer → [`skypatch_flutter`](https://pub.dev/packages/skypatch_flutter)
- Source code, CLI, Admin Dashboard, iOS/Android/RN SDKs → [github.com/sarathkrishnapriya/skypatch](https://github.com/sarathkrishnapriya/skypatch)

## 📄 License

MIT © 2026 SkyPatch
