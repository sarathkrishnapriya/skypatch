-- SkyPatch Unified OTA Platform — Lean PostgreSQL Schema (Supabase)
-- Supports: Organizations, RBAC, Apps (4 platforms), Releases (Maker-Checker),
-- Rollouts (Staged + Targeting + Crash-Guard), Assets, Feature Flags,
-- Telemetry Events, and Trigger-based Audit Logs.

create extension if not exists "pgcrypto";

-- ---------------------------------------------------------------------------
-- 1. ORGANIZATIONS & BILLING PLANS
-- ---------------------------------------------------------------------------
create table if not exists public.organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text not null unique,
  plan text not null default 'free'
    check (plan in ('free', 'starter', 'pro', 'team', 'enterprise')),
  monthly_download_limit bigint not null default 25000,
  alert_webhook_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Lightweight membership table backing RBAC & Supabase RLS policies.
create table if not exists public.organization_members (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  user_id uuid not null,
  role text not null default 'developer'
    check (role in ('owner', 'admin', 'developer', 'viewer')),
  created_at timestamptz not null default now(),
  unique (org_id, user_id)
);

-- ---------------------------------------------------------------------------
-- 2. APPS (Flutter, React Native, iOS Swift, Android Kotlin)
-- ---------------------------------------------------------------------------
create table if not exists public.apps (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  name text not null,
  platform text not null
    check (platform in ('flutter', 'react_native', 'ios', 'android')),
  bundle_id text not null,
  public_key text,
  public_key_id text default 'skypatch-ed25519-v1',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (org_id, platform, bundle_id)
);

-- ---------------------------------------------------------------------------
-- 3. RELEASES (2-Column Maker-Checker: status + approved_by)
-- ---------------------------------------------------------------------------
create table if not exists public.releases (
  id uuid primary key default gen_random_uuid(),
  app_id uuid not null references public.apps(id) on delete cascade,
  version_label text not null,
  release_type text not null
    check (release_type in ('bundle', 'asset_pack', 'sdui', 'config')),
  update_mode text not null default 'silent'
    check (update_mode in ('silent', 'prompt', 'force')),
  min_app_version text not null default '1.0.0',
  signature text,
  manifest_json jsonb not null default '{}'::jsonb,
  status text not null default 'draft'
    check (status in ('draft', 'pending_approval', 'approved', 'paused', 'rolled_back')),
  created_by uuid,
  approved_by uuid,
  approved_at timestamptz,
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (app_id, version_label)
);

create index if not exists idx_releases_app_status on public.releases(app_id, status);
create index if not exists idx_releases_created_at on public.releases(created_at desc);

-- ---------------------------------------------------------------------------
-- 4. ROLLOUTS (Staged Canary + Targeting Rules + Crash-Guard Threshold)
-- ---------------------------------------------------------------------------
create table if not exists public.rollouts (
  id uuid primary key default gen_random_uuid(),
  release_id uuid not null references public.releases(id) on delete cascade,
  channel text not null default 'production'
    check (channel in ('dev', 'staging', 'beta', 'production')),
  percentage int not null default 0
    check (percentage >= 0 and percentage <= 100),
  target_rules jsonb not null default '{}'::jsonb,
  crash_threshold_pct double precision not null default 1.5
    check (crash_threshold_pct >= 0 and crash_threshold_pct <= 100),
  min_sample_size int not null default 20
    check (min_sample_size >= 1),
  is_active boolean not null default false,
  paused_reason text,
  updated_at timestamptz not null default now(),
  unique (release_id, channel)
);

create index if not exists idx_rollouts_active_channel on public.rollouts(channel, is_active);

