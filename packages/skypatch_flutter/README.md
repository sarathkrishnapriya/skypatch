<p align="center">
  <img src="https://raw.githubusercontent.com/sarathkrishnapriya/skypatch/main/assets/skypatch_icon.png" width="96" height="96" alt="SkyPatch Logo" />
</p>

<h1 align="center">skypatch_flutter</h1>

<p align="center">
  <b>Update your Flutter app instantly — no app store wait, 100% store-safe.</b><br/>
  Remote Assets • Feature Flags • Live SDUI • Ed25519 Signed • Auto-Rollback
</p>

<p align="center">
  <a href="https://pub.dev/packages/skypatch_flutter"><img src="https://img.shields.io/pub/v/skypatch_flutter?color=06B6D4" alt="pub package"/></a>
  <a href="https://github.com/sarathkrishnapriya/skypatch/blob/main/packages/skypatch_flutter/LICENSE"><img src="https://img.shields.io/badge/license-MIT-6366F1" alt="MIT License"/></a>
</p>

---

## ✨ Why SkyPatch?

| Icon | Feature | What it does |
| :---: | :--- | :--- |
| 🚀 | **Instant Updates** | Push config, flags, images & UI screens in seconds |
| 🎨 | **7-Widget SDUI** | Render `column`, `row`, `text`, `image`, `button`, `card`, `banner` from JSON |
| 🛡️ | **Auto-Rollback** | Bad update crashes at launch? Automatically restores last good version |
| 🔐 | **Signed & Verified** | Ed25519 + SHA-256 checks keep every update tamper-proof |
| 📱 | **Cross-Platform** | Same backend & manifest works with iOS, Android & React Native |
| 💸 | **Ultra Low Cost** | Built for Supabase Free tier + zero-egress Cloudflare R2 / Storage |

---

## 🚀 Simple 3-Step Setup

### 1. Install
```yaml
dependencies:
  skypatch_flutter: ^0.1.0
```

### 2. Initialize & Sync
```dart
import 'package:skypatch_flutter/skypatch_flutter.dart';

final skypatch = SkyPatchFlutterClient(
  config: SkyPatchFlutterConfig(
    endpoint: Uri.parse('https://YOUR_PROJECT.supabase.co/functions/v1/'),
    appId: 'YOUR_APP_UUID',
    appVersion: '1.0.0',
  ),
);

await skypatch.initialize();             // Protects against bad updates
await skypatch.sync(deviceHash: 'u-1');  // Pulls latest signed update

final showBanner = skypatch.isEnabled('show_ota_banner');
```

### 3. Render a Live SDUI Screen
```dart
final screen = skypatch.getScreen('home_promo');

if (screen != null) {
  return SkyPatchSduiRenderer(
    screen: screen,
    featureFlags: skypatch.featureFlags,
    onAction: (action) => debugPrint('Tapped: ${action.type.name}'),
  );
}
```

See the full runnable widget example in [`example/main.dart`](example/main.dart).

---

## 🔗 Links

- Core package → [`skypatch_core`](https://pub.dev/packages/skypatch_core)
- Full repo (Dashboard, CLI, Supabase SQL, iOS/Android/RN SDKs) → [github.com/sarathkrishnapriya/skypatch](https://github.com/sarathkrishnapriya/skypatch)

## 📄 License

MIT © 2026 SkyPatch
