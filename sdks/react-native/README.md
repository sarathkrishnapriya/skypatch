# @skypatch/react-native

Store-safe OTA SDK for React Native — JS/Hermes bundle sync, remote assets, feature flags, 7-widget SDUI types, QR QA previews, and trial-boot auto-rollback.

## Quick Start

```ts
import { SkyPatchRNClient } from "@skypatch/react-native";

const client = new SkyPatchRNClient({
  endpoint: "https://degpgymvcitxtuvmzysu.supabase.co/functions/v1",
  appId: "YOUR_RN_APP_UUID",
  appVersion: "1.0.0",
  storage: myAsyncStorageAdapter,
});

// 1. Check for crashed trial boot on app launch
const bootState = await client.checkTrialBootOnLaunch();

// 2. Sync signed manifest & flags
const manifest = await client.sync("device-001");

// 3. Call after 3-5 seconds of healthy boot
await client.markHealthy();
```
