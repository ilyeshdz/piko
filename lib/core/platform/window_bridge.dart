import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'memory_budget.dart';

bool get supportsCustomWindowControls =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux);

bool get supportsNativeTitleBarPreference =>
    supportsCustomWindowControls ||
    (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS);

/// Desktop window chrome and native menu callbacks.
class WindowBridge {
  WindowBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName) {
    _channel.setMethodCallHandler(_handleIncomingCall);
  }

  static const String channelName = 'dev.piko/window';
  final MethodChannel _channel;
  final StreamController<void> _openSettingsController =
      StreamController<void>.broadcast();
  final StreamController<void> _checkForUpdatesController =
      StreamController<void>.broadcast();
  final StreamController<bool> _maximizedController =
      StreamController<bool>.broadcast();
  final StreamController<bool> _windowVisibilityController =
      StreamController<bool>.broadcast();
  final StreamController<String> _memoryPressureController =
      StreamController<String>.broadcast();

  Stream<void> get onOpenSettings => _openSettingsController.stream;
  Stream<void> get onCheckForUpdates => _checkForUpdatesController.stream;
  Stream<bool> get onWindowVisibilityChanged =>
      _windowVisibilityController.stream;
  Stream<String> get onMemoryPressure => _memoryPressureController.stream;

  Stream<bool> watchMaximized() => Stream.multi((controller) {
    var receivedUpdate = false;
    final subscription = _maximizedController.stream.listen((maximized) {
      receivedUpdate = true;
      controller.add(maximized);
    }, onDone: controller.close);
    controller.onCancel = subscription.cancel;
    unawaited(
      _invoke<bool>('isMaximized').then((maximized) {
        if (!receivedUpdate && !controller.isClosed) {
          controller.add(maximized ?? false);
        }
      }),
    );
  });

  Future<void> _handleIncomingCall(MethodCall call) async {
    if (call.method == 'openSettings' && !_openSettingsController.isClosed) {
      _openSettingsController.add(null);
    } else if (call.method == 'checkForUpdates' &&
        !_checkForUpdatesController.isClosed) {
      _checkForUpdatesController.add(null);
    } else if (call.method == 'maximizedChanged' &&
        call.arguments is bool &&
        !_maximizedController.isClosed) {
      _maximizedController.add(call.arguments as bool);
    } else if (call.method == 'windowVisibilityChanged' &&
        call.arguments is bool &&
        !_windowVisibilityController.isClosed) {
      _windowVisibilityController.add(call.arguments as bool);
    } else if (call.method == 'memoryPressure' &&
        call.arguments is String &&
        !_memoryPressureController.isClosed) {
      _memoryPressureController.add(call.arguments as String);
    }
  }

  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<bool> setNativeTitleBar(bool native) async =>
      await _invoke<bool>('setNativeTitleBar', native) ?? false;

  /// Cumulative user + kernel time across all threads in this process.
  Future<int?> processCpuMicros() => _invoke<int>('processCpuMicros');

  /// OS-reported physical memory footprint in bytes when supported.
  Future<int?> processFootprintBytes() => _invoke<int>('processFootprintBytes');

  /// Total physical RAM in bytes reported by the OS (falls back to Linux
  /// `/proc/meminfo` when the native bridge does not implement the call).
  Future<int?> systemMemoryBytes() async {
    final reported = await _invoke<int>('systemMemoryBytes');
    if (reported != null && reported > 0) return reported;
    return PikoMemoryBudget.detectLinuxPhysicalMemoryBytes();
  }

  /// Requests asynchronous native allocator pressure relief when supported.
  Future<void> trimNativeMemory() => _invoke<void>('trimNativeMemory');

  Future<void> startDragging() => _invoke<void>('startDragging');

  Future<void> zoom() => _invoke<void>('zoom');

  Future<void> minimize() => _invoke<void>('minimize');

  Future<void> close() => _invoke<void>('close');

  Future<bool> quitApp() async {
    try {
      await _channel.invokeMethod<void>('quitApp');
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  void dispose() {
    _channel.setMethodCallHandler(null);
    _openSettingsController.close();
    _checkForUpdatesController.close();
    _maximizedController.close();
    _windowVisibilityController.close();
    _memoryPressureController.close();
  }
}

final windowBridgeProvider = Provider<WindowBridge>((ref) {
  final bridge = WindowBridge();
  ref.onDispose(bridge.dispose);
  return bridge;
});
