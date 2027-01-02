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

    test('responsiveVariant selects verified CDN width buckets safely', () {
      const cdn = YapinEndpoints.filesCdnUrl;
      expect(
        YapinMediaUrlBuilder.responsiveVariant(
          '$cdn/avatars/u1/pic.png',
          targetWidthPx: 40,
        ),
        '$cdn/avatars/u1/pic.png.w48.webp',
      );
      expect(
        YapinMediaUrlBuilder.responsiveVariant(
          '$cdn/avatars/u1/pic.webp',
          targetWidthPx: 80,
        ),
        '$cdn/avatars/u1/pic.webp.w96.webp',
      );
      expect(
        YapinMediaUrlBuilder.responsiveVariant(
          '$cdn/icons/s1/logo.jpg',
          targetWidthPx: 256,
        ),
        '$cdn/icons/s1/logo.jpg.w192.webp',
      );
      expect(
        YapinMediaUrlBuilder.responsiveVariant(
          '$cdn/emojis/e1/wave.png',
          targetWidthPx: 48,
        ),
        '$cdn/emojis/e1/wave.png.w48.webp',
      );
      expect(
        YapinMediaUrlBuilder.responsiveVariant(
          '$cdn/stickers/s1/hi.png',
          targetWidthPx: 140,
        ),
        '$cdn/stickers/s1/hi.png.w160.webp',
      );
      expect(
        YapinMediaUrlBuilder.responsiveVariant(
          '$cdn/banners/s1/hero.png',
          targetWidthPx: 384,
        ),
        '$cdn/banners/s1/hero.png.w480.webp',
      );
      expect(
        YapinMediaUrlBuilder.responsiveVariant(
          '$cdn/attachments/c1/shot.png',
          targetWidthPx: 320,
        ),
        '$cdn/attachments/c1/shot.png.w400.webp',
      );
      // Skip GIFs, SVGs, derived variants, query URLs, and third-party hosts.
      expect(
        YapinMediaUrlBuilder.responsiveVariant(
          '$cdn/avatars/u1/anim.gif',
          targetWidthPx: 48,
        ),
        isNull,
      );
      expect(
        YapinMediaUrlBuilder.responsiveVariant(
          '$cdn/avatars/u1/icon.svg',
          targetWidthPx: 48,
        ),
        isNull,
      );
      expect(
        YapinMediaUrlBuilder.responsiveVariant(
          '$cdn/avatars/u1/pic.png.w48.webp',
          targetWidthPx: 48,
        ),
        isNull,
      );
      expect(
        YapinMediaUrlBuilder.responsiveVariant(
          '$cdn/avatars/u1/pic.png.still.webp',
          targetWidthPx: 48,
        ),
        isNull,
      );
      expect(
        YapinMediaUrlBuilder.responsiveVariant(
          '$cdn/attachments/c1/shot.png?sig=1',
          targetWidthPx: 320,
        ),
        isNull,
      );
      expect(
        YapinMediaUrlBuilder.responsiveVariant(
          'https://cdn.example.com/attachments/c1/shot.png',
          targetWidthPx: 320,
        ),
        isNull,
      );
    });

    test('decorativeStill covers first-party avatar, icon, and banner GIF/WebP', () {
      const cdn = YapinEndpoints.filesCdnUrl;
      expect(
        YapinMediaUrlBuilder.decorativeStill('$cdn/avatars/u1/a.gif'),
        '$cdn/avatars/u1/a.gif.still.webp',
      );
      expect(
        YapinMediaUrlBuilder.decorativeStill('$cdn/icons/s1/i.webp'),
        '$cdn/icons/s1/i.webp.still.webp',
      );
      expect(
        YapinMediaUrlBuilder.decorativeStill('$cdn/banners/s1/b.gif'),
        '$cdn/banners/s1/b.gif.still.webp',
      );
      expect(
        YapinMediaUrlBuilder.decorativeStill('$cdn/avatars/u1/a.gif.still.webp'),
        isNull,
      );
      expect(
        YapinMediaUrlBuilder.decorativeStill('$cdn/attachments/c1/x.gif'),
        isNull,
      );
      expect(
        YapinMediaUrlBuilder.decorativeStill('$cdn/avatars/u1/a.png'),
        isNull,
      );
      expect(
        YapinMediaUrlBuilder.decorativeStill('$cdn/avatars/u1/a.gif?s=1'),
        isNull,
      );
    });
  });
}
