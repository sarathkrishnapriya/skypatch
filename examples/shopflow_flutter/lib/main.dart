import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:skypatch_core/skypatch_core.dart';
import 'package:skypatch_flutter/skypatch_flutter.dart';

void main() {
  runApp(const ShopFlowDemoApp());
}

const Color kNavy = Color(0xFF0F172A);
const Color kSurface = Color(0xFF1E293B);
const Color kBorder = Color(0xFF334155);
const Color kCyan = Color(0xFF06B6D4);
const Color kIndigo = Color(0xFF6366F1);
const Color kGreen = Color(0xFF10B981);
const Color kAmber = Color(0xFFF59E0B);
const Color kRed = Color(0xFFEF4444);
const Color kMuted = Color(0xFF94A3B8);

// Override via --dart-define=SUPABASE_URL=... --dart-define=SKYPATCH_APP_ID=...
const String kDefaultEndpoint = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://degpgymvcitxtuvmzysu.supabase.co',
);
const String kDefaultAppId = String.fromEnvironment(
  'SKYPATCH_APP_ID',
  defaultValue: '11111111-1111-4111-8111-111111111101',
);

class ShopFlowDemoApp extends StatelessWidget {
  const ShopFlowDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ShopFlow — SkyPatch OTA Demo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: kNavy,
        colorScheme: const ColorScheme.dark(
          primary: kCyan,
          secondary: kIndigo,
          surface: kSurface,
        ),
        useMaterial3: true,
      ),
      home: const ShopFlowHomeScreen(),
    );
  }
}

class ShopFlowHomeScreen extends StatefulWidget {
  const ShopFlowHomeScreen({super.key});

  @override
  State<ShopFlowHomeScreen> createState() => _ShopFlowHomeScreenState();
}

class _ShopFlowHomeScreenState extends State<ShopFlowHomeScreen> {
  final _endpointCtrl = TextEditingController(text: kDefaultEndpoint);
  final _appIdCtrl = TextEditingController(text: kDefaultAppId);
  final _previewCtrl = TextEditingController(
    text: 'skypatch://preview?release_id=22222222-2222-4222-8222-222222222101',
  );
  final _deviceHash = 'demo-phone-01';

  final SkyPatchBootStateMachine _bootSm = SkyPatchBootStateMachine(
    initial: const BootStateSnapshot(
      state: SkyPatchBootState.verifiedStable,
      activeReleaseId: 'bundled-2.4.0',
    ),
  );

  bool _isSyncing = false;
  String _statusLog = 'Ready. Tap "Sync Now" to call your live SkyPatch /sync endpoint.';
  Map<String, bool> _flags = {'show_ota_banner': true};
  Map<String, Object?> _config = {};
  SduiScreen _activeScreen = _bundledFallbackScreen;

