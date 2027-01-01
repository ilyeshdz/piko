import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum KeybindCategory { navigation, voice, application }

class PikoKeybind {
  const PikoKeybind({
    required this.category,
    required this.key,
    required this.action,
    this.onRelease,
    this.primary = false,
    this.shift = false,
    this.alt = false,
  });

  final KeybindCategory category;
  final LogicalKeyboardKey key;
  final bool primary;
  final bool shift;
  final bool alt;
  final VoidCallback action;
  final VoidCallback? onRelease;
}

/// A small, composable shortcut dispatcher. Features register their bindings
/// by category and can share modifier/platform matching behavior.
class KeybindRegistry {
  const KeybindRegistry(this.bindings);

  final List<PikoKeybind> bindings;

  bool handle(KeyEvent event, {Set<KeybindCategory>? categories}) {
    if (event is! KeyDownEvent && event is! KeyUpEvent) return false;
    final keyboard = HardwareKeyboard.instance;
    final isMac = !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
    for (final binding in bindings) {
      if (categories != null && !categories.contains(binding.category)) {
        continue;
      }
      if (event is KeyUpEvent) {
        if (event.logicalKey == binding.key && binding.onRelease != null) {
          binding.onRelease!();
          return true;
        }
        continue;
      }
      final primaryDown = isMac
          ? keyboard.isMetaPressed
          : keyboard.isControlPressed;
      if (event.logicalKey == binding.key &&
          primaryDown == binding.primary &&
          keyboard.isShiftPressed == binding.shift &&
          keyboard.isAltPressed == binding.alt) {
        binding.action();
        return true;
      }
    }
    return false;
  }
}
