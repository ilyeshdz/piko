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

  static const String staticCdnUrl = '${YapinEndpoints.filesCdnUrl}/static';

  static const Set<String> staticDecos = <String>{
    'cat',
    'crown',
    'flames',
    'halo',
    'headphones',
    'hearts',
    'horns',
    'laurel',
    'lightning',
    'snow',
    'stars',
    'wings',
  };

  /// Resolves a Yapin `avatar_deco` value to a remote CDN URL and format flag.
  ///
  /// Returns `null` for empty values or client-side `fx:*` ring effects.
  static ({String url, bool isSvg})? resolveAvatarDecoration(
    String? deco, {
    bool still = true,
    String webBaseUrl = YapinEndpoints.webBaseUrl,
  }) {
    if (deco == null) return null;
    final trimmed = deco.trim();
    if (trimmed.isEmpty || trimmed.startsWith('fx:')) return null;
    if (trimmed.startsWith('c:')) {
      final path = trimmed.substring(2).trim();
      final needsCompositedDeco = RegExp(
        r'-z\.(gif|webp)$',
        caseSensitive: false,
      ).hasMatch(path);
      final url = resolve(
        'avatars',
        needsCompositedDeco ? '$path.deco.webp' : path,
        webBaseUrl: webBaseUrl,
      );
      if (url == null) return null;
      return (url: url, isSvg: path.toLowerCase().endsWith('.svg'));
    }
    final slug = trimmed.toLowerCase();
    final safe = RegExp(r'^[a-z0-9_-]+$').hasMatch(slug);
    if (!safe) return null;
    final assetPath = '/deco/${still ? 'still/' : ''}$slug.svg';
    final url = staticDecos.contains(slug)
        ? '$staticCdnUrl$assetPath'
        : '$webBaseUrl$assetPath';
    return (url: url, isSvg: true);
  }

  /// Only first-party avatar and icon GIFs have a known still variant.
  /// Leave signed, third-party and other media URLs untouched.
  static String? decorativeStill(String url) {
    if (!url.toLowerCase().endsWith('.gif') ||
        url.contains('?') ||
        url.contains('#')) {
      return null;
    }
    const cdn = YapinEndpoints.filesCdnUrl;
    if (!url.startsWith('$cdn/avatars/') && !url.startsWith('$cdn/icons/')) {
      return null;
    }
    return '$url.still.webp';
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
