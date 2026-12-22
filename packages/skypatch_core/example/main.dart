import 'package:skypatch_core/skypatch_core.dart';

/// Minimal SkyPatch Core example — copy and run with `dart run example/main.dart`.
void main() {
  // 1. Compute SHA-256 hash (zero dependencies)
  final hash = SkyPatchSha256.hexString('hello-skypatch');
  print('SHA-256: $hash');

  // 2. Check rollout bucket (always returns 0..99 for the same device + release)
  final bucket = computeRolloutBucket('device-001', 'release-2.4.0');
  final inRollout = bucket < 25; // 25% canary rollout
  print('Bucket: $bucket -> included in 25% rollout? $inRollout');

  // 3. Evaluate Crash-Guard safety rule
  final guard = evaluateCrashGuard(
    totalBoots: 200,
    crashes: 6, // 3.0% crash rate
    thresholdPercent: 1.5,
  );
  print('Crash rate: ${guard.crashPercent}% -> auto-pause? ${guard.shouldAutoPause}');

  // 4. Parse a QR QA preview deep link
  final previewId = parsePreviewReleaseId(
    Uri.parse('skypatch://preview?release_id=rel-qa-12'),
  );
  print('Preview release ID: $previewId');

  // 5. Safe trial-boot & automatic rollback
  final sm = SkyPatchBootStateMachine(
    initial: const BootStateSnapshot(
      state: SkyPatchBootState.verifiedStable,
      activeReleaseId: 'rel-1.0.0',
    ),
  );
  sm.onStartDownload('rel-2.0.0');
  sm.onDownloadComplete();
  sm.onVerificationSucceeded();

  // Suppose the app crashes before calling markHealthy()...
  final afterCrash = sm.onAppLaunch();
  print('After crash: ${afterCrash.state.name} -> restored ${afterCrash.activeReleaseId}');
}
