import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'custom_theme.dart';

/// Portable ZIP format for backing up a collection of `.design` theme files.
abstract final class PikoThemeLibrary {
  static const int maxFileBytes = 20 * 1024 * 1024;
  static const int maxThemeBytes = 1024 * 1024;
  static const int maxThemeCount = 100;

  static Uint8List encode(Iterable<PikoCustomTheme> themes) {
    final archive = Archive();
    var totalBytes = 0;
    for (final theme in themes) {
      final name = theme.name
          .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '-')
          .toLowerCase();
      final content = utf8.encode(theme.encode());
      if (content.length > maxThemeBytes) {
        throw const FormatException('A theme is larger than 1 MB.');
      }
      totalBytes += content.length;
      if (totalBytes > maxFileBytes) {
        throw const FormatException('The library is larger than 20 MB.');
      }
      archive.addFile(
        ArchiveFile('$name-${theme.id}.design', content.length, content),
      );
    }
    if (archive.files.length > maxThemeCount) {
      throw const FormatException('A library can contain up to 100 themes.');
    }
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  static List<PikoCustomTheme> decode(List<int> bytes) {
    if (bytes.length > maxFileBytes) {
      throw const FormatException('The library is larger than 20 MB.');
    }
    final archive = ZipDecoder().decodeBytes(bytes);
    final themes = <PikoCustomTheme>[];
    var totalBytes = 0;
    for (final entry in archive.files.where(
      (file) => file.isFile && file.name.toLowerCase().endsWith('.design'),
    )) {
      if (themes.length >= maxThemeCount || entry.size > maxThemeBytes) {
        throw const FormatException(
          'The library has too many themes or an oversized theme file.',
        );
      }
      totalBytes += entry.size;
      if (totalBytes > maxFileBytes) {
        throw const FormatException(
          'The uncompressed library is larger than 20 MB.',
        );
      }
      themes.add(
        PikoCustomTheme.decode(
          utf8.decode(entry.content),
          id: '${DateTime.now().microsecondsSinceEpoch}-${themes.length}',
        ),
      );
    }
    if (themes.isEmpty) {
      throw const FormatException(
        'This library does not contain any .design themes.',
      );
    }
    return List<PikoCustomTheme>.unmodifiable(themes);
  }
}