-- ---------------------------------------------------------------------------
-- 5. ASSETS (Universal R2 CDN Metadata + SHA-256 Deduplication)
-- ---------------------------------------------------------------------------
create table if not exists public.assets (
  id uuid primary key default gen_random_uuid(),
  app_id uuid not null references public.apps(id) on delete cascade,
  logical_key text not null,
  asset_type text not null
    check (asset_type in ('image', 'font', 'json', 'lottie', 'audio', 'video')),
  sha256 text not null check (char_length(sha256) = 64),
  r2_url text not null,
  size_bytes bigint not null default 0 check (size_bytes >= 0),
  version int not null default 1 check (version >= 1),
  created_at timestamptz not null default now(),
  unique (app_id, logical_key, version)
);

create index if not exists idx_assets_app_key on public.assets(app_id, logical_key, version desc);

-- ---------------------------------------------------------------------------
-- 6. FEATURE FLAGS
-- ---------------------------------------------------------------------------
create table if not exists public.feature_flags (
  id uuid primary key default gen_random_uuid(),
  app_id uuid not null references public.apps(id) on delete cascade,
  key text not null,
  value jsonb not null default 'false'::jsonb,
  enabled boolean not null default false,
  description text,
  updated_at timestamptz not null default now(),
  unique (app_id, key)
);

