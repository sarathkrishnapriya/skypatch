import 'dart:convert';
import 'dart:io';

import '../../skypatch_core/lib/skypatch_core.dart';

void _printUsage() {
  stdout.writeln('''
SkyPatch CLI v0.1.0 — Low-Budget Unified OTA Platform

Usage:
  dart run bin/skypatch.dart <command> [args]

Commands:
  init <app_id> <platform>                   Create a skypatch.json project config (run once)
  patch <version> [file]                     Build a ready-to-push OTA patch in 1 command
  hash <file>                                Compute SHA-256 hex digest and byte size
  verify <manifest.json>                     Validate manifest against SkyPatch v1.0 contract
  canonical <manifest.json>                  Output canonical unsigned JSON payload for Ed25519 signing
  bucket <device_hash> <release_id>          Compute deterministic rollout bucket (0..99)
  preview-link <release_id>                  Generate QR-ready skypatch://preview URL
  create-manifest <app_id> <platform> <ver>  Emit a draft manifest.json scaffold
''');
}

void main(List<String> args) {
  if (args.isEmpty || args.first == '--help' || args.first == '-h') {
    _printUsage();
    return;
  }

  final cmd = args.first;
  switch (cmd) {
    case 'init':
      if (args.length < 3) {
        stderr.writeln('Usage: skypatch init <app_id> <flutter|react_native|ios|android>');
        exit(2);
      }
      final cfg = {
        'app_id': args[1],
        'platform': args[2],
        'channel': 'production',
        'min_app_version': '1.0.0',
        'endpoint': 'https://degpgymvcitxtuvmzysu.supabase.co/functions/v1/',
      };
      File('skypatch.json').writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(cfg)}\n',
      );
      stdout.writeln('Created skypatch.json for ${args[2]} (${args[1]}).');
      stdout.writeln('Next: run `dart run bin/skypatch.dart patch 1.0.1`');
      break;

    case 'patch':
      if (args.length < 2) {
        stderr.writeln('Usage: skypatch patch <version> [asset_or_sdui_file]');
        exit(2);
      }
      final cfgFile = File('skypatch.json');
      if (!cfgFile.existsSync()) {
        stderr.writeln('Missing skypatch.json. Run `skypatch init <app_id> <platform>` first.');
        exit(1);
      }
      final cfg = (jsonDecode(cfgFile.readAsStringSync()) as Map).cast<String, Object?>();
      final version = args[1];
      final assets = <Map<String, Object?>>[];
      if (args.length >= 3) {
        final f = File(args[2]);
        if (!f.existsSync()) {
          stderr.writeln('File not found: ${args[2]}');
          exit(1);
        }
        final bytes = f.readAsBytesSync();
        assets.add({
          'logical_key': f.uri.pathSegments.isNotEmpty ? f.uri.pathSegments.last : 'patch_file',
          'asset_type': args[2].endsWith('.json') ? 'json' : 'image',
          'url': 'https://PENDING_UPLOAD/${args[2]}',
          'sha256': SkyPatchSha256.hex(bytes),
          'size_bytes': bytes.length,
          'version': 1,
        });
      }
      final releaseId = 'patch-${DateTime.now().millisecondsSinceEpoch}';
      final manifest = {
        'manifest_version': '1.0',
        'app_id': cfg['app_id'],
        'platform': cfg['platform'],
        'channel': cfg['channel'] ?? 'production',
        'release_id': releaseId,
        'version_label': version.contains('+') ? version : '$version+1',
        'release_type': assets.isNotEmpty ? 'asset_pack' : 'config',
        'update_mode': 'silent',
        'min_app_version': cfg['min_app_version'] ?? '1.0.0',
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'assets': assets,
        'config': {},
        'feature_flags': {},
        'sdui_screens': {},
        'public_key_id': 'skypatch-ed25519-2026-12-22',
        'signature': 'PENDING_EDGE_FUNCTION_SIGN',
      };
      final outPath = 'skypatch_patch_$version.json';
      File(outPath).writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(manifest)}\n',
      );
      stdout.writeln('Patch ready: $outPath');
      stdout.writeln('QA preview:  skypatch://preview?release_id=$releaseId');
      break;

    case 'hash':
      if (args.length < 2) {
        stderr.writeln('Error: file path required.');
        exit(2);
      }
      final file = File(args[1]);
      if (!file.existsSync()) {
        stderr.writeln('Error: file not found: ${args[1]}');
        exit(1);
      }
      final bytes = file.readAsBytesSync();
      stdout.writeln(jsonEncode({
        'file': args[1],
        'size_bytes': bytes.length,
        'sha256': SkyPatchSha256.hex(bytes),
      }));
      break;

    case 'verify':
      if (args.length < 2) {
        stderr.writeln('Error: manifest path required.');
        exit(2);
      }
      final file = File(args[1]);
      if (!file.existsSync()) {
        stderr.writeln('Error: manifest not found: ${args[1]}');
        exit(1);
      }
      final raw = (jsonDecode(file.readAsStringSync()) as Map).cast<String, Object?>();
      final errors = SkyPatchManifest.validateManifestJson(raw);
      if (errors.isNotEmpty) {
        stderr.writeln('INVALID MANIFEST:');
        for (final err in errors) {
          stderr.writeln('  - $err');
        }
        exit(1);
      }
      final manifest = SkyPatchManifest.fromJson(raw);
      final canonical = canonicalizeJson(stripSignatureField(raw));
      stdout.writeln(jsonEncode({
        'valid': true,
        'platform': manifest.platform,
        'version_label': manifest.versionLabel,
        'release_type': manifest.releaseType,
        'update_mode': manifest.updateMode,
        'assets_count': manifest.assets.length,
        'sdui_screens': manifest.sduiScreens.keys.toList(),
        'canonical_payload_sha256': SkyPatchSha256.hexString(canonical),
      }));
      break;

    case 'canonical':
      if (args.length < 2) {
        stderr.writeln('Error: manifest path required.');
        exit(2);
      }
      final file = File(args[1]);
      final raw = (jsonDecode(file.readAsStringSync()) as Map).cast<String, Object?>();
      stdout.writeln(canonicalizeJson(stripSignatureField(raw)));
      break;

    case 'bucket':
      if (args.length < 3) {
        stderr.writeln('Error: device_hash and release_id required.');
        exit(2);
      }
      final bucket = computeRolloutBucket(args[1], args[2]);
      stdout.writeln(jsonEncode({
        'device_hash': args[1],
        'release_id': args[2],
        'bucket': bucket,
      }));
      break;

    case 'preview-link':
      if (args.length < 2) {
        stderr.writeln('Error: release_id required.');
        exit(2);
      }
      stdout.writeln('skypatch://preview?release_id=${Uri.encodeQueryComponent(args[1])}');
      break;

    case 'create-manifest':
      if (args.length < 4) {
        stderr.writeln('Error: app_id, platform, and version_label required.');
        exit(2);
      }
      final appId = args[1];
      final platform = args[2];
      final version = args[3];
      final manifest = {
        'manifest_version': '1.0',
        'app_id': appId,
        'platform': platform,
        'channel': 'staging',
        'release_id': '00000000-0000-4000-8000-000000000000',
        'version_label': version,
        'release_type': 'asset_pack',
        'update_mode': 'silent',
        'min_app_version': '1.0.0',
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'assets': [],
        'config': {},
        'feature_flags': {},
        'sdui_screens': {},
        'public_key_id': 'skypatch-ed25519-2026-01',
        'signature': 'PENDING_EDGE_FUNCTION_SIGN',
      };
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(manifest));
      break;

    default:
      stderr.writeln('Unknown command: $cmd');
      _printUsage();
      exit(2);
  }
}
