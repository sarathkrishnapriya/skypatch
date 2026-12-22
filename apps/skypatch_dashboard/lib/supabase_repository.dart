import 'dart:convert';
import 'package:http/http.dart' as http;
import 'supabase_config.dart';

class SupabaseSession {
  const SupabaseSession({
    required this.accessToken,
    required this.userId,
    required this.email,
  });

  final String accessToken;
  final String userId;
  final String email;
}

class DashboardReleaseRecord {
  DashboardReleaseRecord({
    required this.id,
    required this.appId,
    required this.appName,
    required this.platform,
    required this.version,
    required this.type,
    required this.updateMode,
    required this.status,
    required this.channel,
    required this.rolloutPct,
    required this.crashThresholdPct,
    required this.createdBy,
    this.approvedBy,
    this.crashes = 0,
    this.boots = 0,
    this.notes = '',
  });

  final String id;
  final String appId;
  final String appName;
  final String platform;
  final String version;
  final String type;
  final String updateMode;
  String status;
  String channel;
  int rolloutPct;
  double crashThresholdPct;
  final String createdBy;
  String? approvedBy;
  int crashes;
  int boots;
  final String notes;
}

class DashboardAuditRecord {
  const DashboardAuditRecord({
    required this.timestamp,
    required this.actor,
    required this.action,
    required this.target,
  });

  final String timestamp;
  final String actor;
  final String action;
  final String target;
}

class DashboardSnapshot {
  const DashboardSnapshot({
    required this.releases,
    required this.flags,
    required this.auditLogs,
    required this.defaultAppId,
  });

  final List<DashboardReleaseRecord> releases;
  final Map<String, bool> flags;
  final List<DashboardAuditRecord> auditLogs;
  final String? defaultAppId;
}