-- ---------------------------------------------------------------------------
-- 7. TELEMETRY EVENTS (Batched Fleet Crash-Guard Source)
-- ---------------------------------------------------------------------------
create table if not exists public.telemetry_events (
  id bigserial primary key,
  release_id uuid not null references public.releases(id) on delete cascade,
  device_hash text not null,
  event_type text not null
    check (event_type in ('download', 'apply_success', 'boot_healthy', 'rollback_crash')),
  app_version text not null,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists idx_telemetry_release_event
  on public.telemetry_events(release_id, event_type, created_at desc);

-- ---------------------------------------------------------------------------
-- 8. AUDIT LOGS (Immutable Trigger-Populated History)
-- ---------------------------------------------------------------------------
create table if not exists public.audit_logs (
  id bigserial primary key,
  org_id uuid not null references public.organizations(id) on delete cascade,
  user_id uuid,
  entity_table text not null,
  entity_id text not null,
  action text not null,
  diff_payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists idx_audit_logs_org_time
  on public.audit_logs(org_id, created_at desc);

-- ---------------------------------------------------------------------------
-- HELPER FUNCTIONS: updated_at, RBAC, Maker-Checker, Audit Trigger, Crash-Guard
-- ---------------------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists trg_orgs_updated_at on public.organizations;
create trigger trg_orgs_updated_at before update on public.organizations
  for each row execute function public.set_updated_at();

drop trigger if exists trg_apps_updated_at on public.apps;
create trigger trg_apps_updated_at before update on public.apps
  for each row execute function public.set_updated_at();

drop trigger if exists trg_releases_updated_at on public.releases;
create trigger trg_releases_updated_at before update on public.releases
  for each row execute function public.set_updated_at();

drop trigger if exists trg_rollouts_updated_at on public.rollouts;
create trigger trg_rollouts_updated_at before update on public.rollouts
  for each row execute function public.set_updated_at();

drop trigger if exists trg_flags_updated_at on public.feature_flags;
create trigger trg_flags_updated_at before update on public.feature_flags
  for each row execute function public.set_updated_at();

-- Maker-Checker guard: approving a release requires an approver distinct from creator.
create or replace function public.enforce_maker_checker()
returns trigger
language plpgsql
as $$
begin
  if new.status = 'approved' and (old.status is distinct from 'approved') then
    if new.approved_by is null then
      raise exception 'Maker-Checker violation: approved_by is required to approve release %', new.id;
    end if;
    if new.created_by is not null and new.approved_by = new.created_by then
      raise exception 'Maker-Checker violation: approver cannot be the same user as creator for release %', new.id;
    end if;
    if new.approved_at is null then
      new.approved_at = now();
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_releases_maker_checker on public.releases;
create trigger trg_releases_maker_checker
  before insert or update on public.releases
  for each row execute function public.enforce_maker_checker();

-- Generic Audit Log trigger for governance tables.
create or replace function public.write_audit_log()
returns trigger
language plpgsql
security definer
as $$
declare
  v_org_id uuid;
  v_entity_id text;
  v_diff jsonb;
begin
  if tg_table_name = 'apps' then
    v_org_id := coalesce(new.org_id, old.org_id);
    v_entity_id := coalesce(new.id, old.id)::text;
  elsif tg_table_name in ('releases', 'assets', 'feature_flags') then
    select a.org_id into v_org_id
    from public.apps a
    where a.id = coalesce(new.app_id, old.app_id);
    v_entity_id := coalesce(new.id, old.id)::text;
  elsif tg_table_name = 'rollouts' then
    select a.org_id into v_org_id
    from public.releases r
    join public.apps a on a.id = r.app_id
    where r.id = coalesce(new.release_id, old.release_id);
    v_entity_id := coalesce(new.id, old.id)::text;
  end if;

  if v_org_id is null then
    return coalesce(new, old);
  end if;

  v_diff := jsonb_build_object(
    'before', case when tg_op in ('UPDATE', 'DELETE') then to_jsonb(old) else null end,
    'after',  case when tg_op in ('INSERT', 'UPDATE') then to_jsonb(new) else null end
  );

  insert into public.audit_logs(org_id, user_id, entity_table, entity_id, action, diff_payload)
  values (v_org_id, auth.uid(), tg_table_name, v_entity_id, tg_op, v_diff);

  return coalesce(new, old);
end;
$$;

drop trigger if exists trg_audit_apps on public.apps;
create trigger trg_audit_apps after insert or update or delete on public.apps
  for each row execute function public.write_audit_log();

drop trigger if exists trg_audit_releases on public.releases;
create trigger trg_audit_releases after insert or update or delete on public.releases
  for each row execute function public.write_audit_log();

drop trigger if exists trg_audit_rollouts on public.rollouts;
create trigger trg_audit_rollouts after insert or update or delete on public.rollouts
  for each row execute function public.write_audit_log();

drop trigger if exists trg_audit_flags on public.feature_flags;
create trigger trg_audit_flags after insert or update or delete on public.feature_flags
  for each row execute function public.write_audit_log();

-- Fleet Crash-Guard evaluator: checks rollback_crash ratio & auto-pauses active rollouts.
create or replace function public.evaluate_crash_guard(p_release_id uuid)
returns jsonb
language plpgsql
security definer
as $$
declare
  v_total_boots bigint;
  v_crashes bigint;
  v_crash_pct double precision;
  v_threshold double precision;
  v_min_samples int;
  v_paused boolean := false;
begin
  select
    count(*) filter (where event_type in ('apply_success', 'boot_healthy', 'rollback_crash')),
    count(*) filter (where event_type = 'rollback_crash')
  into v_total_boots, v_crashes
  from public.telemetry_events
  where release_id = p_release_id
    and created_at >= now() - interval '24 hours';

  select coalesce(min(crash_threshold_pct), 1.5), coalesce(max(min_sample_size), 20)
  into v_threshold, v_min_samples
  from public.rollouts
  where release_id = p_release_id and is_active = true;

  if v_total_boots > 0 then
    v_crash_pct := (v_crashes::double precision / v_total_boots::double precision) * 100.0;
  else
    v_crash_pct := 0.0;
  end if;

  if v_total_boots >= v_min_samples and v_crash_pct >= v_threshold then
    update public.rollouts
    set is_active = false,
        paused_reason = format('Crash-Guard triggered: %.2f%% crash rate (%s/%s)', v_crash_pct, v_crashes, v_total_boots)
    where release_id = p_release_id and is_active = true;

    update public.releases
    set status = 'paused'
    where id = p_release_id and status = 'approved';

    v_paused := true;
  end if;

  return jsonb_build_object(
    'release_id', p_release_id,
    'total_boots', v_total_boots,
    'crashes', v_crashes,
    'crash_pct', round(v_crash_pct::numeric, 2),
    'threshold_pct', v_threshold,
    'auto_paused', v_paused
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- ROW-LEVEL SECURITY (RLS)
-- ---------------------------------------------------------------------------
create or replace function public.has_org_role(p_org_id uuid, p_roles text[])
returns boolean
language sql
stable
security definer
as $$
  select exists (
    select 1
    from public.organization_members m
    where m.org_id = p_org_id
      and m.user_id = auth.uid()
      and m.role = any(p_roles)
  );
$$;

alter table public.organizations enable row level security;
alter table public.organization_members enable row level security;
alter table public.apps enable row level security;
alter table public.releases enable row level security;
alter table public.rollouts enable row level security;
alter table public.assets enable row level security;
alter table public.feature_flags enable row level security;
alter table public.telemetry_events enable row level security;
alter table public.audit_logs enable row level security;

create policy orgs_select on public.organizations
  for select using (public.has_org_role(id, array['owner','admin','developer','viewer']));
create policy orgs_update on public.organizations
  for update using (public.has_org_role(id, array['owner','admin']));

create policy members_select on public.organization_members
  for select using (public.has_org_role(org_id, array['owner','admin','developer','viewer']));
create policy members_manage on public.organization_members
  for all using (public.has_org_role(org_id, array['owner','admin']));

create policy apps_select on public.apps
  for select using (public.has_org_role(org_id, array['owner','admin','developer','viewer']));
create policy apps_write on public.apps
  for all using (public.has_org_role(org_id, array['owner','admin','developer']));

create policy releases_select on public.releases
  for select using (
    exists (
      select 1 from public.apps a
      where a.id = releases.app_id
        and public.has_org_role(a.org_id, array['owner','admin','developer','viewer'])
    )
  );
create policy releases_write on public.releases
  for all using (
    exists (
      select 1 from public.apps a
      where a.id = releases.app_id
        and public.has_org_role(a.org_id, array['owner','admin','developer'])
    )
  );

create policy rollouts_select on public.rollouts
  for select using (
    exists (
      select 1 from public.releases r
      join public.apps a on a.id = r.app_id
      where r.id = rollouts.release_id
        and public.has_org_role(a.org_id, array['owner','admin','developer','viewer'])
    )
  );
create policy rollouts_write on public.rollouts
  for all using (
    exists (
      select 1 from public.releases r
      join public.apps a on a.id = r.app_id
      where r.id = rollouts.release_id
        and public.has_org_role(a.org_id, array['owner','admin'])
    )
  );

create policy assets_select on public.assets
  for select using (
    exists (
      select 1 from public.apps a
      where a.id = assets.app_id
        and public.has_org_role(a.org_id, array['owner','admin','developer','viewer'])
    )
  );
create policy assets_write on public.assets
  for all using (
    exists (
      select 1 from public.apps a
      where a.id = assets.app_id
        and public.has_org_role(a.org_id, array['owner','admin','developer'])
    )
  );

create policy flags_select on public.feature_flags
  for select using (
    exists (
      select 1 from public.apps a
      where a.id = feature_flags.app_id
        and public.has_org_role(a.org_id, array['owner','admin','developer','viewer'])
    )
  );
create policy flags_write on public.feature_flags
  for all using (
    exists (
      select 1 from public.apps a
      where a.id = feature_flags.app_id
        and public.has_org_role(a.org_id, array['owner','admin','developer'])
    )
  );

create policy telemetry_select on public.telemetry_events
  for select using (
    exists (
      select 1 from public.releases r
      join public.apps a on a.id = r.app_id
      where r.id = telemetry_events.release_id
        and public.has_org_role(a.org_id, array['owner','admin','developer','viewer'])
    )
  );
create policy telemetry_insert_service on public.telemetry_events
  for insert with check (true);

create policy audit_select on public.audit_logs
  for select using (public.has_org_role(org_id, array['owner','admin']));

