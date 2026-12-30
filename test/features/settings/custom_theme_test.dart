import 'package:flutter_test/flutter_test.dart';
import 'package:piko/features/settings/custom_theme.dart';
import 'package:piko/ui/tokens.dart';

void main() {
  test('design file round trips with preset and color overrides', () {
    const theme = PikoCustomTheme(
      id: 'theme-1',
      name: 'Midnight violet',
      basePreset: PikoThemePreset.oled,
      colors: <String, String>{'chatBg': '#101020', 'accent': '#D04CFF'},
    );

    final decoded = PikoCustomTheme.decode(theme.encode(), id: theme.id);
    expect(decoded.id, theme.id);
    expect(decoded.name, theme.name);
    expect(decoded.basePreset, PikoThemePreset.oled);
    expect(decoded.colors, theme.colors);
  });

  test(
    'design file rejects unsupported versions, tokens, and invalid colors',
    () {
      expect(
        () => PikoCustomTheme.decode('{"format":"piko-design","version":2}'),
        throwsFormatException,
      );
      expect(
        () => PikoCustomTheme.decode(
          '{"format":"piko-design","version":1,"name":"Oops","basePreset":"oled","colors":{"unknown":"#FFFFFF"}}',
        ),
        throwsFormatException,
      );
      expect(
        () => PikoCustomTheme.decode(
          '{"format":"piko-design","version":1,"name":"Oops","basePreset":"oled","colors":{"chatBg":"not-a-color"}}',
        ),
        throwsFormatException,
      );
    },
  );

  test('color overrides only alter known tokens and preserve base palette', () {
    final result = PikoColors.oled.withHexValues(const <String, String>{
      'chatBg': '#101020',
      'accent': '#D04CFF',
      'madeUp': '#FFFFFF',
    });
    expect(result.chatBg.toARGB32(), 0xFF101020);
    expect(result.accent.toARGB32(), 0xFFD04CFF);
    expect(result.railBg, PikoColors.oled.railBg);
  });
}
