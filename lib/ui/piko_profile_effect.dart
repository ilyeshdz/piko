import 'package:dio/dio.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xml/xml.dart';

import '../core/network/yapin_media_url.dart';
import 'piko_image_cache.dart';
import 'piko_media_image.dart';

/// The same effect artwork used in the picker and on profiles.
class PikoProfileEffect extends StatelessWidget {
  const PikoProfileEffect({super.key, required this.value, this.unavailable});

  final String? value;
  final Widget? unavailable;

  static const _builtInFiles = {
    'staff': 'staff.svg',
    'advent': 'advent.svg',
    'starry-night': 'starry-night-tile.svg',
    'embers': 'embers-tile.svg',
  };

  static const int _maxCachedFrames = 16;
  static final _frames = <String, Future<String>>{};
  static Dio? _client;

  static Dio _sharedClient() => _client ??= Dio(
    BaseOptions(receiveTimeout: const Duration(seconds: 10)),
  );

  @visibleForTesting
  static void clearCache() => _frames.clear();

  static Future<String> _cachedFrame(String url) {
    final existing = _frames.remove(url);
    if (existing != null) {
      _frames[url] = existing;
      return existing;
    }
    while (_frames.length >= _maxCachedFrames) {
      _frames.remove(_frames.keys.first);
    }
    final future = _loadFrame(url);
    _frames[url] = future;
    return future;
  }

  static Future<String> _loadFrame(String url) async {
    try {
      final result = await _sharedClient().get<String>(
        url,
        options: Options(responseType: ResponseType.plain),
      );
      return yapinEffectPreviewFrame(result.data ?? '');
    } catch (_) {
      final _ = _frames.remove(url);
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    final effect = value?.trim() ?? '';
    final builtIn = _builtInFiles[effect];
    final fallback = unavailable ?? const SizedBox.shrink();
    final path = builtIn != null
        ? '/premade/effects/$builtIn'
        : effect.startsWith('p:')
        ? effect.substring(2)
        : null;
    final url = YapinMediaUrlBuilder.resolve('avatars', path);
    if (url == null) return fallback;
    if (builtIn == null) {
      final cleanPath = url.toLowerCase().split('?').first.split('#').first;
      if (cleanPath.endsWith('.svg')) {
        return PikoMediaImage(
          url: url,
          fit: BoxFit.fill,
          cacheWidth: 512,
          cacheHeight: 512,
          errorWidget: fallback,
        );
      }
      return Image(
        gaplessPlayback: true,
        image: PikoImageCache.decorativeProvider(
          url,
          paused: !TickerMode.valuesOf(context).enabled,
          maxWidth: 512,
          maxHeight: 512,
        ),
        fit: BoxFit.fill,
        filterQuality: FilterQuality.low,
        errorBuilder: (_, _, _) => fallback,
      );
    }
    return FutureBuilder<String>(
      key: ValueKey(url),
      future: _cachedFrame(url),
      builder: (context, snapshot) {
        final svg = snapshot.data;
        if (svg == null) {
          return snapshot.hasError ? fallback : const SizedBox.shrink();
        }
        return SvgPicture.string(
          svg,
          fit: BoxFit.fill,
          errorBuilder: (_, _, _) => fallback,
        );
      },
    );
  }
}

/// Resolves a representative frame of Yapin's built-in SVGs. Flutter's SVG
/// renderer skips SMIL, which otherwise leaves some particles off canvas.
@visibleForTesting
String yapinEffectPreviewFrame(String source) {
  final document = XmlDocument.parse(source);
  final animations = document.descendants
      .whereType<XmlElement>()
      .where(
        (element) =>
            {'animate', 'animateTransform'}.contains(element.name.local),
      )
      .toList();
  for (final animation in animations) {
    final target = animation.parent;
    if (target is! XmlElement) continue;
    final values = animation.getAttribute('values')?.split(';') ?? const [];
    final middle = values.isEmpty ? null : values[values.length ~/ 2].trim();
    if (middle != null &&
        animation.getAttribute('attributeName') == 'opacity') {
      target.setAttribute('opacity', middle);
    } else if (middle != null && animation.name.local == 'animateTransform') {
      final type = animation.getAttribute('type');
      if (type != null) {
        final transform = target.getAttribute('transform') ?? '';
        target.setAttribute('transform', '$transform $type($middle)'.trim());
      }
    }
    animation.remove();
  }
  return document.toXmlString();
}
