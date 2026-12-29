import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/auth/yapper_storage_codec.dart';
import 'package:piko/core/platform/native_browser_bridge.dart';

String _jwt(String sub, {String aal = 'aal1', int exp = 2000000000}) {
  final header = base64Url.encode(utf8.encode('{"alg":"HS256"}'));
  final payload = base64Url.encode(
    utf8.encode(
      jsonEncode(<String, dynamic>{'sub': sub, 'aal': aal, 'exp': exp}),
    ),
  );
  return '$header.$payload.sig';
}

String _encodedSession({
  required String userId,
  required DateTime expiresAt,
  String aal = 'aal1',
  int verifiedFactorCount = 0,
}) {
  final raw = jsonEncode(<String, dynamic>{
    'access_token': _jwt(userId, aal: aal),
    'refresh_token': 'ref-$userId-$aal',
    'expires_at': expiresAt.toUtc().millisecondsSinceEpoch ~/ 1000,
    'user': <String, dynamic>{
      'id': userId,
      if (verifiedFactorCount > 0)
        'factors': List<Map<String, String>>.generate(
          verifiedFactorCount,
          (_) => const <String, String>{'status': 'verified'},
        ),
    },
  });
  return YapperStorageCodec.encodeObfuscated(raw);
}

Future<void> _sendNativeCallback(
  MethodChannel channel,
  String method, [
  Object? arguments,
]) async {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final encoded = const StandardMethodCodec().encodeMethodCall(
    MethodCall(method, arguments),
  );
  await messenger.handlePlatformMessage(channel.name, encoded, (_) {});
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = DateTime.utc(2026, 12, 29, 12, 0);
  const channel = MethodChannel('dev.piko/native_browser_test');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('opens http and https URLs with the system browser', () async {
    final openedUris = <Uri>[];
    final bridge = NativeBrowserBridge(
      channel: channel,
      externalUrlLauncher: (uri) async {
        openedUris.add(uri);
        return true;
      },
    );

    expect(await bridge.openExternalUrl('https://www.yapin.gg/help'), isTrue);
    expect(await bridge.openExternalUrl('http://127.0.0.1:8080'), isTrue);
    expect(openedUris.map((uri) => uri.host), <String>[
      'www.yapin.gg',
      '127.0.0.1',
    ]);
  });

  test('rejects non-http URLs', () async {
    final bridge = NativeBrowserBridge(
      channel: channel,
      externalUrlLauncher: (_) async => true,
    );

    expect(await bridge.openExternalUrl('javascript:alert(1)'), isFalse);
    expect(await bridge.openExternalUrl('not a URL'), isFalse);
  });

  test(
    'Linux sign-in uses the alternate origin and accepts its session',
    () async {
      MethodCall? openCall;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'openAuthWindow') openCall = call;
            return call.method == 'openAuthWindow' ? true : null;
          });

      final bridge = NativeBrowserBridge(channel: channel, isLinux: true);
      final future = bridge.signInWithAuthWindow(clock: () => now);
      await pumpEventQueue();
      expect(
        (openCall!.arguments as Map)['url'],
        'https://www.yapper.website/?auth=in',
      );

      await _sendNativeCallback(channel, 'onStorageSnapshot', <String, dynamic>{
        'obf': _encodedSession(
          userId: 'linux-user',
          expiresAt: now.add(const Duration(hours: 1)),
        ),
        'origin': 'https://www.yapper.website',
      });
      expect((await future)?.user.id, 'linux-user');
    },
  );

  test(
    'captures session from direct map payload with allowed origin',
    () async {
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call.method);
            return call.method == 'openAuthWindow' ? true : null;
          });

      final bridge = NativeBrowserBridge(channel: channel);
      final future = bridge.signInWithAuthWindow(clock: () => now);
      await pumpEventQueue();

      final obf = _encodedSession(
        userId: 'u-map',
        expiresAt: now.add(const Duration(hours: 1)),
      );
      await _sendNativeCallback(channel, 'onStorageSnapshot', <String, dynamic>{
        'obf': obf,
        'origin': 'https://www.yapin.gg',
      });

      final session = await future;
      expect(session?.user.id, 'u-map');
      expect(calls, <String>['openAuthWindow', 'closeAuthWindow']);
    },
  );

  test('captures session from json payload (macOS/Linux)', () async {
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return call.method == 'openAuthWindow' ? true : null;
        });

    final bridge = NativeBrowserBridge(channel: channel);
    final future = bridge.signInWithAuthWindow(clock: () => now);
    await pumpEventQueue();

    final obf = _encodedSession(
      userId: 'u-json',
      expiresAt: now.add(const Duration(hours: 1)),
    );
    await _sendNativeCallback(channel, 'onStorageSnapshot', <String, dynamic>{
      'json': jsonEncode(<String, dynamic>{
        'obf': obf,
        'raw': '',
        'origin': 'https://yapin.gg',
      }),
    });

    final session = await future;
    expect(session?.user.id, 'u-json');
    expect(calls, <String>['openAuthWindow', 'closeAuthWindow']);
  });

  test(
    'captures session from double-encoded json payload (Windows WebView2)',
    () async {
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call.method);
            return call.method == 'openAuthWindow' ? true : null;
          });

      final bridge = NativeBrowserBridge(channel: channel);
      final future = bridge.signInWithAuthWindow(clock: () => now);
      await pumpEventQueue();

      final obf = _encodedSession(
        userId: 'u-win',
        expiresAt: now.add(const Duration(hours: 1)),
      );
      final inner = jsonEncode(<String, dynamic>{
        'obf': obf,
        'raw': '',
        'origin': 'https://www.yapper.website',
      });
      await _sendNativeCallback(channel, 'onStorageSnapshot', <String, dynamic>{
        'json': jsonEncode(inner),
      });

      final session = await future;
      expect(session?.user.id, 'u-win');
      expect(calls, <String>['openAuthWindow', 'closeAuthWindow']);
    },
  );

  test('ignores snapshots from disallowed origins', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          return call.method == 'openAuthWindow' ? true : null;
        });

    final bridge = NativeBrowserBridge(channel: channel);
    final future = bridge.signInWithAuthWindow(clock: () => now);
    await pumpEventQueue();

    final badObf = _encodedSession(
      userId: 'u-evil',
      expiresAt: now.add(const Duration(hours: 1)),
    );
    await _sendNativeCallback(channel, 'onStorageSnapshot', <String, dynamic>{
      'obf': badObf,
      'origin': 'https://evil.example.com',
    });

    final goodObf = _encodedSession(
      userId: 'u-good',
      expiresAt: now.add(const Duration(hours: 1)),
    );
    await _sendNativeCallback(channel, 'onStorageSnapshot', <String, dynamic>{
      'obf': goodObf,
      'origin': 'https://www.yapin.gg',
    });

    final session = await future;
    expect(session?.user.id, 'u-good');
  });

  test(
    'waits for aal2 before closing auth window when MFA is required',
    () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return call.method == 'openAuthWindow' ? true : null;
          });

      final bridge = NativeBrowserBridge(channel: channel);
      final future = bridge.signInWithAuthWindow(clock: () => now);
      await pumpEventQueue();

      var completed = false;
      unawaited(future.then((_) => completed = true));

      final aal1Obf = _encodedSession(
        userId: 'u-mfa',
        aal: 'aal1',
        verifiedFactorCount: 1,
        expiresAt: now.add(const Duration(hours: 1)),
      );
      await _sendNativeCallback(channel, 'onStorageSnapshot', <String, dynamic>{
        'obf': aal1Obf,
        'origin': 'https://www.yapin.gg',
      });
      await pumpEventQueue();

      expect(completed, isFalse);
      expect(calls.any((call) => call.method == 'setAuthWindowTitle'), isTrue);
      expect(calls.any((call) => call.method == 'closeAuthWindow'), isFalse);

      final aal2Obf = _encodedSession(
        userId: 'u-mfa',
        aal: 'aal2',
        verifiedFactorCount: 1,
        expiresAt: now.add(const Duration(hours: 1)),
      );
      await _sendNativeCallback(channel, 'onStorageSnapshot', <String, dynamic>{
        'obf': aal2Obf,
        'origin': 'https://www.yapin.gg',
      });

      final session = await future;
      expect(session?.user.id, 'u-mfa');
      expect(session?.requiresMfaAal2, isFalse);
      expect(calls.last.method, 'closeAuthWindow');
    },
  );

  test(
    'resolves null when window closes or closeAuthWindow is called',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            return call.method == 'openAuthWindow' ? true : null;
          });

      final bridge = NativeBrowserBridge(channel: channel);
      final first = bridge.signInWithAuthWindow(clock: () => now);
      await pumpEventQueue();
      await _sendNativeCallback(channel, 'onAuthWindowClosed');
      expect(await first, isNull);

      final second = bridge.signInWithAuthWindow(clock: () => now);
      await pumpEventQueue();
      await bridge.closeAuthWindow();
      expect(await second, isNull);
    },
  );

  test('throws AuthWindowException on MissingPluginException, PlatformException, and onAuthError', () async {
    final missingBridge = NativeBrowserBridge(channel: channel);
    await expectLater(
      missingBridge.signInWithAuthWindow(clock: () => now),
      throwsA(
        isA<AuthWindowException>().having(
          (e) => e.code,
          'code',
          'webview_unavailable',
        ),
      ),
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'openAuthWindow') {
            throw PlatformException(
              code: 'webview_unavailable',
              message: 'WebView2 missing',
            );
          }
          return null;
        });
    final platformBridge = NativeBrowserBridge(channel: channel);
    await expectLater(
      platformBridge.signInWithAuthWindow(clock: () => now),
      throwsA(
        isA<AuthWindowException>()
            .having((e) => e.code, 'code', 'webview_unavailable')
            .having((e) => e.message, 'message', 'WebView2 missing'),
      ),
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          return call.method == 'openAuthWindow' ? true : null;
        });
    final errorBridge = NativeBrowserBridge(channel: channel);
    final pending = errorBridge.signInWithAuthWindow(clock: () => now);
    await pumpEventQueue();
    final expectation = expectLater(
      pending,
      throwsA(
        isA<AuthWindowException>().having(
          (e) => e.message,
          'message',
          'WebView crashed',
        ),
      ),
    );
    await _sendNativeCallback(channel, 'onAuthError', <String, dynamic>{
      'message': 'WebView crashed',
    });
    await expectation;
  });
}
