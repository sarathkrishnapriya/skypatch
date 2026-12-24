import 'dart:convert';
import 'dart:io';

import 'package:skypatch_core/skypatch_core.dart';
import 'package:skypatch_eval/skypatch_eval.dart';

void _printUsage() {
  stdout.writeln('''
SkyPatch CLI v0.1.0 — Low-Budget Unified OTA Platform

Usage:
  dart run bin/skypatch.dart <command> [args]

Commands:
  init <app_id> <platform>                   Create a skypatch.json project config (run once)
  patch <version> [file] [--upload]          Build (and optionally upload) an OTA patch in 1 command
  hash <file>                                Compute SHA-256 hex digest and byte size
  verify <manifest.json>                     Validate manifest against SkyPatch v1.0 contract
  canonical <manifest.json>                  Output canonical unsigned JSON payload for Ed25519 signing
  bucket <device_hash> <release_id>          Compute deterministic rollout bucket (0..99)
  preview-link <release_id>                  Generate QR-ready skypatch://preview URL
  create-manifest <app_id> <platform> <ver>  Emit a draft manifest.json scaffold
''');
}

Future<void> main(List<String> args) async {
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
        stderr.writeln('Usage: skypatch patch <version> [asset_or_sdui_file] [--upload]');
        exit(2);
      }
      final cfgFile = File('skypatch.json');
      if (!cfgFile.existsSync()) {
        stderr.writeln('Missing skypatch.json. Run `skypatch init <app_id> <platform>` first.');
        exit(1);
      }
      final doUpload = args.contains('--upload');
      final positional = args.skip(1).where((a) => !a.startsWith('--')).toList();
      final version = positional.first;
      final fileArg = positional.length >= 2 ? positional[1] : null;
      final versionLabel = version.contains('+') ? version : '$version+1';
      final cfg = (jsonDecode(cfgFile.readAsStringSync()) as Map).cast<String, Object?>();
      final appId = cfg['app_id'] as String;
      final assets = <Map<String, Object?>>[];
      Map<String, Object?>? bundle;
      String releaseType = 'config';
      File? uploadFile;
      List<int>? uploadBytes;
      String? storageObjectKey;
      String contentType = 'application/octet-stream';

      if (fileArg != null) {
        final f = File(fileArg);
        if (!f.existsSync()) {
          stderr.writeln('File not found: $fileArg');
          exit(1);
        }
        final fileName = f.uri.pathSegments.isNotEmpty ? f.uri.pathSegments.last : 'patch_file';

        if (fileName.endsWith('.dart')) {
          // Real store-safe Dart code push: compile .dart -> .evc.gz automatically!
          final compiled = SkyPatchEval.compileDartSource(f.readAsStringSync());
          final evcFileName = 'bundle_$version.evc.gz';
          final evcOut = File(evcFileName);
          evcOut.writeAsBytesSync(compiled.gzippedBytes);
          uploadFile = evcOut;
          uploadBytes = compiled.gzippedBytes;
          storageObjectKey = 'apps/$appId/releases/$versionLabel/$evcFileName';
          contentType = 'application/gzip';
          releaseType = 'bundle';
          bundle = {
            'runtime': 'dart_eval',
            'url': 'https://PENDING_UPLOAD/$evcFileName',
            'sha256': compiled.gzipSha256Hex,
            'size_bytes': compiled.compressedSizeBytes,
            'compression': 'gzip',
            'entry_point': 'package:patch/main.dart',
            'is_delta': false,
            'base_sha256': null,
          };
          stdout.writeln(
            'Compiled $fileName -> $evcFileName (raw: ${compiled.rawSizeBytes}B, gzip: ${compiled.compressedSizeBytes}B)',
          );
        } else {
          uploadFile = f;
          uploadBytes = f.readAsBytesSync();
          storageObjectKey = 'apps/$appId/releases/$versionLabel/$fileName';
          contentType = fileName.endsWith('.json')
              ? 'application/json; charset=utf-8'
              : 'application/octet-stream';
          releaseType = 'asset_pack';
          assets.add({
            'logical_key': fileName,
            'asset_type': fileName.endsWith('.json') ? 'json' : 'image',
            'url': 'https://PENDING_UPLOAD/$fileName',
            'sha256': SkyPatchSha256.hex(uploadBytes),
            'size_bytes': uploadBytes.length,
            'version': 1,
          });
        }
      }

      var releaseId = 'patch-${DateTime.now().millisecondsSinceEpoch}';
      final manifest = <String, Object?>{
        'manifest_version': '1.0',
        'app_id': appId,
        'platform': cfg['platform'],
        'channel': cfg['channel'] ?? 'production',
        'release_id': releaseId,
        'version_label': versionLabel,
        'release_type': releaseType,
        'update_mode': 'silent',
        'min_app_version': cfg['min_app_version'] ?? '1.0.0',
        'created_at': DateTime.now().toUtc().toIso8601String(),
        if (bundle != null) 'bundle': bundle,
        'assets': assets,
        'config': {},
        'feature_flags': {},
        'sdui_screens': {},
        'public_key_id': 'skypatch-ed25519-2026-12-22',
        'signature': 'PENDING_EDGE_FUNCTION_SIGN',
      };

      if (doUpload) {
        final env = _loadDotEnv();
        final supabaseUrl = (Platform.environment['SUPABASE_URL'] ?? env['SUPABASE_URL'] ?? '')
            .replaceAll(RegExp(r'/+$'), '');
        final apiKey = Platform.environment['SUPABASE_SERVICE_ROLE_KEY'] ??
            env['SUPABASE_SERVICE_ROLE_KEY'] ??
            Platform.environment['SUPABASE_ANON_KEY'] ??
            env['SUPABASE_ANON_KEY'] ??
            '';
        final bucket = Platform.environment['SUPABASE_STORAGE_BUCKET'] ??
            env['SUPABASE_STORAGE_BUCKET'] ??
            'skypatch-releases';

        if (supabaseUrl.isEmpty || apiKey.isEmpty) {
          stderr.writeln('Missing SUPABASE_URL or API key (set env vars or infra/.env).');
          exit(1);
        }

        final client = HttpClient();
        try {
          if (uploadFile != null && uploadBytes != null && storageObjectKey != null) {
            final uploadUri = Uri.parse('$supabaseUrl/storage/v1/object/$bucket/$storageObjectKey');
            final req = await client.postUrl(uploadUri);
            req.headers.set('apikey', apiKey);
            req.headers.set('Authorization', 'Bearer $apiKey');
            req.headers.set('x-upsert', 'true');
            req.headers.set('Content-Type', contentType);
            req.add(uploadBytes);
            final res = await req.close();
            final body = await res.transform(utf8.decoder).join();
            if (res.statusCode < 200 || res.statusCode >= 300) {
              stderr.writeln('Storage upload failed (${res.statusCode}): $body');
              exit(1);
            }
            final publicUrl = '$supabaseUrl/storage/v1/object/public/$bucket/$storageObjectKey';
            if (bundle != null) {
              bundle['url'] = publicUrl;
              stdout.writeln('Uploaded bytecode bundle: $publicUrl');
            } else {
              assets.first['url'] = publicUrl;
              stdout.writeln('Uploaded asset: $publicUrl');
            }
          }

          final relUri = Uri.parse('$supabaseUrl/rest/v1/releases');
          final req = await client.postUrl(relUri);
          req.headers.set('apikey', apiKey);
          req.headers.set('Authorization', 'Bearer $apiKey');
          req.headers.set('Content-Type', 'application/json');
          req.headers.set('Prefer', 'return=representation');
          req.write(jsonEncode({
            'app_id': appId,
            'version_label': versionLabel,
            'release_type': manifest['release_type'],
            'update_mode': manifest['update_mode'],
            'min_app_version': manifest['min_app_version'],
            'status': 'pending_approval',
            'manifest_json': manifest,
          }));
          final res = await req.close();
          final body = await res.transform(utf8.decoder).join();
          if (res.statusCode < 200 || res.statusCode >= 300) {
            stderr.writeln('Create release failed (${res.statusCode}): $body');
            exit(1);
          }
          final created = (jsonDecode(body) as List).first as Map;
          releaseId = created['id'] as String;
          manifest['release_id'] = releaseId;
          stdout.writeln('Created release in Supabase (pending_approval): $releaseId');
        } finally {
          client.close(force: false);
        }
      }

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

Map<String, String> _loadDotEnv() {
  final out = <String, String>{};
  for (final candidate in ['infra/.env', '../../infra/.env', '.env']) {
    final file = File(candidate);
    if (!file.existsSync()) continue;
    for (final rawLine in file.readAsLinesSync()) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#') || !line.contains('=')) continue;
      final idx = line.indexOf('=');
      out[line.substring(0, idx).trim()] = line.substring(idx + 1).trim();
    }
    break;
  }
  return out;
}
