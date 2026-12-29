import '../config/yapin_endpoints.dart';

/// Builds public CDN URLs matching Yapin's web bundle resolution logic.
abstract final class YapinMediaUrlBuilder {
  static final RegExp _premadeRegex = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/premade/((?:effects|banners|emojis)/[a-z0-9-]+\.svg)$',
  );

  static String? resolve(
    String bucket,
    String? path, {
    String filesCdnUrl = YapinEndpoints.filesCdnUrl,
    String webBaseUrl = YapinEndpoints.webBaseUrl,
    String supabaseUrl = YapinEndpoints.supabaseUrl,
    bool soundsAllOnR2 = false,
  }) {
    if (path == null || path.isEmpty) return null;
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return path;
    }
    if (path.startsWith('/')) {
      return '$webBaseUrl$path';
    }

    final premadeMatch = _premadeRegex.firstMatch(path);
    if (premadeMatch != null) {
      return '$webBaseUrl/premade/${premadeMatch.group(1)}';
    }

    final encodedPath = path.split('/').map(Uri.encodeComponent).join('/');
    if (isR2Bucket(bucket, path, soundsAllOnR2: soundsAllOnR2)) {
      return '$filesCdnUrl/$bucket/$encodedPath';
    }
    return '$supabaseUrl/storage/v1/object/public/$bucket/$encodedPath';
  }

  static bool isR2Bucket(
    String bucket,
    String path, {
    bool soundsAllOnR2 = false,
  }) {
    if (path.isEmpty) return false;
    if (bucket == 'sounds') {
      final fileName = path.split('/').last;
      return soundsAllOnR2 || fileName.startsWith('r2-');
    }
    return YapinEndpoints.r2Buckets.contains(bucket);
  }
}
