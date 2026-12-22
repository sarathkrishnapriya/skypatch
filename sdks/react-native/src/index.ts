// SkyPatch React Native SDK — Shared Manifest Contract, Rollback State Machine,
// Deterministic Rollout Bucketing, and SDUI Node Types.

export type SkyPatchPlatform = "flutter" | "react_native" | "ios" | "android";
export type UpdateMode = "silent" | "prompt" | "force";
export type BootState = "idle" | "trial_boot" | "verified_stable" | "rolled_back";

export interface SkyPatchAsset {
  logical_key: string;
  asset_type: "image" | "font" | "json" | "lottie" | "audio" | "video";
  url: string;
  sha256: string;
  size_bytes: number;
  version: number;
}

export interface SkyPatchBundle {
  runtime: "hermes_js" | "javascript_core" | "quickjs" | "dart_eval" | "rfw";
  url: string;
  sha256: string;
  size_bytes: number;
  compression: "none" | "gzip" | "zstd";
  entry_point?: string;
}

export interface SduiNode {
  id?: string;
  type: "column" | "row" | "text" | "image" | "button" | "card" | "banner";
  text?: string;
  subtitle?: string;
  image_key?: string;
  image_url?: string;
  tone?: "info" | "success" | "warning" | "danger";
  visible_if_flag?: string;
  style?: Record<string, string | number>;
  action?: {
    type: "navigate" | "open_url" | "flag_check" | "dismiss" | "eval_script";
    target?: string;
    params?: Record<string, unknown>;
  };
  children?: SduiNode[];
}

export interface SkyPatchManifest {
  manifest_version: "1.0";
  app_id: string;
  platform: SkyPatchPlatform;
  channel?: "dev" | "staging" | "beta" | "production";
  release_id: string;
  version_label: string;
  release_type: "bundle" | "asset_pack" | "sdui" | "config";
  update_mode: UpdateMode;
  min_app_version: string;
  created_at: string;
  bundle?: SkyPatchBundle | null;
  assets: SkyPatchAsset[];
  config: Record<string, unknown>;
  feature_flags: Record<string, boolean>;
  sdui_screens?: Record<string, { screen_id: string; version: number; root: SduiNode }>;
  public_key_id: string;
  signature: string;
}

export interface KeyValueStorage {
  getItem(key: string): Promise<string | null>;
  setItem(key: string, value: string): Promise<void>;
  removeItem(key: string): Promise<void>;
}

export interface SkyPatchConfig {
  endpoint: string;
  appId: string;
  appVersion: string;
  channel?: "dev" | "staging" | "beta" | "production";
  storage: KeyValueStorage;
  fetchImpl?: typeof fetch;
}

const KEY_ACTIVE = "skypatch.active_release_id";
const KEY_PREV = "skypatch.previous_release_id";
const KEY_PENDING = "skypatch.trial_pending";

export class SkyPatchRNClient {
  private flags: Record<string, boolean> = {};
  private remoteConfig: Record<string, unknown> = {};
  private readonly fetcher: typeof fetch;

  constructor(private readonly config: SkyPatchConfig) {
    this.fetcher = config.fetchImpl ?? fetch;
  }

  getFeatureFlag(key: string, fallback = false): boolean {
    return this.flags[key] ?? fallback;
  }

  getConfigValue<T>(key: string, fallback: T): T {
    return (this.remoteConfig[key] as T | undefined) ?? fallback;
  }

  async checkTrialBootOnLaunch(): Promise<BootState> {
    const pending = await this.config.storage.getItem(KEY_PENDING);
    if (pending === "true") {
      const prev = await this.config.storage.getItem(KEY_PREV);
      if (prev) {
        await this.config.storage.setItem(KEY_ACTIVE, prev);
      } else {
        await this.config.storage.removeItem(KEY_ACTIVE);
      }
      await this.config.storage.setItem(KEY_PENDING, "false");
      return "rolled_back";
    }
    return "verified_stable";
  }

  async markHealthy(): Promise<void> {
    await this.config.storage.setItem(KEY_PENDING, "false");
  }

  parsePreviewReleaseId(url: string): string | null {
    try {
      const parsed = new URL(url);
      if (parsed.protocol === "skypatch:" && parsed.hostname === "preview") {
        return parsed.searchParams.get("release_id");
      }
      return null;
    } catch {
      return null;
    }
  }

  async sync(
    deviceHash: string,
    options?: { previewReleaseId?: string | null; country?: string; tenant?: string }
  ): Promise<SkyPatchManifest | null> {
    const currentReleaseId = await this.config.storage.getItem(KEY_ACTIVE);
    const res = await this.fetcher(`${this.config.endpoint.replace(/\/$/, "")}/sync`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        app_id: this.config.appId,
        platform: "react_native",
        channel: this.config.channel ?? "production",
        app_version: this.config.appVersion,
        device_hash: deviceHash,
        current_release_id: currentReleaseId,
        preview_release_id: options?.previewReleaseId ?? null,
        country: options?.country,
        tenant: options?.tenant,
      }),
    });

    if (!res.ok) return null;
    const envelope = (await res.json()) as {
      update_available: boolean;
      manifest?: SkyPatchManifest | null;
      feature_flags?: Record<string, boolean>;
    };

    if (envelope.feature_flags) {
      this.flags = { ...envelope.feature_flags };
    }
    if (!envelope.update_available || !envelope.manifest) return null;

    this.remoteConfig = { ...(envelope.manifest.config ?? {}) };
    this.flags = { ...this.flags, ...(envelope.manifest.feature_flags ?? {}) };

    if (currentReleaseId) {
      await this.config.storage.setItem(KEY_PREV, currentReleaseId);
    }
    await this.config.storage.setItem(KEY_ACTIVE, envelope.manifest.release_id);
    await this.config.storage.setItem(KEY_PENDING, "true");

    return envelope.manifest;
  }
}

