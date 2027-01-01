import 'package:flutter/foundation.dart';

/// Platform aware labels for the modifier keys used by Piko shortcuts.
abstract final class PikoShortcutLabels {
  static bool get isMacOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

  static String get primary => isMacOS ? '⌘' : 'Ctrl';
  static String get alternate => isMacOS ? '⌥' : 'Alt';
}
