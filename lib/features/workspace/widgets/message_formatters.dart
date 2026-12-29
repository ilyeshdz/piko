import 'package:material_ui/material_ui.dart';

const List<String> _weekdays = <String>[
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const List<String> _months = <String>[
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Formats a UTC message timestamp using desktop chat style:
/// - Same calendar day: `"Today at 1:24 AM"`
/// - Previous calendar day: `"Yesterday at 9:05 PM"`
/// - Older: `"12/29/26, 1:24 AM"`
String formatMessageTimestamp(DateTime utc, {DateTime? now}) {
  final local = utc.toLocal();
  final ref = (now ?? DateTime.now()).toLocal();
  final timePart = _format12Hour(local);

  final dayStart = DateTime(local.year, local.month, local.day);
  final refStart = DateTime(ref.year, ref.month, ref.day);
  final dayDiff = refStart.difference(dayStart).inDays;

  if (dayDiff == 0) {
    return 'Today at $timePart';
  }
  if (dayDiff == 1) {
    return 'Yesterday at $timePart';
  }
  final yy = (local.year % 100).toString().padLeft(2, '0');
  return '${local.month}/${local.day}/$yy, $timePart';
}

/// Formats a full calendar date divider like `"Tuesday, December 29, 2026"`.
String formatFullDateDivider(DateTime utc) {
  final local = utc.toLocal();
  final weekday = _weekdays[local.weekday - 1];
  final month = _months[local.month - 1];
  return '$weekday, $month ${local.day}, ${local.year}';
}

String _format12Hour(DateTime dt) {
  final period = dt.hour >= 12 ? 'PM' : 'AM';
  final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final minute = dt.minute.toString().padLeft(2, '0');
  return '$hour12:$minute $period';
}

/// Parses inline `` `code` `` and `**bold**` markers into styled [TextSpan]s
/// while keeping text selectable.
List<InlineSpan> parseInlineMessageSpans(
  String text, {
  required TextStyle baseStyle,
  required TextStyle codeStyle,
  required TextStyle boldStyle,
}) {
  final pattern = RegExp(r'(`[^`\n]+`|\*\*[^*\n]+\*\*)');
  final spans = <InlineSpan>[];
  var cursor = 0;

  for (final match in pattern.allMatches(text)) {
    if (match.start > cursor) {
      spans.add(
        TextSpan(
          text: text.substring(cursor, match.start),
          style: baseStyle,
        ),
      );
    }

    final token = match.group(0)!;
    if (token.startsWith('`') && token.endsWith('`') && token.length > 2) {
      spans.add(
        TextSpan(
          text: ' ${token.substring(1, token.length - 1)} ',
          style: codeStyle,
        ),
      );
    } else if (token.startsWith('**') &&
        token.endsWith('**') &&
        token.length > 4) {
      spans.add(
        TextSpan(
          text: token.substring(2, token.length - 2),
          style: boldStyle,
        ),
      );
    } else {
      spans.add(TextSpan(text: token, style: baseStyle));
    }

    cursor = match.end;
  }

  if (cursor < text.length) {
    spans.add(TextSpan(text: text.substring(cursor), style: baseStyle));
  }
  return spans;
}

/// Parses `#RRGGBB` or `#AARRGGBB` role/accent hex colors safely.
Color? parseHexColor(String? raw) {
  if (raw == null) return null;
  var cleaned = raw.trim().replaceFirst('#', '');
  if (cleaned.length == 6) {
    cleaned = 'FF$cleaned';
  }
  if (cleaned.length != 8) return null;
  final value = int.tryParse(cleaned, radix: 16);
  if (value == null) return null;
  return Color(value);
}
