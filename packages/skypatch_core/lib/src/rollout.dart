import 'sha256.dart';

/// Deterministic rollout bucketing (`0..99`) identical to Edge Function `/sync`.
int computeRolloutBucket(String deviceHash, String releaseId) {
  final hex = SkyPatchSha256.hexString('$deviceHash:$releaseId');
  final first32 = int.parse(hex.substring(0, 8), radix: 16);
  return first32 % 100;
}

/// Semantic version comparison (`a.b.c`), ignoring build/prerelease suffixes.
/// Returns `-1` if `a < b`, `0` if equal, `1` if `a > b`.
int compareSemver(String a, String b) {
  List<int> parse(String v) {
    final core = v.split(RegExp(r'[+-]')).first;
    final parts = core.split('.');
    return List<int>.generate(
      3,
      (i) => i < parts.length ? (int.tryParse(parts[i]) ?? 0) : 0,
    );
  }

  final pa = parse(a);
  final pb = parse(b);
  for (var i = 0; i < 3; i++) {
    if (pa[i] < pb[i]) return -1;
    if (pa[i] > pb[i]) return 1;
  }
  return 0;
}

/// Parses `skypatch://preview?release_id=...` QR QA preview links.
String? parsePreviewReleaseId(Uri uri) {
  if (uri.scheme == 'skypatch' && uri.host == 'preview') {
    final id = uri.queryParameters['release_id'];
    if (id != null && id.isNotEmpty) return id;
  }
  return null;
}

/// Evaluates whether a Fleet Crash-Guard threshold has been breached.
class CrashGuardDecision {
  const CrashGuardDecision({
    required this.totalBoots,
    required this.crashes,
    required this.crashPercent,
    required this.thresholdPercent,
    required this.shouldAutoPause,
  });

  final int totalBoots;
  final int crashes;
  final double crashPercent;
  final double thresholdPercent;
  final bool shouldAutoPause;
}

CrashGuardDecision evaluateCrashGuard({
  required int totalBoots,
  required int crashes,
  required double thresholdPercent,
  int minSampleSize = 20,
}) {
  final pct = totalBoots > 0 ? (crashes / totalBoots) * 100.0 : 0.0;
  return CrashGuardDecision(
    totalBoots: totalBoots,
    crashes: crashes,
    crashPercent: double.parse(pct.toStringAsFixed(2)),
    thresholdPercent: thresholdPercent,
    shouldAutoPause: totalBoots >= minSampleSize && pct >= thresholdPercent,
  );
}

