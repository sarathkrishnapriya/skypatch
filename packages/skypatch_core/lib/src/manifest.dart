import 'sdui.dart';

const Set<String> kValidPlatforms = {'flutter', 'react_native', 'ios', 'android'};
const Set<String> kValidReleaseTypes = {'bundle', 'asset_pack', 'sdui', 'config'};
const Set<String> kValidUpdateModes = {'silent', 'prompt', 'force'};
const Set<String> kValidRuntimes = {
  'dart_eval',
  'rfw',
  'hermes_js',
  'javascript_core',
  'quickjs',
};
const Set<String> kValidAssetTypes = {'image', 'font', 'json', 'lottie', 'audio', 'video'};
const Set<String> kValidCompressions = {'none', 'gzip', 'zstd'};

class SkyPatchAsset {
  const SkyPatchAsset({
    required this.logicalKey,
    required this.assetType,
    required this.url,
    required this.sha256,
    required this.sizeBytes,
    required this.version,
    this.contentType,
  });

  final String logicalKey;
  final String assetType;
  final String url;
  final String sha256;
  final int sizeBytes;
  final int version;
  final String? contentType;

  factory SkyPatchAsset.fromJson(Map<String, Object?> json) => SkyPatchAsset(
        logicalKey: json['logical_key'] as String,
        assetType: json['asset_type'] as String,
        url: json['url'] as String,
        sha256: json['sha256'] as String,
        sizeBytes: (json['size_bytes'] as num).toInt(),
        version: (json['version'] as num).toInt(),
        contentType: json['content_type'] as String?,
      );

  Map<String, Object?> toJson() => {
        'logical_key': logicalKey,
        'asset_type': assetType,
        'url': url,
        'sha256': sha256,
        'size_bytes': sizeBytes,
        'version': version,
        if (contentType != null) 'content_type': contentType,
      };
}

class SkyPatchBundle {
  const SkyPatchBundle({
    required this.runtime,
    required this.url,
    required this.sha256,
    required this.sizeBytes,
    required this.compression,
    this.entryPoint,
    this.isDelta = false,
    this.baseSha256,
  });

  final String runtime;
  final String url;
  final String sha256;
  final int sizeBytes;
  final String compression;
  final String? entryPoint;
  final bool isDelta;
  final String? baseSha256;

  factory SkyPatchBundle.fromJson(Map<String, Object?> json) => SkyPatchBundle(
        runtime: json['runtime'] as String,
        url: json['url'] as String,
        sha256: json['sha256'] as String,
        sizeBytes: (json['size_bytes'] as num).toInt(),
        compression: json['compression'] as String,
        entryPoint: json['entry_point'] as String?,
        isDelta: json['is_delta'] as bool? ?? false,
        baseSha256: json['base_sha256'] as String?,
      );

  Map<String, Object?> toJson() => {
        'runtime': runtime,
        'url': url,
        'sha256': sha256,
        'size_bytes': sizeBytes,
        'compression': compression,
        if (entryPoint != null) 'entry_point': entryPoint,
        'is_delta': isDelta,
        if (baseSha256 != null) 'base_sha256': baseSha256,
      };
}

class SkyPatchManifest {
  const SkyPatchManifest({
    required this.manifestVersion,
    required this.appId,
    required this.platform,
    required this.releaseId,
    required this.versionLabel,
    required this.releaseType,
    required this.updateMode,
    required this.minAppVersion,
    required this.createdAt,
    required this.publicKeyId,
    required this.signature,
    this.channel = 'production',
    this.expiresAt,
    this.previousReleaseId,
    this.bundle,
    this.assets = const <SkyPatchAsset>[],
    this.config = const <String, Object?>{},
    this.featureFlags = const <String, bool>{},
    this.sduiScreens = const <String, SduiScreen>{},
    this.raw = const <String, Object?>{},
  });

  final String manifestVersion;
  final String appId;
  final String platform;
  final String channel;
  final String releaseId;
  final String versionLabel;
  final String releaseType;
  final String updateMode;
  final String minAppVersion;
  final String createdAt;
  final String? expiresAt;
  final String? previousReleaseId;
  final SkyPatchBundle? bundle;
  final List<SkyPatchAsset> assets;
  final Map<String, Object?> config;
  final Map<String, bool> featureFlags;
  final Map<String, SduiScreen> sduiScreens;
  final String publicKeyId;
  final String signature;
  final Map<String, Object?> raw;

