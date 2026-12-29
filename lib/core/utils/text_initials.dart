bool _isRegionalIndicator(int rune) => rune >= 0x1F1E6 && rune <= 0x1F1FF;

bool _isVariationSelector(int rune) => rune == 0xFE0E || rune == 0xFE0F;

bool _isSkinToneModifier(int rune) => rune >= 0x1F3FB && rune <= 0x1F3FF;

bool _isCombiningMark(int rune) =>
    (rune >= 0x0300 && rune <= 0x036F) ||
    (rune >= 0x1AB0 && rune <= 0x1AFF) ||
    (rune >= 0x1DC0 && rune <= 0x1DFF) ||
    (rune >= 0x20D0 && rune <= 0x20FF) ||
    (rune >= 0xFE20 && rune <= 0xFE2F);

bool _isKeycapEnclosing(int rune) => rune == 0x20E3;

bool _isExtend(int rune) =>
    _isVariationSelector(rune) ||
    _isSkinToneModifier(rune) ||
    _isCombiningMark(rune) ||
    _isKeycapEnclosing(rune);

List<String> _graphemeClusters(String text, {int? limit}) {
  final runes = text.runes.toList(growable: false);
  if (runes.isEmpty) return const <String>[];

  final clusters = <String>[];
  var i = 0;
  while (i < runes.length && (limit == null || clusters.length < limit)) {
    final buf = StringBuffer()..writeCharCode(runes[i]);
    final first = runes[i];
    i++;

    // Keep pairs of regional indicators together (e.g. flag emojis).
    if (_isRegionalIndicator(first) &&
        i < runes.length &&
        _isRegionalIndicator(runes[i])) {
      buf.writeCharCode(runes[i]);
      i++;
    }

    while (i < runes.length) {
      final next = runes[i];
      if (_isExtend(next)) {
        buf.writeCharCode(next);
        i++;
        continue;
      }
      // Keep ZWJ sequences intact (e.g. family/profession emojis).
      if (next == 0x200D) {
        buf.writeCharCode(next);
        i++;
        if (i < runes.length) {
          buf.writeCharCode(runes[i]);
          i++;
        }
        continue;
      }
      break;
    }

    clusters.add(buf.toString());
  }

  return clusters;
}

/// Returns the first user-perceived grapheme cluster of [text], keeping
/// surrogate pairs, variation selectors, skin-tone modifiers, flags, combining
/// marks, and ZWJ emoji sequences intact.
String firstGraphemeCluster(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return '';
  final clusters = _graphemeClusters(trimmed, limit: 1);
  return clusters.isEmpty ? '' : clusters.first;
}

/// Extracts up to [maxCount] grapheme-safe uppercase initials from [raw].
String extractInitials(String raw, {String fallback = '?', int maxCount = 2}) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return fallback;
  final parts = trimmed
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return fallback;
  if (maxCount <= 1) {
    final first = firstGraphemeCluster(parts.first);
    return first.isEmpty ? fallback : first.toUpperCase();
  }
  if (parts.length >= 2) {
    final first = firstGraphemeCluster(parts[0]);
    final second = firstGraphemeCluster(parts[1]);
    return '$first$second'.toUpperCase();
  }
  final clusters = _graphemeClusters(parts.first, limit: maxCount);
  if (clusters.isEmpty) return fallback;
  return clusters.join().toUpperCase();
}
