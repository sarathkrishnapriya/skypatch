<p align="center">
  <img src="https://raw.githubusercontent.com/sarathkrishnapriya/skypatch/main/assets/skypatch_icon.png" width="96" height="96" alt="SkyPatch Logo" />
</p>

<h1 align="center">skypatch_flutter</h1>

<p align="center">
  <b>Update your Flutter app in 3 lines — no app store wait, 100% store-safe.</b><br/>
  Remote Text • Images • Feature Flags • Live SDUI • Auto-Rollback
</p>

---

## 🚀 3-Line Quick Start

```dart
import 'package:flutter/material.dart';
import 'package:skypatch_flutter/skypatch_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SkyPatch.init(
    endpoint: 'https://YOUR_PROJECT.supabase.co/functions/v1/',
    appId: 'YOUR_APP_UUID',
    appVersion: '1.0.0',
    autoSyncInterval: const Duration(minutes: 5), // Zero-restart live updates!
  );
  runApp(const MyApp());
}
```

Use anywhere in your widgets (**auto-rebuilds live — no restart needed!**):

```dart
// Text
SkyPatch.live(() => Text(SkyPatch.text('banner_text', 'Welcome!')))

// Switch (ON/OFF)
SkyPatch.live(() => SkyPatch.flag('show_ota_banner') ? const BannerWidget() : const SizedBox())

// Live UI Screen (SDUI)
SkyPatch.live(() => SkyPatch.screen('home_promo', fallback: const Text('Default UI')))
```

Auto-rollback, live hot-apply, and Ed25519 verification run automatically inside `SkyPatch.init()`.

---

## 🔗 Links

- Core package → [`skypatch_core`](https://pub.dev/packages/skypatch_core)
- Repo, Admin Dashboard, CLI & iOS/Android/RN SDKs → [github.com/sarathkrishnapriya/skypatch](https://github.com/sarathkrishnapriya/skypatch)

## 📄 License

MIT © 2026 SkyPatch
