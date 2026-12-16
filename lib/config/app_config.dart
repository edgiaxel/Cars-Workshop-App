/// Central application configuration for PitMate.
///
/// Change [appName] or [appVersion] here to update branding across the app.
/// Supabase credentials can be overridden at build/run time using:
/// `flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`
class AppConfig {
  const AppConfig._();

  /// Display name shown in the app title and browser tab.
  static const String appName = 'PitMate';

  /// Current app version label.
  static const String appVersion = '2.0.0-dev';

  /// Supabase project URL (falls back to defaultValue if not passed via --dart-define).
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://kxvoeqwelcmcvdfwxduu.supabase.co',
  );

  /// Supabase public anonymous key (safe for client use with Row-Level Security).
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Imt4dm9lcXdlbGNtY3ZkZnd4ZHV1Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTA5MDkxMjgsImV4cCI6MjEwNjQ4NTEyOH0.GxQTubQ0r9Wh6M8RI82--xaJgLb1qY7X-eG_hztEVrI',
  );

  /// Returns true when both Supabase URL and anon key are present.
  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
