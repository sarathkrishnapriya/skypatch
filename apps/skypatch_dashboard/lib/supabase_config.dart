/// Compile-time configuration for connecting SkyPatch Dashboard to live Supabase.
///
/// Pass values via:
/// ```powershell
/// flutter run -d chrome `
///   --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co `
///   --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY
/// ```
///
/// When omitted, the dashboard runs seamlessly in **Demo Mode** with local data.
class SkyPatchSupabaseConfig {
  const SkyPatchSupabaseConfig({
    required this.url,
    required this.anonKey,
  });

  final String url;
  final String anonKey;

  static const String envUrl = String.fromEnvironment('SUPABASE_URL');
  static const String envAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  factory SkyPatchSupabaseConfig.fromEnv() => const SkyPatchSupabaseConfig(
        url: envUrl,
        anonKey: envAnonKey,
      );

  bool get isConfigured => url.trim().isNotEmpty && anonKey.trim().isNotEmpty;

  String get normalizedUrl => url.trim().replaceAll(RegExp(r'/+$'), '');
}

