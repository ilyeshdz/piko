import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/platform/window_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('WindowBridge forwards native windowVisibilityChanged events', () async {
    const channel = MethodChannel(WindowBridge.channelName);
    final bridge = WindowBridge(channel: channel);
    addTearDown(bridge.dispose);

    final events = <bool>[];
    final sub = bridge.onWindowVisibilityChanged.listen(events.add);
    addTearDown(sub.cancel);

    const codec = StandardMethodCodec();
    for (final value in <Object?>[false, true, 'ignored']) {
      final data = codec.encodeMethodCall(
        MethodCall('windowVisibilityChanged', value),
      );
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(WindowBridge.channelName, data, (_) {});
    }

    await Future<void>.delayed(Duration.zero);
    expect(events, <bool>[false, true]);
  });

  test('WindowBridge returns processFootprintBytes or null when unsupported', () async {
    const channel = MethodChannel(WindowBridge.channelName);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final bridge = WindowBridge(channel: channel);
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      bridge.dispose();
    });

    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'processFootprintBytes') return 104857600;
      return null;
    });
    expect(await bridge.processFootprintBytes(), 104857600);

    messenger.setMockMethodCallHandler(channel, (call) async {
      throw MissingPluginException();
    });
    expect(await bridge.processFootprintBytes(), isNull);
  });

  test('WindowBridge forwards memoryPressure, systemMemoryBytes, and trimNativeMemory', () async {
    const channel = MethodChannel(WindowBridge.channelName);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final bridge = WindowBridge(channel: channel);
    final pressures = <String>[];
    final sub = bridge.onMemoryPressure.listen(pressures.add);
    var trimmed = false;
    addTearDown(() {
      sub.cancel();
      messenger.setMockMethodCallHandler(channel, null);
      bridge.dispose();
    });

    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'systemMemoryBytes') return 8589934592;
      if (call.method == 'trimNativeMemory') trimmed = true;
      return null;
    });
    expect(await bridge.systemMemoryBytes(), 8589934592);
    await bridge.trimNativeMemory();
    expect(trimmed, isTrue);

    const codec = StandardMethodCodec();
    for (final value in <Object?>['warning', 'critical', 42]) {
      final data = codec.encodeMethodCall(
        MethodCall('memoryPressure', value),
      );
      await messenger.handlePlatformMessage(
        WindowBridge.channelName,
        data,
        (_) {},
      );
    }
    await Future<void>.delayed(Duration.zero);
    expect(pressures, <String>['warning', 'critical']);
  });
}
