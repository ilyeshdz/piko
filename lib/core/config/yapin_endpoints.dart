/// Verified endpoints and public client configuration for Yapin'
/// (formerly Yapper).
abstract final class YapinEndpoints {
  static const String supabaseUrl = 'https://dnfkuqzddwvtdojzgmdm.supabase.co';
  static const String hetznerApiUrl = 'https://api.yapper.website';
  static const String webBaseUrl = 'https://www.yapin.gg';
  static const String realtimeUrl = 'wss://rt.yapper.website/ws';
  static const String filesCdnUrl = 'https://files.yapper.website';

  /// Public Supabase anon key shipped in every Yapin' web bundle.
  /// Access is enforced server-side by Postgres Row-Level Security (RLS).
  static const String supabaseAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.'
      'eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImRuZmt1cXpkZHd2dGRvanpnbWRtIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTE2Mzk0ODgsImV4cCI6MjEwNzIxNTQ4OH0.'
      'kMZcUf8DgMrYFNGtMPW9SGja2m1cRdMq5WJv5XBNgCU';

  static const String storageKeyObfuscated = 'yp:1n00fw';
  static const String storageKeyLegacy = 'sb-dnfkuqzddwvtdojzgmdm-auth-token';
  static const String xorKey = 'yapper·v1';

  static const String supabaseApiVersion = '2024-01-01';
  static const String clientInfoHeader = 'piko-flutter/0.1.0; runtime=desktop';

  static const List<String> r2Buckets = <String>[
    'attachments',
    'avatars',
    'banners',
    'icons',
    'emojis',
    'stickers',
    'role_icons',
  ];
}
