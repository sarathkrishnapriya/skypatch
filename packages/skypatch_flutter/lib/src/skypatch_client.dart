import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:skypatch_core/skypatch_core.dart';

/// Persistent storage hook for active/previous release IDs, cached manifests,
/// and the trial-boot crash-safety flag.
/// Plug `SharedPreferences` or `flutter_secure_storage` in production apps.
abstract class SkyPatchStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}

class InMemorySkyPatchStorage implements SkyPatchStorage {
  final Map<String, String> _data = {};

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      _data.remove(key);
    } else {
      _data[key] = value;
    }
  }
}

class SkyPatchFlutterConfig {
  const SkyPatchFlutterConfig({
    required this.endpoint,
    required this.appId,
    required this.appVersion,
    this.channel = 'production',
    this.bootHealthyDelay = const Duration(seconds: 4),
    this.signatureVerifier = const StructuralSignatureVerifier(),
  });

  final Uri endpoint;
  final String appId;
  final String appVersion;
  final String channel;
  final Duration bootHealthyDelay;
  final SignatureVerifier signatureVerifier;
}

/// Cross-platform (Web + Android + iOS + Desktop) Flutter OTA Client with:
/// - Offline manifest caching (hydrates instantly on startup)
/// - Crash-safe trial-boot auto-rollback (restores previous manifest JSON)
/// - Remote config, feature flags, asset URLs & SDUI screens
class SkyPatchFlutterClient {
  SkyPatchFlutterClient({
    required this.config,
    SkyPatchStorage? storage,
    http.Client? httpClient,
  })  : _storage = storage ?? InMemorySkyPatchStorage(),
        _http = httpClient ?? http.Client();

  final SkyPatchFlutterConfig config;
  final SkyPatchStorage _storage;
  final http.Client _http;

  static const _kActiveRelease = 'skypatch.active_release_id';
  static const _kPrevRelease = 'skypatch.previous_release_id';
  static const _kTrialPending = 'skypatch.trial_pending';
  static const _kCachedManifest = 'skypatch.cached_manifest_json';
  static const _kPrevManifest = 'skypatch.previous_manifest_json';

  final Map<String, bool> _featureFlags = {};
  final Map<String, Object?> _remoteConfig = {};
  final Map<String, SduiScreen> _sduiScreens = {};
  final Map<String, String> _assetUrls = {};

  Timer? _healthyTimer;
  SkyPatchBootStateMachine _stateMachine = SkyPatchBootStateMachine();

  SkyPatchBootState get bootState => _stateMachine.snapshot.state;
  Map<String, bool> get featureFlags => Map.unmodifiable(_featureFlags);
  Map<String, Object?> get remoteConfig => Map.unmodifiable(_remoteConfig);

  bool isEnabled(String flagKey, {bool fallback = false}) =>
      _featureFlags[flagKey] ?? fallback;

  T getConfig<T>(String key, T fallback) {
    final val = _remoteConfig[key];
    return val is T ? val : fallback;
  }

  SduiScreen? getScreen(String screenId) => _sduiScreens[screenId];
  String? getAssetUrl(String logicalKey) => _assetUrls[logicalKey];

  void _applyManifest(SkyPatchManifest manifest) {
    _remoteConfig
      ..clear()
      ..addAll(manifest.config);
    _featureFlags
      ..clear()
      ..addAll(manifest.featureFlags);
    _sduiScreens
      ..clear()
      ..addAll(manifest.sduiScreens);
    _assetUrls.clear();
    for (final asset in manifest.assets) {
      _assetUrls[asset.logicalKey] = asset.url;
    }
  }

  Future<void> _hydrateFromStorage(String key) async {
    final raw = await _storage.read(key);
    if (raw == null || raw.isEmpty) return;
    try {
      final map = (jsonDecode(raw) as Map).cast<String, Object?>();
      _applyManifest(SkyPatchManifest.fromJson(map));
    } catch (_) {
      // Ignore corrupt cache entry and wait for next sync.
    }
  }

