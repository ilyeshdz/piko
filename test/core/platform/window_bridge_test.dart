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
}
