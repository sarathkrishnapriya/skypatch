import 'package:flutter/material.dart';
import 'package:skypatch_core/skypatch_core.dart';

import 'skypatch_client.dart';
import 'skypatch_sdui_renderer.dart';

/// Ultra-simple static API for SkyPatch — setup in 1 call, use anywhere.
///
/// ```dart
/// await SkyPatch.init(
///   endpoint: 'https://YOUR_PROJECT.supabase.co/functions/v1/',
///   appId: 'YOUR_APP_ID',
///   appVersion: '1.0.0',
/// );
///
/// SkyPatch.flag('show_banner');
/// SkyPatch.text('banner_title', 'Welcome!');
/// SkyPatch.screen('home_promo');
/// ```
class SkyPatch {
  SkyPatch._();

  static SkyPatchFlutterClient? _client;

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
    SkyPatchStorage? storage,
  }) async {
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
    await client.sync(deviceHash: deviceHash);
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
      onAction: onAction,
    );
  }
}
