import 'package:flutter/material.dart';
import 'package:skypatch_core/skypatch_core.dart';
import 'package:skypatch_flutter/skypatch_flutter.dart';

import 'sdui_builder_view.dart';
import 'supabase_config.dart';
import 'supabase_repository.dart';

void main() {
  runApp(const SkyPatchDashboardApp());
}

// SkyPatch Brand Palette
const Color kNavy = Color(0xFF0F172A);
const Color kSurface = Color(0xFF1E293B);
const Color kSurfaceAlt = Color(0xFF0B1220);
const Color kBorder = Color(0xFF334155);
const Color kCyan = Color(0xFF06B6D4);
const Color kIndigo = Color(0xFF6366F1);
const Color kGreen = Color(0xFF10B981);
const Color kAmber = Color(0xFFF59E0B);
const Color kRed = Color(0xFFEF4444);
const Color kText = Color(0xFFF8FAFC);
const Color kMuted = Color(0xFF94A3B8);

class SkyPatchDashboardApp extends StatelessWidget {
  const SkyPatchDashboardApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SkyPatch — Unified OTA Admin',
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
      home: const DashboardShell(),
    );
  }
}

class DashboardShell extends StatefulWidget {
  const DashboardShell({super.key});

  @override
  State<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell> {
  int _selectedIndex = 0;
  SkyPatchSupabaseRepository _repo =
      SkyPatchSupabaseRepository(config: SkyPatchSupabaseConfig.fromEnv());

  bool _isLiveMode = false;
  bool _isSyncing = false;
  String? _defaultAppId;
  String _currentUser = 'reviewer@skypatch.dev';

  List<DashboardReleaseRecord> _releases = _buildDemoReleases();
  Map<String, bool> _flags = {
    'show_ota_banner': true,
    'new_checkout_flow': true,
    'enable_dark_promo': false,
    'jsc_hotfix_v1': true,
  };
  List<DashboardAuditRecord> _auditLogs = _buildDemoAuditLogs();

  final _versionCtrl = TextEditingController(text: '2.5.0+14');
  final _notesCtrl = TextEditingController(text: 'Updated home promo banner via SDUI');
  String _draftPlatform = 'flutter';
  String _draftType = 'sdui';
  String _draftMode = 'silent';

  static List<DashboardReleaseRecord> _buildDemoReleases() => [
        DashboardReleaseRecord(
          id: '22222222-2222-4222-8222-222222222101',
          appId: '11111111-1111-4111-8111-111111111101',
          appName: 'ShopFlow Flutter',
          platform: 'flutter',
          version: '2.4.0+12',
          type: 'bundle',
          updateMode: 'silent',
          status: 'approved',
          channel: 'production',
          rolloutPct: 50,
          crashThresholdPct: 1.5,
          createdBy: 'dev@skypatch.dev',
          approvedBy: 'lead@skypatch.dev',
          crashes: 4,
          boots: 2480,
          notes: 'dart_eval checkout fix + hero_banner WebP refresh',
        ),
        DashboardReleaseRecord(
          id: '22222222-2222-4222-8222-222222222102',
          appId: '11111111-1111-4111-8111-111111111101',
          appName: 'ShopFlow Flutter',
          platform: 'flutter',
          version: '2.4.1+13',
          type: 'sdui',
          updateMode: 'prompt',
          status: 'pending_approval',
          channel: 'staging',
          rolloutPct: 100,
          crashThresholdPct: 1.5,
          createdBy: 'dev@skypatch.dev',
          notes: 'Monsoon Flash Sale SDUI promo banner',
        ),
        DashboardReleaseRecord(
          id: '22222222-2222-4222-8222-222222222103',
          appId: '11111111-1111-4111-8111-111111111103',
          appName: 'ShopFlow iOS',
          platform: 'ios',
          version: '1.8.2+4',
          type: 'asset_pack',
          updateMode: 'silent',
          status: 'approved',
          channel: 'production',
          rolloutPct: 25,
          crashThresholdPct: 1.0,
          createdBy: 'ios@skypatch.dev',
          approvedBy: 'lead@skypatch.dev',
          crashes: 2,
          boots: 810,
          notes: 'JavaScriptCore pricing rule + localized fonts',
        ),
        DashboardReleaseRecord(
          id: '22222222-2222-4222-8222-222222222104',
          appId: '11111111-1111-4111-8111-111111111104',
          appName: 'ShopFlow Android',
          platform: 'android',
          version: '3.1.0+8',
          type: 'bundle',
          updateMode: 'silent',
          status: 'approved',
          channel: 'beta',
          rolloutPct: 10,
          crashThresholdPct: 2.0,
          createdBy: 'android@skypatch.dev',
          approvedBy: 'lead@skypatch.dev',
          crashes: 0,
          boots: 340,
          notes: 'QuickJS loyalty calculator patch',
        ),
      ];

  static List<DashboardAuditRecord> _buildDemoAuditLogs() => const [
        DashboardAuditRecord(
          timestamp: '2026-12-21 15:42 UTC',
          actor: 'lead@skypatch.dev',
          action: 'APPROVE_RELEASE',
          target: 'ShopFlow Flutter 2.4.0+12',
        ),
        DashboardAuditRecord(
          timestamp: '2026-12-21 15:30 UTC',
          actor: 'dev@skypatch.dev',
          action: 'SUBMIT_FOR_APPROVAL',
          target: 'ShopFlow Flutter 2.4.1+13',
        ),
        DashboardAuditRecord(
          timestamp: '2026-12-20 19:15 UTC',
          actor: 'system:edge-sign',
          action: 'ED25519_SIGN_MANIFEST',
          target: 'ShopFlow iOS 1.8.2+4',
        ),
      ];

  @override
  void initState() {
    super.initState();
    if (_repo.isConfigured) {
      _refreshFromSupabase();
    }
  }

  @override
  void dispose() {
    _versionCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshFromSupabase() async {
    if (!_repo.isConfigured) return;
    setState(() => _isSyncing = true);
    try {
      final snap = await _repo.fetchDashboard();
      if (!mounted) return;
      setState(() {
        _isLiveMode = true;
        _releases = snap.releases;
        _flags = snap.flags;
        _auditLogs = snap.auditLogs;
        _defaultAppId = snap.defaultAppId;
      });
    } catch (err) {
      if (!mounted) return;
      _toast('Supabase load failed — staying in Demo Mode: $err', isError: true);
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  SduiScreen get _previewScreen => SduiScreen(
        screenId: 'home_promo',
        version: 1,
        title: 'Live SDUI Preview',
        root: SduiNode(
          type: SduiWidgetType.column,
          style: const {'padding': 14, 'spacing': 10, 'cross_axis': 'stretch'},
          children: [
            const SduiNode(
              type: SduiWidgetType.banner,
              text: 'Instant OTA Update Active',
              subtitle: 'Ed25519 verified • Zero-egress R2 CDN',
              tone: 'info',
              visibleIfFlag: 'show_ota_banner',
            ),
            SduiNode(
              type: SduiWidgetType.card,
              style: const {'background_color': '#1E293B', 'padding': 16},
              children: [
                SduiNode(
                  type: SduiWidgetType.column,
                  style: const {'spacing': 8, 'cross_axis': 'start'},
                  children: [
                    SduiNode(
                      type: SduiWidgetType.text,
                      text: 'Release ${_versionCtrl.text}',
                      style: const {'font_size': 18, 'font_weight': 'bold'},
                    ),
                    SduiNode(
                      type: SduiWidgetType.text,
                      text: _notesCtrl.text,
                      style: const {'font_size': 13, 'text_color': '#CBD5E1'},
                    ),
                    const SduiNode(
                      type: SduiWidgetType.button,
                      text: 'Preview Patch',
                      action: SduiAction(type: SduiActionType.navigate, target: '/preview'),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      );

  void _log(String action, String target, {String? actor}) {
    final now = DateTime.now().toUtc().toIso8601String().replaceFirst('T', ' ').substring(0, 16);
    _auditLogs.insert(
      0,
      DashboardAuditRecord(
        timestamp: '$now UTC',
        actor: actor ?? _currentUser,
        action: action,
        target: target,
      ),
    );
  }

  Future<void> _showConnectDialog() async {
    final urlCtrl = TextEditingController(text: _repo.config.url);
    final keyCtrl = TextEditingController(text: _repo.config.anonKey);
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kSurface,
        title: const Text('Connect Live Supabase'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: urlCtrl,
                decoration: const InputDecoration(
                  labelText: 'SUPABASE_URL',
                  hintText: 'https://YOUR_PROJECT.supabase.co',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: keyCtrl,
                decoration: const InputDecoration(labelText: 'SUPABASE_ANON_KEY'),
              ),
              const SizedBox(height: 14),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('Optional Sign-In (for Maker-Checker approvals)',
                    style: TextStyle(color: kMuted, fontSize: 12)),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: emailCtrl,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: passCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              setState(() {
                _isLiveMode = false;
                _currentUser = 'reviewer@skypatch.dev';
                _releases = _buildDemoReleases();
                _auditLogs = _buildDemoAuditLogs();
                _repo.signOut();
              });
              Navigator.of(ctx).pop();
              _toast('Switched back to Demo Mode.');
            },
            child: const Text('Use Demo Mode'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: kCyan, foregroundColor: kNavy),
            onPressed: () async {
              final nextRepo = SkyPatchSupabaseRepository(
                config: SkyPatchSupabaseConfig(url: urlCtrl.text, anonKey: keyCtrl.text),
              );
              if (!nextRepo.isConfigured) {
                _toast('Enter both SUPABASE_URL and SUPABASE_ANON_KEY.', isError: true);
                return;
              }
              try {
                if (emailCtrl.text.trim().isNotEmpty && passCtrl.text.isNotEmpty) {
                  final session = await nextRepo.signInWithPassword(
                    email: emailCtrl.text.trim(),
                    password: passCtrl.text,
                  );
                  _currentUser = session.email;
                }
                _repo = nextRepo;
                if (ctx.mounted) Navigator.of(ctx).pop();
                await _refreshFromSupabase();
                _toast('Connected to live Supabase.');
              } catch (err) {
                _toast('Connection failed: $err', isError: true);
              }
            },
            child: const Text('Connect'),
          ),
        ],
      ),
    );
  }

  Future<void> _submitDraft(String draftId) async {
    if (_isLiveMode && _defaultAppId != null) {
      try {
        await _repo.createDraftRelease(
          appId: _defaultAppId!,
          versionLabel: _versionCtrl.text.trim(),
          releaseType: _draftType,
          updateMode: _draftMode,
          notes: _notesCtrl.text.trim(),
        );
        await _refreshFromSupabase();
        _toast('Draft persisted to Supabase and queued for Maker-Checker.');
      } catch (err) {
        _toast('Draft failed: $err', isError: true);
      }
      return;
    }

    setState(() {
      _releases.insert(
        0,
        DashboardReleaseRecord(
          id: draftId,
          appId: '11111111-1111-4111-8111-111111111101',
          appName: 'ShopFlow ($_draftPlatform)',
          platform: _draftPlatform,
          version: _versionCtrl.text.trim(),
          type: _draftType,
          updateMode: _draftMode,
          status: 'pending_approval',
          channel: 'staging',
          rolloutPct: 10,
          crashThresholdPct: 1.5,
          createdBy: 'dev@skypatch.dev',
          notes: _notesCtrl.text.trim(),
        ),
      );
      _log('CREATE_DRAFT', '$_draftPlatform ${_versionCtrl.text}');
    });
    _toast('Draft created and submitted for Maker-Checker approval.');
  }

  Future<void> _approveRelease(DashboardReleaseRecord r) async {
    if (_isLiveMode) {
      try {
        await _repo.approveAndSignRelease(releaseId: r.id, publishToR2: false);
        await _refreshFromSupabase();
        _toast('Approved & signed ${r.version} via Edge Function.');
      } catch (err) {
        _toast('Approve/sign failed: $err', isError: true);
      }
      return;
    }

    if (r.createdBy == _currentUser) {
      _toast('Maker-Checker blocked: approver must differ from creator.', isError: true);
      return;
    }
    setState(() {
      r.status = 'approved';
      r.approvedBy = _currentUser;
      _log('APPROVE_RELEASE', '${r.appName} ${r.version}');
    });
    _toast('Approved ${r.version} and queued for Ed25519 signing.');
  }

  Future<void> _persistRollout(DashboardReleaseRecord r, {bool? isActive}) async {
    if (!_isLiveMode) return;
    try {
      await _repo.updateRollout(
        releaseId: r.id,
        channel: r.channel,
        percentage: r.rolloutPct,
        crashThresholdPct: r.crashThresholdPct,
        isActive: isActive,
      );
    } catch (err) {
      _toast('Rollout save failed: $err', isError: true);
    }
  }

  void _simulateCrashBurst(DashboardReleaseRecord r) {
    setState(() {
      r.crashes += 50;
      r.boots += 50;
      final decision = evaluateCrashGuard(
        totalBoots: r.boots,
        crashes: r.crashes,
        thresholdPercent: r.crashThresholdPct,
      );
      if (decision.shouldAutoPause) {
        r.status = 'paused';
        _log(
          'CRASH_GUARD_AUTO_PAUSE',
          '${r.appName} ${r.version} (${decision.crashPercent}%)',
          actor: 'system:crash-guard',
        );
        _toast(
          'Crash-Guard auto-paused ${r.version} at ${decision.crashPercent}% (Slack/Discord alert sent).',
          isError: true,
        );
      }
    });
  }

  void _toast(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? kRed : kCyan,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const navItems = [
      (Icons.dashboard_outlined, 'Overview'),
      (Icons.cloud_upload_outlined, 'Upload & Diff'),
      (Icons.widgets_outlined, 'SDUI Builder'),
      (Icons.tune_outlined, 'Rollout & Guard'),
      (Icons.verified_user_outlined, 'Approvals'),
      (Icons.history_outlined, 'Audit & Flags'),
    ];

    return Scaffold(
      body: Row(
        children: [
          Container(
            width: 240,
            decoration: const BoxDecoration(
              color: kSurfaceAlt,
              border: Border(right: BorderSide(color: kBorder)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Row(
                    children: [
                      Icon(Icons.bolt_rounded, color: kCyan, size: 28),
                      SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('SkyPatch', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                          Text('Unified OTA Platform', style: TextStyle(fontSize: 11, color: kMuted)),
                        ],
                      ),
                    ],
                  ),
                ),
                const Divider(color: kBorder, height: 1),
                const SizedBox(height: 12),
                for (var i = 0; i < navItems.length; i++)
                  _NavTile(
                    icon: navItems[i].$1,
                    label: navItems[i].$2,
                    selected: _selectedIndex == i,
                    onTap: () => setState(() => _selectedIndex = i),
                  ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: kSurface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _isLiveMode ? kGreen : kBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.circle,
                              size: 8,
                              color: _isLiveMode ? kGreen : kAmber,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _isLiveMode ? 'Live Supabase' : 'Demo Mode',
                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        const Text('R2 Egress: ₹0 forever', style: TextStyle(color: kCyan, fontSize: 11)),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: _isSyncing ? null : _showConnectDialog,
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              side: const BorderSide(color: kBorder),
                            ),
                            child: Text(
                              _isLiveMode ? 'Connection' : 'Connect Supabase',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: switch (_selectedIndex) {
                0 => _buildOverview(),
                1 => _buildUploadDiff(),
                2 => SduiBuilderView(
                    featureFlags: _flags,
                    onNotify: (msg) => _toast(msg),
                  ),
                3 => _buildRolloutGuard(),
                4 => _buildApprovals(),
                _ => _buildAuditFlags(),
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOverview() {
    final activeCount = _releases.where((r) => r.status == 'approved').length;
    final pendingCount = _releases.where((r) => r.status == 'pending_approval').length;
    final pausedCount = _releases.where((r) => r.status == 'paused').length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Fleet Overview', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        const Text(
          'Store-safe OTA across Flutter, React Native, Native iOS (Swift), and Native Android (Kotlin).',
          style: TextStyle(color: kMuted),
        ),
        const SizedBox(height: 22),
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            _KpiCard(title: 'Approved Releases', value: '$activeCount', accent: kCyan),
            _KpiCard(title: 'Pending Maker-Checker', value: '$pendingCount', accent: kAmber),
            _KpiCard(title: 'Crash-Guard Paused', value: '$pausedCount', accent: kRed),
            const _KpiCard(title: 'CDN Egress Cost', value: '₹0', accent: kGreen),
          ],
        ),
        const SizedBox(height: 28),
        const Text('Platform Capability Matrix', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        _CardBox(
          child: Table(
            columnWidths: const {0: FlexColumnWidth(2), 1: FlexColumnWidth(2), 2: FlexColumnWidth(1.5)},
            children: const [
              TableRow(children: [
                Padding(padding: EdgeInsets.all(10), child: Text('Platform', style: TextStyle(fontWeight: FontWeight.bold, color: kMuted))),
                Padding(padding: EdgeInsets.all(10), child: Text('Interpreted Code Push', style: TextStyle(fontWeight: FontWeight.bold, color: kMuted))),
                Padding(padding: EdgeInsets.all(10), child: Text('Integrity', style: TextStyle(fontWeight: FontWeight.bold, color: kMuted))),
              ]),
              TableRow(children: [
                Padding(padding: EdgeInsets.all(10), child: Text('Flutter')),
                Padding(padding: EdgeInsets.all(10), child: Text('rfw / dart_eval + SDUI')),
                Padding(padding: EdgeInsets.all(10), child: Text('Ed25519 + SHA-256', style: TextStyle(color: kGreen))),
              ]),
              TableRow(children: [
                Padding(padding: EdgeInsets.all(10), child: Text('React Native')),
                Padding(padding: EdgeInsets.all(10), child: Text('JS / Hermes bundle OTA')),
                Padding(padding: EdgeInsets.all(10), child: Text('Ed25519 + SHA-256', style: TextStyle(color: kGreen))),
              ]),
              TableRow(children: [
                Padding(padding: EdgeInsets.all(10), child: Text('iOS (Swift)')),
                Padding(padding: EdgeInsets.all(10), child: Text('JavaScriptCore + SwiftUI SDUI')),
                Padding(padding: EdgeInsets.all(10), child: Text('CryptoKit Ed25519', style: TextStyle(color: kGreen))),
              ]),
              TableRow(children: [
                Padding(padding: EdgeInsets.all(10), child: Text('Android (Kotlin)')),
                Padding(padding: EdgeInsets.all(10), child: Text('QuickJS + Compose SDUI')),
                Padding(padding: EdgeInsets.all(10), child: Text('JCA Ed25519', style: TextStyle(color: kGreen))),
              ]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildUploadDiff() {
    final draftId = 'draft-${DateTime.now().millisecondsSinceEpoch}';
    final previewLink = 'skypatch://preview?release_id=$draftId';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Upload Release & SDUI Preview', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth > 760;
            final formCard = _CardBox(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Draft Metadata', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _versionCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(labelText: 'Version Label (semver+build)'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _notesCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(labelText: 'Release Notes / Diff Summary'),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      DropdownButton<String>(
                        value: _draftPlatform,
                        items: const [
                          DropdownMenuItem(value: 'flutter', child: Text('Flutter')),
                          DropdownMenuItem(value: 'react_native', child: Text('React Native')),
                          DropdownMenuItem(value: 'ios', child: Text('iOS (Swift)')),
                          DropdownMenuItem(value: 'android', child: Text('Android (Kotlin)')),
                        ],
                        onChanged: (v) => setState(() => _draftPlatform = v ?? 'flutter'),
                      ),
                      DropdownButton<String>(
                        value: _draftType,
                        items: const [
                          DropdownMenuItem(value: 'bundle', child: Text('bundle')),
                          DropdownMenuItem(value: 'asset_pack', child: Text('asset_pack')),
                          DropdownMenuItem(value: 'sdui', child: Text('sdui')),
                          DropdownMenuItem(value: 'config', child: Text('config')),
                        ],
                        onChanged: (v) => setState(() => _draftType = v ?? 'sdui'),
                      ),
                      DropdownButton<String>(
                        value: _draftMode,
                        items: const [
                          DropdownMenuItem(value: 'silent', child: Text('silent')),
                          DropdownMenuItem(value: 'prompt', child: Text('prompt')),
                          DropdownMenuItem(value: 'force', child: Text('force')),
                        ],
                        onChanged: (v) => setState(() => _draftMode = v ?? 'silent'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SelectableText('QR QA Preview URI: $previewLink', style: const TextStyle(color: kCyan, fontSize: 12)),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: kCyan, foregroundColor: kNavy),
                    onPressed: () => _submitDraft(draftId),
                    icon: const Icon(Icons.upload_rounded),
                    label: const Text('Submit for Maker-Checker'),
                  ),
                ],
              ),
            );

            final previewCard = _CardBox(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Live 7-Widget SDUI Renderer Preview', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: kNavy, borderRadius: BorderRadius.circular(14)),
                    child: SkyPatchSduiRenderer(
                      screen: _previewScreen,
                      featureFlags: _flags,
                      onAction: (a) => _toast('SDUI Action: ${a.type.name} -> ${a.target ?? "none"}'),
                    ),
                  ),
                ],
              ),
            );

            if (isWide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: formCard),
                  const SizedBox(width: 20),
                  Expanded(child: previewCard),
                ],
              );
            }
            return Column(
              children: [
                formCard,
                const SizedBox(height: 20),
                previewCard,
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildRolloutGuard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Staged Rollout & Fleet Crash-Guard', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        const SizedBox(height: 18),
        for (final r in _releases)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _CardBox(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('${r.appName} • ${r.version}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      _StatusChip(status: r.status),
                      Text('Channel: ${r.channel}', style: const TextStyle(color: kMuted)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Canary Rollout: ${r.rolloutPct}%  |  Crash-Guard Threshold: ${r.crashThresholdPct.toStringAsFixed(1)}%  |  Boots: ${r.boots} (Crashes: ${r.crashes})',
                    style: const TextStyle(color: kMuted, fontSize: 13),
                  ),
                  Slider(
                    value: r.rolloutPct.toDouble(),
                    min: 0,
                    max: 100,
                    divisions: 20,
                    label: '${r.rolloutPct}%',
                    activeColor: kCyan,
                    onChanged: (v) => setState(() => r.rolloutPct = v.round()),
                    onChangeEnd: (_) => _persistRollout(r),
                  ),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 260,
                        child: Row(
                          children: [
                            const Text('Threshold:', style: TextStyle(fontSize: 12, color: kMuted)),
                            Expanded(
                              child: Slider(
                                value: r.crashThresholdPct,
                                min: 0.5,
                                max: 5.0,
                                divisions: 9,
                                label: '${r.crashThresholdPct.toStringAsFixed(1)}%',
                                activeColor: kIndigo,
                                onChanged: (v) => setState(() => r.crashThresholdPct = v),
                                onChangeEnd: (_) => _persistRollout(r),
                              ),
                            ),
                          ],
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _simulateCrashBurst(r),
                        icon: const Icon(Icons.warning_amber_rounded, color: kAmber, size: 18),
                        label: const Text('Simulate Crash Spike'),
                      ),
                      OutlinedButton(
                        onPressed: () {
                          setState(() {
                            r.status = 'rolled_back';
                            r.rolloutPct = 0;
                            _log('KILL_SWITCH_ROLLBACK', '${r.appName} ${r.version}');
                          });
                          _persistRollout(r, isActive: false);
                        },
                        child: const Text('Kill-Switch', style: TextStyle(color: kRed)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildApprovals() {
    final pending = _releases.where((r) => r.status == 'pending_approval').toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Maker-Checker Approvals', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text('Signed in as $_currentUser. Self-approval is strictly blocked.', style: const TextStyle(color: kMuted)),
        const SizedBox(height: 18),
        if (pending.isEmpty) const _CardBox(child: Text('No releases waiting for approval.')),
        for (final r in pending)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _CardBox(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${r.appName} • ${r.version}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                        const SizedBox(height: 4),
                        Text('Created by ${r.createdBy} • ${r.notes}', style: const TextStyle(color: kMuted, fontSize: 13)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: kGreen, foregroundColor: kNavy),
                    onPressed: () => _approveRelease(r),
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text('Approve & Sign'),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildAuditFlags() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Feature Flags & Audit Logs', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        const SizedBox(height: 18),
        const Text('Live Feature Flags', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        _CardBox(
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              children: _flags.keys.map((key) {
                return SwitchListTile(
                  title: Text(key),
                  value: _flags[key] ?? false,
                  activeThumbColor: kCyan,
                  onChanged: (v) async {
                    setState(() {
                      _flags[key] = v;
                      _log('TOGGLE_FLAG', '$key = $v');
                    });
                    if (_isLiveMode) {
                      try {
                        await _repo.toggleFeatureFlag(key: key, enabled: v);
                      } catch (err) {
                        _toast('Flag sync failed: $err', isError: true);
                      }
                    }
                  },
                );
              }).toList(),
            ),
          ),
        ),
        const SizedBox(height: 24),
        const Text('Immutable Trigger Audit Log', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        _CardBox(
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              children: _auditLogs
                  .map(
                    (e) => ListTile(
                      dense: true,
                      leading: const Icon(Icons.shield_outlined, color: kIndigo, size: 18),
                      title: Text('${e.action} — ${e.target}'),
                      subtitle: Text('${e.actor} • ${e.timestamp}', style: const TextStyle(color: kMuted, fontSize: 12)),
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
      ],
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          selected: selected,
          selectedTileColor: kCyan.withValues(alpha: 0.14),
          leading: Icon(icon, color: selected ? kCyan : kMuted, size: 20),
          title: Text(
            label,
            style: TextStyle(
              color: selected ? kCyan : kText,
              fontSize: 14,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({required this.title, required this.value, required this.accent});
  final String title;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 210,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: kMuted, fontSize: 12)),
          const SizedBox(height: 8),
          Text(value, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: accent)),
        ],
      ),
    );
  }
}

class _CardBox extends StatelessWidget {
  const _CardBox({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kBorder),
      ),
      child: child,
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'approved' => kGreen,
      'pending_approval' => kAmber,
      'paused' => kRed,
      'rolled_back' => kRed,
      _ => kMuted,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Text(status, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
    );
  }
}
