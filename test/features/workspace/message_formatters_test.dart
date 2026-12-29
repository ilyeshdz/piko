import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/features/workspace/widgets/message_formatters.dart';

void main() {
  group('formatMessageTimestamp', () {
    final now = DateTime(2026, 12, 29, 14, 30);

    test('formats same-day timestamps as Today at h:mm AM/PM', () {
      expect(
        formatMessageTimestamp(DateTime(2026, 12, 29, 1, 24).toUtc(), now: now),
        'Today at 1:24 AM',
      );
      expect(
        formatMessageTimestamp(DateTime(2026, 12, 29, 0, 5).toUtc(), now: now),
        'Today at 12:05 AM',
      );
      expect(
        formatMessageTimestamp(DateTime(2026, 12, 29, 13, 9).toUtc(), now: now),
        'Today at 1:09 PM',
      );
    });

    test('formats previous-day timestamps as Yesterday at h:mm AM/PM', () {
      expect(
        formatMessageTimestamp(DateTime(2026, 12, 28, 21, 5).toUtc(), now: now),
        'Yesterday at 9:05 PM',
      );
    });

    test('formats older timestamps as M/D/YY, h:mm AM/PM', () {
      expect(
        formatMessageTimestamp(DateTime(2026, 11, 3, 12, 0).toUtc(), now: now),
        '11/3/26, 12:00 PM',
      );
    });
  });

  group('formatFullDateDivider', () {
    test('formats full weekday, month, day, and year', () {
      expect(
        formatFullDateDivider(DateTime(2026, 12, 29, 10, 0).toUtc()),
        'Tuesday, December 29, 2026',
      );
    });
  });

  group('parseInlineMessageSpans', () {
    const base = TextStyle(fontSize: 14);
    const code = TextStyle(fontSize: 12.5, fontFamily: 'monospace');
    const bold = TextStyle(fontSize: 14, fontWeight: FontWeight.w700);

    test('splits inline code and bold segments cleanly', () {
      final spans = parseInlineMessageSpans(
        'Run `bootstrap_v5` and press **Enter** now',
        baseStyle: base,
        codeStyle: code,
        boldStyle: bold,
      );

      expect(spans, hasLength(5));
      expect((spans[0] as TextSpan).text, 'Run ');
      expect((spans[1] as TextSpan).text, ' bootstrap_v5 ');
      expect((spans[1] as TextSpan).style?.fontFamily, 'monospace');
      expect((spans[2] as TextSpan).text, ' and press ');
      expect((spans[3] as TextSpan).text, 'Enter');
      expect((spans[3] as TextSpan).style?.fontWeight, FontWeight.w700);
      expect((spans[4] as TextSpan).text, ' now');
    });

    test('returns plain base span when no formatting tokens exist', () {
      final spans = parseInlineMessageSpans(
        'Plain message',
        baseStyle: base,
        codeStyle: code,
        boldStyle: bold,
      );
      expect(spans, hasLength(1));
      expect((spans.single as TextSpan).text, 'Plain message');
    });
  });

  group('parseHexColor', () {
    test(
      'parses 6-digit and 8-digit hex strings and rejects invalid input',
      () {
        expect(parseHexColor('#60A5FA'), const Color(0xFF60A5FA));
        expect(parseHexColor('8034D399'), const Color(0x8034D399));
        expect(parseHexColor('not-a-color'), isNull);
        expect(parseHexColor(null), isNull);
      },
    );
  });
}
