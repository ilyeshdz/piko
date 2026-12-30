import 'dart:convert';

import '../../ui/tokens.dart';

/// A portable, versioned Piko theme stored in a `.design` JSON file.
class PikoCustomTheme {
  const PikoCustomTheme({
    required this.id,
    required this.name,
    required this.basePreset,
    required this.colors,
    this.fontFamily = 'Default',
  });

  final String id;
  final String name;
  final PikoThemePreset basePreset;
  final Map<String, String> colors;
  final String fontFamily;

  PikoCustomTheme copyWith({
    String? id,
    String? name,
    PikoThemePreset? basePreset,
    Map<String, String>? colors,
    String? fontFamily,
  }) => PikoCustomTheme(
    id: id ?? this.id,
    name: name ?? this.name,
    basePreset: basePreset ?? this.basePreset,
    colors: colors ?? this.colors,
    fontFamily: fontFamily ?? this.fontFamily,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'format': 'piko-design',
    'version': 1,
    'name': name,
    'basePreset': basePreset.name,
    'fontFamily': fontFamily,
    'colors': colors,
  };

  String encode({bool pretty = true}) => pretty
      ? const JsonEncoder.withIndent('  ').convert(toJson())
      : jsonEncode(toJson());

  factory PikoCustomTheme.fromJson(Object? value, {String? id}) {
    if (value is! Map<String, dynamic> ||
        value['format'] != 'piko-design' ||
        value['version'] != 1) {
      throw const FormatException('This is not a supported Piko .design file.');
    }
    final name = value['name'];
    final presetName = value['basePreset'];
    final rawColors = value['colors'];
    final fontFamily = value['fontFamily'] ?? 'Default';
    final preset = PikoThemePreset.values
        .where((item) => item.name == presetName)
        .firstOrNull;
    if (name is! String ||
        name.trim().isEmpty ||
        preset == null ||
        rawColors is! Map ||
        fontFamily is! String ||
        !const <String>[
          'Default',
          'Arial',
          'Georgia',
          'Courier New',
        ].contains(fontFamily)) {
      throw const FormatException(
        'The theme name, base preset, or colors are invalid.',
      );
    }
    final colors = <String, String>{};
    for (final entry in rawColors.entries) {
      if (entry.key is! String ||
          !PikoColors.editableColorTokens.contains(entry.key) ||
          entry.value is! String) {
        throw const FormatException(
          'The theme contains an unknown color token.',
        );
      }
      final hex = (entry.value as String).trim();
      if (!RegExp(r'^#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$').hasMatch(hex)) {
        throw FormatException('Invalid color for ${entry.key}.');
      }
      colors[entry.key as String] = hex.toUpperCase();
    }
    return PikoCustomTheme(
      id: id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      name: name.trim(),
      basePreset: preset,
      colors: Map.unmodifiable(colors),
      fontFamily: fontFamily,
    );
  }

  static PikoCustomTheme decode(String source, {String? id}) {
    try {
      return PikoCustomTheme.fromJson(jsonDecode(source), id: id);
    } on FormatException {
      rethrow;
    } on Object {
      throw const FormatException('The .design file is not valid JSON.');
    }
  }
}
