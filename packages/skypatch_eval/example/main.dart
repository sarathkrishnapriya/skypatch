import 'dart:typed_data';

import 'package:skypatch_eval/skypatch_eval.dart';

/// Live demo: Hot-swap REAL Dart business logic with zero app restart,
/// zero C++ engine fork, gzip compression, and SHA-256 integrity checks.
void main() {
  final runner = SkyPatchEval();

  // --- Patch v1: Regular price (no discount) ---
  const patchV1Source = '''
    double finalPrice(double amount) {
      return amount;
    }
  ''';
  final patchV1 = SkyPatchEval.compileDartSource(patchV1Source);
  runner.loadCompressedEvc(
    patchV1.gzippedBytes,
    expectedGzipSha256: patchV1.gzipSha256Hex,
  );
  print('Patch v1 loaded | raw: ${patchV1.rawSizeBytes}B | gzip: ${patchV1.compressedSizeBytes}B');
  print('Patch v1 finalPrice(100.0) => ${runner.execute('package:patch/main.dart', 'finalPrice', [100.0])}');

  // --- Patch v2: Instant Diwali 20% discount (NO APK, NO restart!) ---
  const patchV2Source = '''
    double finalPrice(double amount) {
      return amount * 0.80;
    }
  ''';
  final patchV2 = SkyPatchEval.compileDartSource(patchV2Source);
  runner.loadCompressedEvc(
    patchV2.gzippedBytes,
    expectedGzipSha256: patchV2.gzipSha256Hex,
  );
  print('\nPatch v2 hot-swapped | raw: ${patchV2.rawSizeBytes}B | gzip: ${patchV2.compressedSizeBytes}B');
  print('Patch v2 finalPrice(100.0) => ${runner.execute('package:patch/main.dart', 'finalPrice', [100.0])}');

  // --- Tamper protection test ---
  final tampered = Uint8List.fromList(patchV2.gzippedBytes);
  tampered[tampered.length - 1] ^= 0xFF;
  try {
    runner.loadCompressedEvc(tampered, expectedGzipSha256: patchV2.gzipSha256Hex);
    throw Exception('ERROR: Tampered patch should have been rejected!');
  } on StateError catch (e) {
    print('\nTamper test PASSED: ${e.message}');
  }

  runner.dispose();
}

