import 'dart:async';

import 'package:flutter/material.dart';
import 'package:skypatch_core/skypatch_core.dart';

import 'skypatch_client.dart';
import 'skypatch_sdui_renderer.dart';

/// Ultra-simple static API for SkyPatch — setup in 1 call, use anywhere.
///
/// Includes **Zero-Restart Live Apply**: wrap any widget with `SkyPatch.live(...)`
/// and it rebuilds automatically whenever a new patch arrives!
///
/// ```dart
/// await SkyPatch.init(
///   endpoint: 'https://YOUR_PROJECT.supabase.co/functions/v1/',
///   appId: 'YOUR_APP_ID',
///   appVersion: '1.0.0',
/// );
///
/// SkyPatch.live(() => Text(SkyPatch.text('banner_text', 'Welcome!')));
/// ```
class SkyPatch {
  SkyPatch._();

  static SkyPatchFlutterClient? _client;
  static String _deviceHash = 'default-device';
  static Timer? _autoSyncTimer;
  static final Map<String, SkyPatchCustomWidgetBuilder> _customWidgets = {};

  /// Registers **any custom Flutter widget** so SDUI manifests can render it
  /// remotely by setting `id` or `style: { "widget": "<name>" }`.
  static void registerWidget(String name, SkyPatchCustomWidgetBuilder builder) {
    _customWidgets[name] = builder;
  }

  /// Increments every time a new patch is applied — triggers live UI rebuilds.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static SkyPatchFlutterClient get instance {
    final c = _client;
    if (c == null) {
      throw StateError('Call SkyPatch.init(...) before using SkyPatch.');
    }
    return c;
  }

  /// Initializes auto-rollback safety and syncs the latest patch in one call.
  static Future<void> init({
    required String endpoint,
    required String appId,
    required String appVersion,
    String deviceHash = 'default-device',
    String channel = 'production',
    Duration? autoSyncInterval,
    SkyPatchStorage? storage,
  }) async {
    _deviceHash = deviceHash;
    final client = SkyPatchFlutterClient(
      config: SkyPatchFlutterConfig(
        endpoint: Uri.parse(endpoint),
        appId: appId,
        appVersion: appVersion,
        channel: channel,
      ),
      storage: storage,
    );
    _client = client;
    await client.initialize();
    await refresh();

    if (autoSyncInterval != null) {
      startAutoSync(autoSyncInterval);
    }
  }

  /// Re-checks for updates in the background and rebuilds live widgets
  /// immediately — **no app restart required**.
  static Future<bool> refresh({Uri? previewDeepLink}) async {
    final c = _client;
    if (c == null) return false;
    final manifest = await c.sync(
      deviceHash: _deviceHash,
      previewDeepLink: previewDeepLink,
    );
    revision.value++;
    return manifest != null;
  }

  /// Starts silent background polling for zero-restart live updates.
  static void startAutoSync(Duration interval) {
    _autoSyncTimer?.cancel();
    _autoSyncTimer = Timer.periodic(interval, (_) {
      refresh();
    });
  }

  /// Stops silent background polling.
  static void stopAutoSync() {
    _autoSyncTimer?.cancel();
    _autoSyncTimer = null;
  }

  /// Read a remote feature flag (ON/OFF switch).
  static bool flag(String key, {bool fallback = false}) =>
      _client?.isEnabled(key, fallback: fallback) ?? fallback;

  /// Read a remote text/config value.
  static String text(String key, [String fallback = '']) =>
      _client?.getConfig<String>(key, fallback) ?? fallback;

  /// Read any typed remote config value.
  static T value<T>(String key, T fallback) =>
      _client?.getConfig<T>(key, fallback) ?? fallback;

  /// Get a remote asset URL by logical key.
  static String? asset(String key) => _client?.getAssetUrl(key);

  /// Render a live SDUI screen directly as a Flutter Widget.
  static Widget screen(
    String screenId, {
    Widget fallback = const SizedBox.shrink(),
    SduiActionHandler? onAction,
  }) {
    final s = _client?.getScreen(screenId);
    if (s == null) return fallback;
    return SkyPatchSduiRenderer(
      screen: s,
      featureFlags: _client?.featureFlags ?? const {},
      assetUrlResolver: _client?.getAssetUrl,
      customBuilders: _customWidgets,
      onAction: onAction,
    );
  }

  /// Wraps any widget so it **automatically rebuilds with zero restart**
  /// whenever `SkyPatch.refresh()` or `autoSyncInterval` receives a new patch.
  static Widget live(Widget Function() builder) {
    return ValueListenableBuilder<int>(
      valueListenable: revision,
      builder: (_, __, ___) => builder(),
    );
  }
}
