# skypatch_flutter

Store-safe Flutter OTA SDK for **SkyPatch** — remote assets, remote config, feature flags, Server-Driven UI (SDUI), Ed25519 manifest verification, and crash-safe trial-boot auto-rollback.

## Quick Start

```dart
import 'package:skypatch_flutter/skypatch_flutter.dart';

final client = SkyPatchFlutterClient(
  config: SkyPatchFlutterConfig(
    endpoint: Uri.parse('https://YOUR_PROJECT.supabase.co/functions/v1/'),
    appId: 'YOUR_APP_UUID',
    appVersion: '2.4.0',
  ),
);

await client.initialize(); // Auto-rolls back if previous trial boot crashed
await client.sync(deviceHash: 'device-123');
```

## Render SDUI Screens

```dart
final screen = client.getScreen('home_promo');
if (screen != null) {
  return SkyPatchSduiRenderer(
    screen: screen,
    featureFlags: client.featureFlags,
    assetUrlResolver: client.getAssetUrl,
    onAction: (action) {
      // Handle navigate, open_url, flag_check, dismiss, eval_script
    },
  );
}
```

