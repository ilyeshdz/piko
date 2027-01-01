import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/keyboard/shortcut_labels.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('uses Mac modifier symbols on macOS', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;

    expect(PikoShortcutLabels.primary, '⌘');
    expect(PikoShortcutLabels.alternate, '⌥');
  });

  for (final platform in <TargetPlatform>[
    TargetPlatform.windows,
    TargetPlatform.linux,
  ]) {
    test('uses Ctrl and Alt on $platform', () {
      debugDefaultTargetPlatformOverride = platform;

      expect(PikoShortcutLabels.primary, 'Ctrl');
      expect(PikoShortcutLabels.alternate, 'Alt');
    });
  }
}