  /// Call at app startup before `runApp()`.
  /// - Automatically rolls back and restores the previous manifest if the last
  ///   trial boot crashed before calling `markHealthy()`.
  /// - Otherwise hydrates the cached manifest immediately so the app works offline.
  Future<BootStateSnapshot> initialize() async {
    final active = await _storage.read(_kActiveRelease);
    final prev = await _storage.read(_kPrevRelease);
    final pending = (await _storage.read(_kTrialPending)) == 'true';

    _stateMachine = SkyPatchBootStateMachine(
      initial: BootStateSnapshot(
        state: SkyPatchBootState.checkManifest,
        activeReleaseId: active,
        previousReleaseId: prev,
        trialPending: pending,
      ),
    );

    final snap = _stateMachine.onAppLaunch();
    if (snap.state == SkyPatchBootState.autoRollback) {
      final prevJson = await _storage.read(_kPrevManifest);
      await _storage.write(_kActiveRelease, snap.activeReleaseId);
      await _storage.write(_kCachedManifest, prevJson);
      await _storage.write(_kTrialPending, 'false');
      await _hydrateFromStorage(_kPrevManifest);
    } else {
      await _hydrateFromStorage(_kCachedManifest);
      if (pending) {
        _scheduleMarkHealthy();
      }
    }
    return snap;
  }

  void _scheduleMarkHealthy() {
    _healthyTimer?.cancel();
    _healthyTimer = Timer(config.bootHealthyDelay, markHealthy);
  }

  /// Marks the active release healthy after startup succeeds.
  Future<void> markHealthy() async {
    _healthyTimer?.cancel();
    _stateMachine.markHealthy();
    await _storage.write(_kTrialPending, 'false');
  }

  /// Syncs with the Supabase `/sync` Edge Function using cross-platform `package:http`
  /// (works on Web, Android, iOS, macOS, Windows, and Linux).
  Future<SkyPatchManifest?> sync({
    required String deviceHash,
    Uri? previewDeepLink,
    String? country,
    String? tenant,
  }) async {
    final previewReleaseId =
        previewDeepLink != null ? parsePreviewReleaseId(previewDeepLink) : null;
    final currentReleaseId = await _storage.read(_kActiveRelease);

    try {
      final url = config.endpoint.resolve('sync');
      final res = await _http.post(
        url,
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({
          'app_id': config.appId,
          'platform': 'flutter',
          'channel': config.channel,
          'app_version': config.appVersion,
          'device_hash': deviceHash,
          if (currentReleaseId != null) 'current_release_id': currentReleaseId,
          if (previewReleaseId != null) 'preview_release_id': previewReleaseId,
          if (country != null) 'country': country,
          if (tenant != null) 'tenant': tenant,
        }),
      );

      if (res.statusCode < 200 || res.statusCode >= 300) {
        _stateMachine.onNoUpdateOrOffline();
        return null;
      }

      final envelope = (jsonDecode(res.body) as Map).cast<String, Object?>();

      final rawFlags = envelope['feature_flags'];
      if (rawFlags is Map) {
        for (final entry in rawFlags.entries) {
          _featureFlags[entry.key.toString()] = entry.value == true;
        }
      }

      if (envelope['update_available'] != true || envelope['manifest'] is! Map) {
        _stateMachine.onNoUpdateOrOffline();
        return null;
      }

      final manifestMap = (envelope['manifest'] as Map).cast<String, Object?>();
      final manifest = SkyPatchManifest.fromJson(manifestMap);

      _stateMachine.onStartDownload(manifest.releaseId);
      _stateMachine.onDownloadComplete();

      final canonical = canonicalizeJson(stripSignatureField(manifestMap));
      final verified = config.signatureVerifier.verify(
        canonicalPayload: canonical,
        signatureBase64: manifest.signature,
        publicKeyId: manifest.publicKeyId,
      );

      if (!verified) {
        _stateMachine.onVerificationFailed('Ed25519 signature verification failed');
        return null;
      }

      final previousCachedJson = await _storage.read(_kCachedManifest);
      _applyManifest(manifest);

      final snap = _stateMachine.onVerificationSucceeded();
      await _storage.write(_kPrevRelease, snap.previousReleaseId);
      await _storage.write(_kPrevManifest, previousCachedJson);
      await _storage.write(_kActiveRelease, snap.activeReleaseId);
      await _storage.write(_kCachedManifest, jsonEncode(manifestMap));
      await _storage.write(_kTrialPending, 'true');
      return manifest;
    } catch (_) {
      _stateMachine.onNoUpdateOrOffline();
      return null;
    }
  }

  void dispose() {
    _healthyTimer?.cancel();
    _http.close();
  }
}
