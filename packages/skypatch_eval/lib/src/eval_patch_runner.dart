import 'dart:io';
import 'dart:typed_data';

import 'package:dart_eval/dart_eval.dart';
import 'package:http/http.dart' as http;
import 'package:skypatch_core/skypatch_core.dart';

/// Compiled SkyPatch Dart bytecode patch artifact (`.evc` + optional gzip).
class CompiledEvcPatch {
  const CompiledEvcPatch({
    required this.evcBytes,
    required this.gzippedBytes,
    required this.sha256Hex,
    required this.gzipSha256Hex,
  });

  final Uint8List evcBytes;
  final Uint8List gzippedBytes;
  final String sha256Hex;
  final String gzipSha256Hex;

  int get rawSizeBytes => evcBytes.length;
  int get compressedSizeBytes => gzippedBytes.length;
}

/// Real, store-safe Dart code-push engine for SkyPatch powered by `dart_eval`.
///
/// Compiles Dart patches into tiny `.evc.gz` bytecode, verifies SHA-256
/// integrity, and executes updated Dart functions **live with zero app restart**
/// and **no C++ Flutter engine fork**.
class SkyPatchEval {
  SkyPatchEval({http.Client? httpClient}) : _http = httpClient ?? http.Client();

  final http.Client _http;
  Runtime? _activeRuntime;
  String? _activeSha256;

  bool get hasActivePatch => _activeRuntime != null;
  String? get activeSha256 => _activeSha256;

  /// Compiles Dart source code into `.evc` bytecode + gzip-compressed patch bytes.
  static CompiledEvcPatch compileDartSource(
    String dartSource, {
    String packageName = 'patch',
    String libraryPath = 'main.dart',
  }) {
    final compiler = Compiler();
    final program = compiler.compile({
      packageName: {libraryPath: dartSource},
    });
    final evcBytes = program.write();
    final gzipped = Uint8List.fromList(gzip.encode(evcBytes));
    return CompiledEvcPatch(
      evcBytes: evcBytes,
      gzippedBytes: gzipped,
      sha256Hex: SkyPatchSha256.hex(evcBytes),
      gzipSha256Hex: SkyPatchSha256.hex(gzipped),
    );
  }

  /// Loads raw `.evc` bytecode into the runtime after verifying optional SHA-256.
  void loadEvcBytes(Uint8List evcBytes, {String? expectedSha256}) {
    final actualHash = SkyPatchSha256.hex(evcBytes);
    if (expectedSha256 != null &&
        actualHash.toLowerCase() != expectedSha256.toLowerCase()) {
      throw StateError(
        'SkyPatchEval integrity check failed: expected $expectedSha256, got $actualHash',
      );
    }
    final runtime = Runtime(evcBytes.buffer.asByteData());
    runtime.setup();
    _activeRuntime = runtime;
    _activeSha256 = actualHash;
  }

  /// Verifies (optional) SHA-256, decompresses a `.evc.gz` patch, and activates it.
  void loadCompressedEvc(Uint8List gzippedBytes, {String? expectedGzipSha256}) {
    final actualGzHash = SkyPatchSha256.hex(gzippedBytes);
    if (expectedGzipSha256 != null &&
        actualGzHash.toLowerCase() != expectedGzipSha256.toLowerCase()) {
      throw StateError(
        'SkyPatchEval compressed integrity check failed: expected $expectedGzipSha256, got $actualGzHash',
      );
    }
    final evcBytes = Uint8List.fromList(gzip.decode(gzippedBytes));
    loadEvcBytes(evcBytes);
  }

  /// Downloads a remote `.evc` or `.evc.gz` patch, verifies SHA-256, and swaps it live.
  Future<void> downloadAndLoad(
    Uri url, {
    String? expectedSha256,
    bool gzipped = true,
  }) async {
    final res = await _http.get(url);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('Failed to download patch (${res.statusCode}): $url');
    }
    final bytes = res.bodyBytes;
    if (gzipped) {
      loadCompressedEvc(bytes, expectedGzipSha256: expectedSha256);
    } else {
      loadEvcBytes(bytes, expectedSha256: expectedSha256);
    }
  }

  /// Executes a function inside the active Dart bytecode patch with zero restart.
  dynamic execute(
    String libraryUri,
    String functionName, [
    List<dynamic> args = const [],
  ]) {
    final rt = _activeRuntime;
    if (rt == null) {
      throw StateError('No active SkyPatchEval patch loaded.');
    }
    return rt.executeLib(libraryUri, functionName, args);
  }

  void dispose() {
    _http.close();
  }
}

