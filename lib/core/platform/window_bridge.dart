import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Native macOS window chrome bridge (`dev.piko/window`) enabling custom
/// integrated titlebar dragging, double-click zoom, and native menu callbacks.
class WindowBridge {
  WindowBridge({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName) {
    _channel.setMethodCallHandler(_handleIncomingCall);
  }

  static const String channelName = 'dev.piko/window';
  final MethodChannel _channel;
  final StreamController<void> _openSettingsController =
      StreamController<void>.broadcast();

  Stream<void> get onOpenSettings => _openSettingsController.stream;

  Future<void> _handleIncomingCall(MethodCall call) async {
    if (call.method == 'openSettings' && !_openSettingsController.isClosed) {
      _openSettingsController.add(null);
    }
  }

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

  void dispose() {
    _channel.setMethodCallHandler(null);
    _openSettingsController.close();
  }
}

final windowBridgeProvider = Provider<WindowBridge>((ref) {
  final bridge = WindowBridge();
  ref.onDispose(bridge.dispose);
  return bridge;
});
