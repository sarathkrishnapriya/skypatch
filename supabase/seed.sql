-- SkyPatch Seed Data for Local / Demo Environments

insert into public.organizations (id, name, slug, plan, monthly_download_limit, alert_webhook_url)
values (
  '00000000-0000-4000-8000-000000000001',
  'SkyPatch Demo Studio',
  'skypatch-demo',
  'pro',
  1000000,
  null
) on conflict (slug) do nothing;

insert into public.apps (id, org_id, name, platform, bundle_id, public_key_id)
values
  ('11111111-1111-4111-8111-111111111101', '00000000-0000-4000-8000-000000000001', 'ShopFlow Flutter', 'flutter', 'dev.skypatch.shopflow', 'skypatch-ed25519-2026-01'),
  ('11111111-1111-4111-8111-111111111102', '00000000-0000-4000-8000-000000000001', 'ShopFlow RN', 'react_native', 'dev.skypatch.shopflow.rn', 'skypatch-ed25519-2026-01'),
  ('11111111-1111-4111-8111-111111111103', '00000000-0000-4000-8000-000000000001', 'ShopFlow iOS', 'ios', 'dev.skypatch.shopflow.ios', 'skypatch-ed25519-2026-01'),
  ('11111111-1111-4111-8111-111111111104', '00000000-0000-4000-8000-000000000001', 'ShopFlow Android', 'android', 'dev.skypatch.shopflow.android', 'skypatch-ed25519-2026-01')
on conflict do nothing;

insert into public.releases (
  id, app_id, version_label, release_type, update_mode, min_app_version, status, created_by, approved_by, approved_at, manifest_json
)
values
  (
    '22222222-2222-4222-8222-222222222101',
    '11111111-1111-4111-8111-111111111101',
    '2.4.0+12',
    'bundle',
    'silent',
    '2.0.0',
    'approved',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2',
    now() - interval '2 days',
    '{"manifest_version":"1.0","config":{"checkout_banner_text":"Free shipping over ₹499"},"feature_flags":{"show_ota_banner":true,"new_checkout_flow":true}}'::jsonb
  ),
  (
    '22222222-2222-4222-8222-222222222102',
    '11111111-1111-4111-8111-111111111101',
    '2.4.1+13',
    'sdui',
    'prompt',
    '2.0.0',
    'pending_approval',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1',
    null,
    null,
    '{"manifest_version":"1.0","config":{"promo_title":"Monsoon Flash Sale"}}'::jsonb
  ),
  (
    '22222222-2222-4222-8222-222222222103',
    '11111111-1111-4111-8111-111111111103',
    '1.8.2+4',
    'asset_pack',
    'silent',
    '1.8.0',
    'approved',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1',
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2',
    now() - interval '1 day',
    '{"manifest_version":"1.0","config":{"ios_jsc_enabled":true}}'::jsonb
  )
on conflict do nothing;

insert into public.rollouts (release_id, channel, percentage, target_rules, crash_threshold_pct, is_active)
values
  ('22222222-2222-4222-8222-222222222101', 'production', 50, '{"countries":["IN","US"]}'::jsonb, 1.5, true),
  ('22222222-2222-4222-8222-222222222102', 'staging', 100, '{}'::jsonb, 2.0, false),
  ('22222222-2222-4222-8222-222222222103', 'production', 25, '{}'::jsonb, 1.0, true)
on conflict do nothing;

insert into public.feature_flags (app_id, key, value, enabled, description)
values
  ('11111111-1111-4111-8111-111111111101', 'show_ota_banner', 'true'::jsonb, true, 'Displays live SDUI OTA banner on home screen'),
  ('11111111-1111-4111-8111-111111111101', 'new_checkout_flow', 'true'::jsonb, true, 'Enables single-page checkout experiment'),
  ('11111111-1111-4111-8111-111111111101', 'enable_dark_promo', 'false'::jsonb, false, 'Switches promo card to deep slate accent'),
  ('11111111-1111-4111-8111-111111111103', 'jsc_hotfix_v1', 'true'::jsonb, true, 'Enables JavaScriptCore interpreted pricing patch')
on conflict do nothing;

