import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Strips line comments, block comments, and string literals so static design
/// system checks never trigger on doc comments or UI label text.
String _stripCommentsAndStrings(String source) {
  final out = StringBuffer();
  var i = 0;
  final n = source.length;

  while (i < n) {
    final c = source[i];
    final next = i + 1 < n ? source[i + 1] : '';

    // Line comment
    if (c == '/' && next == '/') {
      i += 2;
      while (i < n && source[i] != '\n') {
        i++;
      }
      continue;
    }

    // Block comment
    if (c == '/' && next == '*') {
      i += 2;
      while (i + 1 < n && !(source[i] == '*' && source[i + 1] == '/')) {
        if (source[i] == '\n') out.write('\n');
        i++;
      }
      i += 2;
      continue;
    }

    // Raw string literal
    if (c == 'r' && (next == "'" || next == '"')) {
      final quote = next;
      if (i + 3 < n && source[i + 2] == quote && source[i + 3] == quote) {
        final delim = quote * 3;
        i += 4;
        while (i + 2 < n && source.substring(i, i + 3) != delim) {
          if (source[i] == '\n') out.write('\n');
          i++;
        }
        i += 3;
        continue;
      }
      i += 2;
      while (i < n && source[i] != quote) {
        if (source[i] == '\n') out.write('\n');
        i++;
      }
      i++;
      continue;
    }

    // Regular single/double/triple quoted string literal
    if (c == "'" || c == '"') {
      if (i + 2 < n && source[i + 1] == c && source[i + 2] == c) {
        final delim = c * 3;
        i += 3;
        while (i + 2 < n && source.substring(i, i + 3) != delim) {
          if (source[i] == '\\' && i + 1 < n) {
            i += 2;
            continue;
          }
          if (source[i] == '\n') out.write('\n');
          i++;
        }
        i += 3;
        continue;
      }
      final quote = c;
      i++;
      while (i < n && source[i] != quote) {
        if (source[i] == '\\' && i + 1 < n) {
          i += 2;
          continue;
        }
        if (source[i] == '\n') out.write('\n');
        i++;
      }
      i++;
      continue;
    }

    out.write(c);
    i++;
  }

  return out.toString();
}

Iterable<File> _dartFilesIn(String dirPath) sync* {
  final dir = Directory(dirPath);
  if (!dir.existsSync()) return;
  for (final entity in dir.listSync(recursive: true)) {
    if (entity is File && entity.path.endsWith('.dart')) {
      yield entity;
    }
  }
}

