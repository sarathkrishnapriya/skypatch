import 'dart:convert';

/// Deterministic canonical JSON serializer matching Supabase Edge Functions
/// (`supabase/functions/_shared/canonical.ts`) for Ed25519 manifest signing.
String canonicalizeJson(Object? value) {
  if (value == null || value is num || value is bool || value is String) {
    return jsonEncode(value);
  }
  if (value is List) {
    return '[${value.map(canonicalizeJson).join(',')}]';
  }
  if (value is Map) {
    final keys = value.keys.map((k) => k.toString()).toList()..sort();
    final parts = <String>[];
    for (final k in keys) {
      final v = value[k];
      parts.add('${jsonEncode(k)}:${canonicalizeJson(v)}');
    }
    return '{${parts.join(',')}}';
  }
  return jsonEncode(value);
}

/// Returns a shallow copy of [manifest] with `signature` removed.
Map<String, Object?> stripSignatureField(Map<String, Object?> manifest) {
  final copy = Map<String, Object?>.from(manifest);
  copy.remove('signature');
  return copy;
}