/// Lightweight cross-platform (Web + Mobile + Desktop) Supabase Auth, PostgREST,
/// and Edge Function client with zero heavy native plugin dependencies.
class SkyPatchSupabaseRepository {
  SkyPatchSupabaseRepository({
    required this.config,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final SkyPatchSupabaseConfig config;
  final http.Client _client;
  SupabaseSession? session;

  bool get isConfigured => config.isConfigured;
  bool get isAuthenticated => session != null;

  Map<String, String> _headers({bool preferRepresentation = false}) => {
        'apikey': config.anonKey,
        'Authorization': 'Bearer ${session?.accessToken ?? config.anonKey}',
        'Content-Type': 'application/json',
        if (preferRepresentation) 'Prefer': 'return=representation',
      };

  Future<SupabaseSession> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final uri = Uri.parse('${config.normalizedUrl}/auth/v1/token?grant_type=password');
    final res = await _client.post(
      uri,
      headers: {
        'apikey': config.anonKey,
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'email': email.trim(), 'password': password}),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Sign-in failed (${res.statusCode}): ${res.body}');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final user = data['user'] as Map<String, dynamic>;
    final created = SupabaseSession(
      accessToken: data['access_token'] as String,
      userId: user['id'] as String,
      email: (user['email'] as String?) ?? email.trim(),
    );
    session = created;
    return created;
  }

  void signOut() {
    session = null;
  }

  Future<DashboardSnapshot> fetchDashboard() async {
    final base = config.normalizedUrl;

    final appsRes = await _client.get(
      Uri.parse('$base/rest/v1/apps?select=id,name,platform&order=created_at.asc'),
      headers: _headers(),
    );
    final relRes = await _client.get(
      Uri.parse(
        '$base/rest/v1/releases?select=*,apps(name,platform),rollouts(channel,percentage,crash_threshold_pct,is_active)&order=created_at.desc',
      ),
      headers: _headers(),
    );
    final flagsRes = await _client.get(
      Uri.parse('$base/rest/v1/feature_flags?select=key,enabled&order=key.asc'),
      headers: _headers(),
    );
    final auditRes = await _client.get(
      Uri.parse('$base/rest/v1/audit_logs?select=created_at,user_id,action,entity_table,entity_id&order=created_at.desc&limit=30'),
      headers: _headers(),
    );

    if (relRes.statusCode >= 400) {
      throw Exception('Failed to load releases (${relRes.statusCode}): ${relRes.body}');
    }

    String? defaultAppId;
    if (appsRes.statusCode == 200) {
      final apps = jsonDecode(appsRes.body) as List<dynamic>;
      if (apps.isNotEmpty) {
        defaultAppId = (apps.first as Map<String, dynamic>)['id'] as String?;
      }
    }

    final relRows = jsonDecode(relRes.body) as List<dynamic>;
    final releases = relRows.map((raw) {
      final r = raw as Map<String, dynamic>;
      final app = r['apps'] as Map<String, dynamic>?;
      final rollouts = r['rollouts'] as List<dynamic>? ?? const [];
      final firstRollout = rollouts.isNotEmpty ? rollouts.first as Map<String, dynamic> : null;
      final manifest = r['manifest_json'] as Map<String, dynamic>? ?? const {};
      return DashboardReleaseRecord(
        id: r['id'] as String,
        appId: r['app_id'] as String,
        appName: (app?['name'] as String?) ?? 'SkyPatch App',
        platform: (app?['platform'] as String?) ?? 'flutter',
        version: r['version_label'] as String,
        type: r['release_type'] as String,
        updateMode: r['update_mode'] as String,
        status: r['status'] as String,
        channel: (firstRollout?['channel'] as String?) ?? 'production',
        rolloutPct: (firstRollout?['percentage'] as num?)?.toInt() ?? 0,
        crashThresholdPct: (firstRollout?['crash_threshold_pct'] as num?)?.toDouble() ?? 1.5,
        createdBy: (r['created_by'] as String?) ?? 'system',
        approvedBy: r['approved_by'] as String?,
        notes: (manifest['notes'] as String?) ?? '',
      );
    }).toList();

    final flags = <String, bool>{};
    if (flagsRes.statusCode == 200) {
      final flagRows = jsonDecode(flagsRes.body) as List<dynamic>;
      for (final raw in flagRows) {
        final f = raw as Map<String, dynamic>;
        flags[f['key'] as String] = f['enabled'] == true;
      }
    }

    final auditLogs = <DashboardAuditRecord>[];
    if (auditRes.statusCode == 200) {
      final rows = jsonDecode(auditRes.body) as List<dynamic>;
      for (final raw in rows) {
        final a = raw as Map<String, dynamic>;
        auditLogs.add(
          DashboardAuditRecord(
            timestamp: (a['created_at'] as String? ?? '').replaceFirst('T', ' ').substring(0, 16),
            actor: (a['user_id'] as String?) ?? 'system',
            action: '${a['action']} ${a['entity_table']}',
            target: (a['entity_id'] as String?) ?? '',
          ),
        );
      }
    }

    return DashboardSnapshot(
      releases: releases,
      flags: flags,
      auditLogs: auditLogs,
      defaultAppId: defaultAppId,
    );
  }

  Future<void> createDraftRelease({
    required String appId,
    required String versionLabel,
    required String releaseType,
    required String updateMode,
    required String notes,
  }) async {
    final uri = Uri.parse('${config.normalizedUrl}/rest/v1/releases');
    final res = await _client.post(
      uri,
      headers: _headers(preferRepresentation: true),
      body: jsonEncode({
        'app_id': appId,
        'version_label': versionLabel,
        'release_type': releaseType,
        'update_mode': updateMode,
        'status': 'pending_approval',
        if (session != null) 'created_by': session!.userId,
        'manifest_json': {
          'manifest_version': '1.0',
          'notes': notes,
        },
      }),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Create draft failed (${res.statusCode}): ${res.body}');
    }
  }

  Future<void> approveAndSignRelease({
    required String releaseId,
    bool publishToR2 = false,
  }) async {
    if (session == null) {
      throw Exception('Sign in first to approve releases via Maker-Checker.');
    }
    final patchRes = await _client.patch(
      Uri.parse('${config.normalizedUrl}/rest/v1/releases?id=eq.$releaseId'),
      headers: _headers(),
      body: jsonEncode({
        'status': 'approved',
        'approved_by': session!.userId,
        'approved_at': DateTime.now().toUtc().toIso8601String(),
      }),
    );
    if (patchRes.statusCode < 200 || patchRes.statusCode >= 300) {
      throw Exception('Approval failed (${patchRes.statusCode}): ${patchRes.body}');
    }

    final signRes = await _client.post(
      Uri.parse('${config.normalizedUrl}/functions/v1/sign-release'),
      headers: _headers(),
      body: jsonEncode({
        'release_id': releaseId,
        'publish_to_r2': publishToR2,
      }),
    );
    if (signRes.statusCode < 200 || signRes.statusCode >= 300) {
      throw Exception('Ed25519 signing failed (${signRes.statusCode}): ${signRes.body}');
    }
  }

  Future<void> updateRollout({
    required String releaseId,
    required String channel,
    required int percentage,
    required double crashThresholdPct,
    bool? isActive,
  }) async {
    final res = await _client.patch(
      Uri.parse('${config.normalizedUrl}/rest/v1/rollouts?release_id=eq.$releaseId&channel=eq.$channel'),
      headers: _headers(),
      body: jsonEncode({
        'percentage': percentage,
        'crash_threshold_pct': crashThresholdPct,
        if (isActive != null) 'is_active': isActive,
      }),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Rollout update failed (${res.statusCode}): ${res.body}');
    }
  }

  Future<void> toggleFeatureFlag({
    required String key,
    required bool enabled,
  }) async {
    final res = await _client.patch(
      Uri.parse('${config.normalizedUrl}/rest/v1/feature_flags?key=eq.${Uri.encodeQueryComponent(key)}'),
      headers: _headers(),
      body: jsonEncode({'enabled': enabled, 'value': enabled}),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Flag update failed (${res.statusCode}): ${res.body}');
    }
  }
}

