import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/config/yapin_endpoints.dart';
import 'package:piko/core/network/yapin_media_url.dart';

void main() {
  group('YapinMediaUrlBuilder', () {
    test('returns null for null or empty path', () {
      expect(YapinMediaUrlBuilder.resolve('avatars', null), isNull);
      expect(YapinMediaUrlBuilder.resolve('avatars', ''), isNull);
    });

    test('passes through absolute HTTP/HTTPS URLs unchanged', () {
      expect(
        YapinMediaUrlBuilder.resolve(
          'avatars',
          'https://cdn.example.com/a.png',
        ),
        'https://cdn.example.com/a.png',
      );
    });

    test('prefixes relative root paths with webBaseUrl', () {
      expect(
        YapinMediaUrlBuilder.resolve('avatars', '/deco/star.svg'),
        '${YapinEndpoints.webBaseUrl}/deco/star.svg',
      );
    });

    test('rewrites premade SVG paths to /premade/...', () {
      const premade =
          '12345678-1234-1234-1234-1234567890ab/premade/emojis/xmas-santa.svg';
      expect(
        YapinMediaUrlBuilder.resolve('emojis', premade),
        '${YapinEndpoints.webBaseUrl}/premade/emojis/xmas-santa.svg',
      );
    });

    test('routes standard buckets to R2 CDN with segment encoding', () {
      for (final bucket in YapinEndpoints.r2Buckets) {
        expect(
          YapinMediaUrlBuilder.resolve(bucket, 'dir/my file.png'),
          '${YapinEndpoints.filesCdnUrl}/$bucket/dir/my%20file.png',
        );
      }
    });

    test('handles sounds bucket R2 vs Supabase fallback', () {
      expect(
        YapinMediaUrlBuilder.resolve('sounds', 'u1/r2-ping.mp3'),
        '${YapinEndpoints.filesCdnUrl}/sounds/u1/r2-ping.mp3',
      );
      expect(
        YapinMediaUrlBuilder.resolve('sounds', 'u1/legacy-ping.mp3'),
        '${YapinEndpoints.supabaseUrl}/storage/v1/object/public/sounds/u1/legacy-ping.mp3',
      );
      expect(
        YapinMediaUrlBuilder.resolve(
          'sounds',
          'u1/legacy-ping.mp3',
          soundsAllOnR2: true,
        ),
        '${YapinEndpoints.filesCdnUrl}/sounds/u1/legacy-ping.mp3',
      );
    });

    test('falls back to Supabase Storage for non-R2 buckets', () {
      expect(
        YapinMediaUrlBuilder.resolve('proofs', 'case/file.png'),
        '${YapinEndpoints.supabaseUrl}/storage/v1/object/public/proofs/case/file.png',
      );
    });
  });
}
