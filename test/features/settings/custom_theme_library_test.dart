import 'package:flutter_test/flutter_test.dart';
import 'package:piko/features/settings/custom_theme.dart';
import 'package:piko/features/settings/custom_theme_library.dart';
import 'package:piko/ui/tokens.dart';

void main() {
  test('theme library ZIP round-trips all .design themes and fonts', () {
    const themes = <PikoCustomTheme>[
      PikoCustomTheme(
        id: 'one',
        name: 'Evening',
        basePreset: PikoThemePreset.obsidian,
        colors: <String, String>{'chatBg': '#121426', 'accent': '#9D71FF'},
        fontFamily: 'Georgia',
      ),
      PikoCustomTheme(
        id: 'two',
        name: 'Daylight',
        basePreset: PikoThemePreset.light,
        colors: <String, String>{'surfaceElevated': '#F4F4FA'},
      ),
    ];

    final decoded = PikoThemeLibrary.decode(PikoThemeLibrary.encode(themes));
    expect(decoded, hasLength(2));
    expect(decoded.map((theme) => theme.name), <String>['Evening', 'Daylight']);
    expect(decoded.first.colors, themes.first.colors);
    expect(decoded.first.fontFamily, 'Georgia');
    expect(decoded.last.basePreset, PikoThemePreset.light);
  });

  test('theme library rejects invalid archives and oversized inputs', () {
    expect(() => PikoThemeLibrary.decode(<int>[1, 2, 3]), throwsA(anything));
    expect(
      () => PikoThemeLibrary.decode(
        List<int>.filled(PikoThemeLibrary.maxFileBytes + 1, 0),
      ),
      throwsFormatException,
    );
  });
}
