import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Native macOS window chrome bridge (`dev.piko/window`) enabling custom
/// integrated titlebar dragging and double-click zoom.
class WindowBridge {
  WindowBridge({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'dev.piko/window';
  final MethodChannel _channel;

  Future<void> startDragging() async {
    try {
      await _channel.invokeMethod<void>('startDragging');
    } on MissingPluginException {
      // No-op outside native macOS window runner (tests, Linux, Windows).
    } on PlatformException {
      // Ignore transient dragging failures.
    }
  }

  Future<void> zoom() async {
    try {
      await _channel.invokeMethod<void>('zoom');
    } on MissingPluginException {
      // No-op outside native macOS window runner.
    } on PlatformException {
      // Ignore transient zoom failures.
    }
  }
}

final windowBridgeProvider = Provider<WindowBridge>(
  (ref) => WindowBridge(),
);