  static const SduiScreen _bundledFallbackScreen = SduiScreen(
    screenId: 'home_promo',
    version: 0,
    title: 'Bundled Fallback',
    root: SduiNode(
      type: SduiWidgetType.column,
      style: {'padding': 16, 'spacing': 12, 'cross_axis': 'stretch'},
      children: [
        SduiNode(
          type: SduiWidgetType.banner,
          text: 'Bundled Fallback Active',
          subtitle: 'Sync with SkyPatch to pull the latest signed OTA manifest & SDUI.',
          tone: 'info',
          visibleIfFlag: 'show_ota_banner',
        ),
        SduiNode(
          type: SduiWidgetType.card,
          style: {'background_color': '#1E293B', 'padding': 16},
          children: [
            SduiNode(
              type: SduiWidgetType.column,
              style: {'spacing': 8, 'cross_axis': 'start'},
              children: [
                SduiNode(
                  type: SduiWidgetType.text,
                  text: 'ShopFlow v2.4.0',
                  style: {'font_size': 20, 'font_weight': 'bold'},
                ),
                SduiNode(
                  type: SduiWidgetType.text,
                  text: 'Zero app store wait. Remote assets, flags, SDUI, and auto-rollback.',
                  style: {'font_size': 13, 'text_color': '#CBD5E1'},
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  );

  @override
  void dispose() {
    _endpointCtrl.dispose();
    _appIdCtrl.dispose();
    _previewCtrl.dispose();
    super.dispose();
  }

  Future<void> _sync({bool usePreview = false}) async {
    final base = _endpointCtrl.text.trim().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base/functions/v1/sync');
    final previewId = usePreview ? parsePreviewReleaseId(Uri.parse(_previewCtrl.text.trim())) : null;

    setState(() {
      _isSyncing = true;
      _statusLog = 'POST $uri ...';
    });

    try {
      final res = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'app_id': _appIdCtrl.text.trim(),
          'platform': 'flutter',
          'channel': 'production',
          'app_version': '2.4.0',
          'device_hash': _deviceHash,
          'current_release_id': _bootSm.snapshot.activeReleaseId,
          if (previewId != null) 'preview_release_id': previewId,
        }),
      );

      final bucket = computeRolloutBucket(_deviceHash, previewId ?? _appIdCtrl.text.trim());
      if (res.statusCode < 200 || res.statusCode >= 300) {
        setState(() {
          _statusLog = 'HTTP ${res.statusCode} from /sync:\n${res.body}';
        });
        return;
      }

      final envelope = jsonDecode(res.body) as Map<String, dynamic>;
      final rawFlags = envelope['feature_flags'] as Map<String, dynamic>?;
      final updateAvailable = envelope['update_available'] == true;
      final manifestMap = envelope['manifest'] as Map<String, dynamic>?;

      setState(() {
        if (rawFlags != null) {
          _flags = rawFlags.map((k, v) => MapEntry(k, v == true));
        }

        if (updateAvailable && manifestMap != null) {
          final relId = (manifestMap['release_id'] as String?) ?? previewId ?? 'remote-ota';
          _bootSm.onStartDownload(relId);
          _bootSm.onDownloadComplete();
          _bootSm.onVerificationSucceeded();

          final cfg = manifestMap['config'] as Map<String, dynamic>?;
          _config = cfg ?? {};

          final screens = manifestMap['sdui_screens'] as Map<String, dynamic>?;
          final home = screens?['home_promo'];
          if (home is Map<String, dynamic>) {
            _activeScreen = SduiScreen.fromJson(home.cast<String, Object?>());
          }
          _statusLog = 'Update staged (trialPending = true)!\n'
              'Release: $relId | Bucket: $bucket/99\n'
              'Config keys: ${_config.keys.toList()} | Flags: $_flags';
        } else {
          _bootSm.onNoUpdateOrOffline();
          _statusLog = 'No update available (bucket $bucket/99).\n'
              'Synced flags: $_flags';
        }
      });
    } catch (err) {
      setState(() {
        _bootSm.onNoUpdateOrOffline();
        _statusLog = 'Sync error (staying on current release): $err';
      });
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  void _simulateTrialCrash() {
    if (!_bootSm.snapshot.trialPending) {
      setState(() {
        _bootSm.onStartDownload('simulated-bad-patch-9.9.9');
        _bootSm.onDownloadComplete();
        _bootSm.onVerificationSucceeded();
      });
    }
    final snap = _bootSm.onAppLaunch();
    setState(() {
      _activeScreen = _bundledFallbackScreen;
      _statusLog = 'Simulated crash during trial boot!\n'
          'State: ${snap.state.name}\n'
          'Rolled back to: ${snap.activeReleaseId}\n'
          'Reason: ${snap.lastError}';
    });
    _sendTelemetry('rollback_crash');
  }

  void _markHealthy() {
    final snap = _bootSm.markHealthy();
    setState(() {
      _statusLog = 'markHealthy() called! Active release ${snap.activeReleaseId} is now verifiedStable.';
    });
    _sendTelemetry('boot_healthy');
  }

  Future<void> _sendTelemetry(String eventType) async {
    final releaseId = _bootSm.snapshot.activeReleaseId;
    if (releaseId == null || !releaseId.contains('-')) return;
    final base = _endpointCtrl.text.trim().replaceAll(RegExp(r'/+$'), '');
    try {
      await http.post(
        Uri.parse('$base/functions/v1/telemetry'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'events': [
            {
              'release_id': releaseId,
              'device_hash': _deviceHash,
              'event_type': eventType,
              'app_version': '2.4.0',
            }
          ],
        }),
      );
    } catch (_) {
      // Best-effort demo telemetry.
    }
  }

  @override
  Widget build(BuildContext context) {
    final snap = _bootSm.snapshot;
    final stateColor = switch (snap.state) {
      SkyPatchBootState.verifiedStable => kGreen,
      SkyPatchBootState.staged => kAmber,
      SkyPatchBootState.autoRollback => kRed,
      _ => kCyan,
    };

    return Scaffold(
      appBar: AppBar(
        backgroundColor: kSurface,
        title: const Row(
          children: [
            Icon(Icons.bolt_rounded, color: kCyan),
            SizedBox(width: 8),
            Text('ShopFlow — SkyPatch OTA Demo'),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Chip(
              backgroundColor: stateColor.withValues(alpha: 0.16),
              side: BorderSide(color: stateColor.withValues(alpha: 0.7)),
              label: Text(
                '${snap.state.name} • ${snap.activeReleaseId ?? "none"}',
                style: TextStyle(color: stateColor, fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Panel(
                  title: 'Live SDUI Viewport (7-Widget Renderer)',
                  child: SkyPatchSduiRenderer(
                    screen: _activeScreen,
                    featureFlags: _flags,
                    onAction: (a) => setState(() {
                      _statusLog = 'SDUI Action tapped: ${a.type.name} -> ${a.target ?? "none"}';
                    }),
                  ),
                ),
                const SizedBox(height: 16),
                _Panel(
                  title: 'Backend Connection & Controls',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _endpointCtrl,
                        decoration: const InputDecoration(labelText: 'Supabase Project URL'),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _appIdCtrl,
                        decoration: const InputDecoration(labelText: 'App ID (UUID)'),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _previewCtrl,
                        decoration: const InputDecoration(labelText: 'QR Preview Deep Link (skypatch://preview?...)'),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(backgroundColor: kCyan, foregroundColor: kNavy),
                            onPressed: _isSyncing ? null : () => _sync(),
                            icon: const Icon(Icons.sync_rounded),
                            label: const Text('Sync Now'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _isSyncing ? null : () => _sync(usePreview: true),
                            icon: const Icon(Icons.qr_code_2_rounded, color: kIndigo),
                            label: const Text('Preview QR Release'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _markHealthy,
                            icon: const Icon(Icons.check_circle_outline, color: kGreen),
                            label: const Text('markHealthy()'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _simulateTrialCrash,
                            icon: const Icon(Icons.warning_amber_rounded, color: kRed),
                            label: const Text('Simulate Crash → Auto-Rollback'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _Panel(
                  title: 'Sync / Telemetry Output',
                  child: SelectableText(
                    _statusLog,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: kMuted),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