void main() {
  test('lib/ never imports package:flutter/material.dart', () {
    final violations = <String>[];
    for (final file in _dartFilesIn('lib')) {
      final content = file.readAsStringSync();
      if (content.contains('package:flutter/material.dart')) {
        violations.add(file.path);
      }
    }
    expect(
      violations,
      isEmpty,
      reason:
          'Use package:material_ui/material_ui.dart instead of '
          'package:flutter/material.dart: $violations',
    );
  });

  test('lib/ never uses Material Icons.* (use LucideIcons.*)', () {
    final iconsPattern = RegExp(r'(?<![A-Za-z0-9_])Icons\s*\.');
    final violations = <String>[];
    for (final file in _dartFilesIn('lib')) {
      final stripped = _stripCommentsAndStrings(file.readAsStringSync());
      if (iconsPattern.hasMatch(stripped)) {
        violations.add(file.path);
      }
    }
    expect(
      violations,
      isEmpty,
      reason: 'Use LucideIcons.* instead of Material Icons.*: $violations',
    );
  });

  test('lib/features/ only uses Piko design system primitives', () {
    final forbiddenPatterns = <String, RegExp>{
      'AlertDialog': RegExp(r'(?<![A-Za-z0-9_])AlertDialog\s*\('),
      'SimpleDialog': RegExp(r'(?<![A-Za-z0-9_])SimpleDialog\s*\('),
      'Dialog': RegExp(r'(?<![A-Za-z0-9_])Dialog\s*\('),
      'showDialog': RegExp(r'(?<![A-Za-z0-9_])showDialog\b'),
      'showGeneralDialog': RegExp(r'(?<![A-Za-z0-9_])showGeneralDialog\b'),
      'showModalBottomSheet': RegExp(
        r'(?<![A-Za-z0-9_])showModalBottomSheet\b',
      ),
      'showBottomSheet': RegExp(r'(?<![A-Za-z0-9_])showBottomSheet\b'),
      'ElevatedButton': RegExp(r'(?<![A-Za-z0-9_])ElevatedButton\b'),
      'FilledButton': RegExp(r'(?<![A-Za-z0-9_])FilledButton\b'),
      'OutlinedButton': RegExp(r'(?<![A-Za-z0-9_])OutlinedButton\b'),
      'TextButton': RegExp(r'(?<![A-Za-z0-9_])TextButton\b'),
      'MaterialButton': RegExp(r'(?<![A-Za-z0-9_])MaterialButton\b'),
      'FloatingActionButton': RegExp(
        r'(?<![A-Za-z0-9_])FloatingActionButton\b',
      ),
      'IconButton': RegExp(r'(?<![A-Za-z0-9_])IconButton\b'),
      'TextField': RegExp(r'(?<![A-Za-z0-9_])TextField\s*\('),
      'TextFormField': RegExp(r'(?<![A-Za-z0-9_])TextFormField\s*\('),
      'Switch': RegExp(r'(?<![A-Za-z0-9_])Switch\s*\('),
      'SwitchListTile': RegExp(r'(?<![A-Za-z0-9_])SwitchListTile\b'),
      'Checkbox': RegExp(r'(?<![A-Za-z0-9_])Checkbox\s*\('),
      'CheckboxListTile': RegExp(r'(?<![A-Za-z0-9_])CheckboxListTile\b'),
      'Radio': RegExp(r'(?<![A-Za-z0-9_])Radio\s*\('),
      'RadioListTile': RegExp(r'(?<![A-Za-z0-9_])RadioListTile\b'),
      'DropdownButton': RegExp(r'(?<![A-Za-z0-9_])DropdownButton\b'),
      'DropdownButtonFormField': RegExp(
        r'(?<![A-Za-z0-9_])DropdownButtonFormField\b',
      ),
      'DropdownMenu': RegExp(r'(?<![A-Za-z0-9_])DropdownMenu\b'),
      'PopupMenuButton': RegExp(r'(?<![A-Za-z0-9_])PopupMenuButton\b'),
      'Tooltip': RegExp(r'(?<![A-Za-z0-9_])Tooltip\s*\('),
      'SnackBar': RegExp(r'(?<![A-Za-z0-9_])SnackBar\b'),
      'ScaffoldMessenger': RegExp(r'(?<![A-Za-z0-9_])ScaffoldMessenger\b'),
      'CircularProgressIndicator': RegExp(
        r'(?<![A-Za-z0-9_])CircularProgressIndicator\s*\(',
      ),
      'LinearProgressIndicator': RegExp(
        r'(?<![A-Za-z0-9_])LinearProgressIndicator\s*\(',
      ),
      'CircleAvatar': RegExp(r'(?<![A-Za-z0-9_])CircleAvatar\s*\('),
      'Chip': RegExp(r'(?<![A-Za-z0-9_])Chip\s*\('),
      'ActionChip': RegExp(r'(?<![A-Za-z0-9_])ActionChip\s*\('),
      'FilterChip': RegExp(r'(?<![A-Za-z0-9_])FilterChip\s*\('),
      'InputChip': RegExp(r'(?<![A-Za-z0-9_])InputChip\s*\('),
      'ChoiceChip': RegExp(r'(?<![A-Za-z0-9_])ChoiceChip\s*\('),
      'ListTile': RegExp(r'(?<![A-Za-z0-9_])ListTile\s*\('),
      'BoxShadow': RegExp(r'(?<![A-Za-z0-9_])BoxShadow\s*\('),
    };

    final violations = <String>[];
    for (final file in _dartFilesIn('lib/features')) {
      final stripped = _stripCommentsAndStrings(file.readAsStringSync());
      for (final entry in forbiddenPatterns.entries) {
        if (entry.value.hasMatch(stripped)) {
          violations.add('${file.path}: ${entry.key}');
        }
      }
    }

    expect(
      violations,
      isEmpty,
      reason:
          'Use Piko* components from lib/ui/piko_ui.dart instead of raw '
          'Material primitives or ad-hoc shadows:\n${violations.join('\n')}',
    );
  });

  test('lib/ui/piko_ui.dart exports every lib/ui/piko_*.dart component', () {
    final barrel = File('lib/ui/piko_ui.dart').readAsStringSync();
    final missing = <String>[];
    for (final file in _dartFilesIn('lib/ui')) {
      final name = file.uri.pathSegments.last;
      if (name == 'piko_ui.dart') continue;
      if (!name.startsWith('piko_') && name != 'tokens.dart') continue;
      if (!barrel.contains("export '$name';")) {
        missing.add(name);
      }
    }
    expect(
      missing,
      isEmpty,
      reason: 'Missing exports in lib/ui/piko_ui.dart: $missing',
    );
  });

  test(
    'lib/ui/piko_dropdown.dart uses Piko popover menu, not PopupMenuButton',
    () {
      final stripped = _stripCommentsAndStrings(
        File('lib/ui/piko_dropdown.dart').readAsStringSync(),
      );
      expect(stripped.contains('PopupMenuButton'), isFalse);
    },
  );

  test('lib/core/ never imports lib/ui/ or lib/features/', () {
    final violations = <String>[];
    final importPattern = RegExp(
      r'''import\s+['"](?:package:piko/)?(?:\.\./)*(?:ui|features)/''',
    );
    for (final file in _dartFilesIn('lib/core')) {
      final stripped = _stripCommentsAndStrings(file.readAsStringSync());
      if (importPattern.hasMatch(file.readAsStringSync()) &&
          stripped.isNotEmpty) {
        final rawLines = file.readAsLinesSync();
        for (final line in rawLines) {
          if (importPattern.hasMatch(line)) {
            violations.add('${file.path}: ${line.trim()}');
          }
        }
      }
    }
    expect(
      violations,
      isEmpty,
      reason: 'lib/core/ must not import lib/ui/ or lib/features/: $violations',
    );
  });

  test('lib/ui/ never imports lib/features/ or flutter_riverpod', () {
    final violations = <String>[];
    final forbidden = RegExp(
      r'''import\s+['"](?:package:flutter_riverpod/|(?:package:piko/)?(?:\.\./)*features/)''',
    );
    for (final file in _dartFilesIn('lib/ui')) {
      for (final line in file.readAsLinesSync()) {
        if (forbidden.hasMatch(line)) {
          violations.add('${file.path}: ${line.trim()}');
        }
      }
    }
    expect(
      violations,
      isEmpty,
      reason:
          'lib/ui/ must not import lib/features/ or flutter_riverpod: $violations',
    );
  });
}