  factory SkyPatchManifest.fromJson(Map<String, Object?> json) {
    final errors = validateManifestJson(json);
    if (errors.isNotEmpty) {
      throw FormatException('Invalid SkyPatch manifest:\n- ${errors.join('\n- ')}');
    }

    final rawAssets = json['assets'] as List? ?? const [];
    final rawFlags = (json['feature_flags'] as Map?)?.cast<String, Object?>() ?? const {};
    final rawScreens = (json['sdui_screens'] as Map?)?.cast<String, Object?>() ?? const {};

    return SkyPatchManifest(
      manifestVersion: json['manifest_version'] as String,
      appId: json['app_id'] as String,
      platform: json['platform'] as String,
      channel: json['channel'] as String? ?? 'production',
      releaseId: json['release_id'] as String,
      versionLabel: json['version_label'] as String,
      releaseType: json['release_type'] as String,
      updateMode: json['update_mode'] as String,
      minAppVersion: json['min_app_version'] as String,
      createdAt: json['created_at'] as String,
      expiresAt: json['expires_at'] as String?,
      previousReleaseId: json['previous_release_id'] as String?,
      bundle: json['bundle'] is Map
          ? SkyPatchBundle.fromJson((json['bundle'] as Map).cast<String, Object?>())
          : null,
      assets: rawAssets
          .map((a) => SkyPatchAsset.fromJson((a as Map).cast<String, Object?>()))
          .toList(),
      config: (json['config'] as Map?)?.cast<String, Object?>() ?? const {},
      featureFlags: rawFlags.map((k, v) => MapEntry(k, v == true)),
      sduiScreens: rawScreens.map(
        (k, v) => MapEntry(k, SduiScreen.fromJson((v as Map).cast<String, Object?>())),
      ),
      publicKeyId: json['public_key_id'] as String,
      signature: json['signature'] as String,
      raw: json,
    );
  }

  /// Validates a manifest map against the `spec/manifest.schema.json` contract.
  static List<String> validateManifestJson(Map<String, Object?> json) {
    final errors = <String>[];
    final hex64 = RegExp(r'^[a-f0-9]{64}$');
    final semver = RegExp(r'^\d+\.\d+\.\d+$');
    final versionLabelRe = RegExp(r'^\d+\.\d+\.\d+([+-][0-9A-Za-z.-]+)?$');

    for (final key in [
      'manifest_version',
      'app_id',
      'platform',
      'release_id',
      'version_label',
      'release_type',
      'update_mode',
      'min_app_version',
      'created_at',
      'public_key_id',
      'signature',
    ]) {
      if (json[key] == null || (json[key] is String && (json[key] as String).isEmpty)) {
        errors.add('Missing required field: $key');
      }
    }

    if (json['manifest_version'] != '1.0') {
      errors.add('manifest_version must be "1.0"');
    }
    if (!kValidPlatforms.contains(json['platform'])) {
      errors.add('Invalid platform: ${json['platform']}');
    }
    if (!kValidReleaseTypes.contains(json['release_type'])) {
      errors.add('Invalid release_type: ${json['release_type']}');
    }
    if (!kValidUpdateModes.contains(json['update_mode'])) {
      errors.add('Invalid update_mode: ${json['update_mode']}');
    }
    if (json['version_label'] is String && !versionLabelRe.hasMatch(json['version_label'] as String)) {
      errors.add('Invalid version_label format: ${json['version_label']}');
    }
    if (json['min_app_version'] is String && !semver.hasMatch(json['min_app_version'] as String)) {
      errors.add('Invalid min_app_version format: ${json['min_app_version']}');
    }

    final bundle = json['bundle'];
    if (bundle is Map) {
      final b = bundle.cast<String, Object?>();
      if (!kValidRuntimes.contains(b['runtime'])) {
        errors.add('Invalid bundle.runtime: ${b['runtime']}');
      }
      if (!kValidCompressions.contains(b['compression'])) {
        errors.add('Invalid bundle.compression: ${b['compression']}');
      }
      if (b['sha256'] is! String || !hex64.hasMatch(b['sha256'] as String)) {
        errors.add('bundle.sha256 must be 64 lowercase hex characters');
      }
    }

    final assets = json['assets'];
    if (assets is List) {
      for (var i = 0; i < assets.length; i++) {
        final item = assets[i];
        if (item is! Map) {
          errors.add('assets[$i] must be an object');
          continue;
        }
        final a = item.cast<String, Object?>();
        if (!kValidAssetTypes.contains(a['asset_type'])) {
          errors.add('Invalid assets[$i].asset_type: ${a['asset_type']}');
        }
        if (a['sha256'] is! String || !hex64.hasMatch(a['sha256'] as String)) {
          errors.add('assets[$i].sha256 must be 64 lowercase hex characters');
        }
      }
    }

    return errors;
  }
}

