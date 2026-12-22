# SkyPatch — Low-Budget Unified OTA Platform

Cloud-to-device, store-safe Over-The-Air (OTA) platform supporting **Flutter**, **React Native**, **Native iOS (Swift)**, and **Native Android (Kotlin)** on a lean open-source stack (**Supabase + Cloudflare R2 + Flutter Web**).

## Monorepo Layout

```text
skypatch/
├── spec/
│   ├── manifest.schema.json          # Unified OTA manifest contract (JSON Schema 2020-12)
│   ├── sdui.schema.json              # Shared 7-widget cross-platform SDUI contract
│   └── examples/                     # Valid sample manifest & SDUI home screen
├── supabase/
│   ├── config.toml                   # Local Supabase CLI config
│   ├── seed.sql                      # Demo org, 4 platform apps, releases, rollouts, flags
│   ├── migrations/
│   │   └── 20261221000001_skypatch_schema.sql  # 8 core tables + RBAC + RLS + Maker-Checker + Audit + Crash-Guard
│   └── functions/
│       ├── _shared/canonical.ts      # Canonical JSON, SHA-256, Ed25519 (WebCrypto), rollout bucketing
│       ├── sign-release/index.ts     # Ed25519 signing + Maker-Checker guard + R2 publish URL
│       ├── sync/index.ts             # Targeting, deterministic canary bucketing, QR QA preview
│       └── telemetry/index.ts        # Batched ingestion, Fleet Crash-Guard, Slack/Discord webhook alerts
├── packages/
│   ├── skypatch_core/                # Pure Dart core: manifest parser, SHA-256, canonical JSON, bucketing, SDUI, boot state machine
│   ├── skypatch_flutter/             # Flutter SDK: client sync, asset/config/flag store, 7-widget SDUI renderer, trial-boot rollback
│   └── skypatch_cli/                 # Pure Dart CLI: init, hash, manifest build, verify, release preview
├── apps/
│   └── skypatch_dashboard/           # Flutter Web Admin Dashboard (Overview, Upload/Diff, Rollout & Crash-Guard, Approvals, Audit Logs)
├── sdks/
│   ├── ios/                          # SwiftPM package (CryptoKit + JavaScriptCore + trial-boot rollback)
│   ├── android/                      # Kotlin client (JCA Ed25519/SHA-256 + QuickJS/Compose ready)
│   └── react-native/                 # TypeScript SDK (Hermes/JS bundle + SDUI types + trial-boot rollback)
└── infra/
    ├── docker-compose.yml            # 1-command self-host kit (Postgres + MinIO + Flutter Web nginx)
    ├── .env.example                  # Cloud & self-hosted environment template
    └── pricing_plans.json            # Free / $9 / $29 / $79 / $249+ tier definitions & add-ons
```

## Quick Start

### 1. Run Pure Dart Core Tests & CLI
```powershell
cd packages/skypatch_core
dart test
```

```powershell
cd packages/skypatch_cli
dart run bin/skypatch.dart hash ../../spec/examples/sample_sdui_home.json
dart run bin/skypatch.dart verify ../../spec/examples/sample_manifest.json
```

### 2. Run Flutter Web Admin Dashboard
```powershell
cd apps/skypatch_dashboard
flutter run -d chrome
```

### 3. Generate Ed25519 Keys & Sign/Verify Manifests
```powershell
node tools/ed25519_keygen.mjs keygen
node tools/ed25519_keygen.mjs sign spec/examples/sample_manifest.json <PKCS8_PRIVATE_B64> signed_manifest.json
node tools/ed25519_keygen.mjs verify signed_manifest.json <SPKI_PUBLIC_B64>
```

### 4. Deploy Managed Backend (₹0 MVP)
1. Create a free Supabase project and apply `supabase/migrations/20261221000001_skypatch_schema.sql` and `supabase/seed.sql`.
2. Deploy Edge Functions (`sign-release`, `sync`, `telemetry`) via Supabase CLI.
3. Configure secrets from `infra/.env.example` (Ed25519 PKCS#8 key, Cloudflare R2 credentials for SigV4 upload, optional Slack/Discord webhook).

### 5. Self-Hosted Enterprise Stack
```powershell
docker compose -f infra/docker-compose.yml up -d
```

## Store-Safety Compliance Note
All 4 mobile SDKs avoid downloading compiled native machine code (`.framework`, `.dex`, `.so`). Code push strictly uses store-safe interpreted runtimes (`dart_eval`/`rfw`, `JavaScriptCore`, `QuickJS`, Hermes/JS) alongside remote assets, feature flags, and SDUI.

## Pricing Tiers
- **Free:** `$0/mo` (₹0) — 1 app, 25k downloads/mo
- **Starter:** `$9/mo` (₹749/mo) — 3 apps, 250k downloads/mo
- **Pro:** `$29/mo` (₹2,499/mo) — 10 apps, 1M downloads/mo, all 4 platforms, SDUI, Crash-Guard
- **Team / Agency:** `$79/mo` (₹6,599/mo) — Unlimited apps, 5M downloads/mo, 10 seats, RBAC, Maker-Checker, Audit Logs
- **Enterprise / Self-Host:** `$249+/mo` (₹20,999+/mo) — Docker/K8s self-host, unlimited downloads, SSO/OIDC, SLA

