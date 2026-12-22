import 'dart:convert';
import 'dart:io';

import '../lib/skypatch_core.dart';

int _passed = 0;

void _expect(bool condition, String label) {
  if (!condition) {
    stderr.writeln('FAIL: $label');
    exit(1);
  }
  _passed++;
  stdout.writeln('PASS: $label');
}

void main() {
  // 1. SHA-256 standard NIST test vectors
  _expect(
    SkyPatchSha256.hexString('') ==
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
    'SHA-256 empty string vector',
  );
  _expect(
    SkyPatchSha256.hexString('hello') ==
        '2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824',
    'SHA-256 "hello" vector',
  );
  _expect(
    SkyPatchSha256.hexString('abc') ==
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    'SHA-256 "abc" vector',
  );

  // 2. Canonical JSON deterministic key ordering & signature stripping
  final mapA = <String, Object?>{'z': 1, 'a': 2, 'signature': 'sig1', 'nested': {'b': true, 'a': false}};
  final mapB = <String, Object?>{'nested': {'a': false, 'b': true}, 'a': 2, 'z': 1};
  _expect(
    canonicalizeJson(stripSignatureField(mapA)) == canonicalizeJson(mapB),
    'Canonical JSON sorts keys and strips signature',
  );

  // 3. Semver comparison & rollout bucketing
  _expect(compareSemver('1.9.0', '2.0.0') < 0, 'Semver 1.9.0 < 2.0.0');
  _expect(compareSemver('2.4.0+12', '2.4.0') == 0, 'Semver ignores build metadata');
  _expect(compareSemver('2.4.1', '2.4.0') > 0, 'Semver 2.4.1 > 2.4.0');

  final bucket1 = computeRolloutBucket('device-abc', 'rel-123');
  final bucket2 = computeRolloutBucket('device-abc', 'rel-123');
  _expect(bucket1 == bucket2 && bucket1 >= 0 && bucket1 < 100, 'Deterministic rollout bucket 0..99');

  // 4. QR preview deep link parser
  final previewId = parsePreviewReleaseId(Uri.parse('skypatch://preview?release_id=rel-qa-99'));
  _expect(previewId == 'rel-qa-99', 'QR preview deep link parsing');
  _expect(parsePreviewReleaseId(Uri.parse('https://example.com')) == null, 'Non-preview link rejected');

  // 5. Crash-Guard decision logic
  final healthyDecision = evaluateCrashGuard(totalBoots: 100, crashes: 1, thresholdPercent: 1.5);
  _expect(!healthyDecision.shouldAutoPause, 'Crash-Guard ignores 1% below 1.5% threshold');

  final breachDecision = evaluateCrashGuard(totalBoots: 100, crashes: 3, thresholdPercent: 1.5);
  _expect(breachDecision.shouldAutoPause && breachDecision.crashPercent == 3.0, 'Crash-Guard triggers at 3%');

  final smallSampleDecision = evaluateCrashGuard(totalBoots: 5, crashes: 2, thresholdPercent: 1.5, minSampleSize: 20);
  _expect(!smallSampleDecision.shouldAutoPause, 'Crash-Guard waits for minSampleSize');

  // 6. Boot safety state machine & auto-rollback
  final sm = SkyPatchBootStateMachine(
    initial: const BootStateSnapshot(
      state: SkyPatchBootState.verifiedStable,
      activeReleaseId: 'rel-1',
    ),
  );
  sm.onStartDownload('rel-2');
  sm.onDownloadComplete();
  sm.onVerificationSucceeded();
  _expect(sm.snapshot.state == SkyPatchBootState.staged, 'Boot SM stages rel-2');
  _expect(sm.snapshot.trialPending, 'Boot SM sets trialPending = true');

  // Simulate crash before markHealthy() -> next app launch rolls back to rel-1
  final rollbackSnap = sm.onAppLaunch();
  _expect(rollbackSnap.state == SkyPatchBootState.autoRollback, 'Boot SM auto-rolls back on crashed trial boot');
  _expect(rollbackSnap.activeReleaseId == 'rel-1', 'Boot SM restores previous good release rel-1');
  _expect(!rollbackSnap.trialPending, 'Boot SM clears trialPending after rollback');

  // 7. Sample manifest & SDUI JSON contract validation
  final manifestFile = File('../../spec/examples/sample_manifest.json');
  final manifestJson = (jsonDecode(manifestFile.readAsStringSync()) as Map).cast<String, Object?>();
  final manifest = SkyPatchManifest.fromJson(manifestJson);
  _expect(manifest.platform == 'flutter', 'Sample manifest parses cleanly');
  _expect(manifest.sduiScreens.containsKey('home_promo'), 'Sample manifest contains SDUI screen');

  final sduiFile = File('../../spec/examples/sample_sdui_home.json');
  final sduiJson = (jsonDecode(sduiFile.readAsStringSync()) as Map).cast<String, Object?>();
  final sduiScreen = SduiScreen.fromJson(sduiJson);
  _expect(sduiScreen.root.type == SduiWidgetType.column, 'Sample SDUI root is column');
  _expect(sduiScreen.root.children.length == 2, 'Sample SDUI has banner + hero card');

  stdout.writeln('\nAll $_passed SkyPatch core tests passed!');
}

