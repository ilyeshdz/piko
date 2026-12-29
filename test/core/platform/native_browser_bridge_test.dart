import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/auth/yapper_storage_codec.dart';
import 'package:piko/core/platform/native_browser_bridge.dart';

String _jwt({required String sub, String aal = 'aal1', int exp = 2000000000}) {
  final h = base64Url.encode(utf8.encode('{"alg":"HS256"}'));
  final p = base64Url.encode(
    utf8.encode(jsonEncode(<String, dynamic>{'sub': sub, 'aal': aal, 'exp': exp})),
  );
  return '$h.$p.sig';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(NativeBrowserBridge.channelName);
  late List<MethodCall> calls;

  setUp(() {
    calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      if (call.method == 'openAuthWindow') return true;
      if (call.method == 'openExternalUrl') return true;
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> emitNative(String method, Object? args) async {
    final codec = const StandardMethodCodec();
    final data = codec.encodeMethodCall(MethodCall(method, args));
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      NativeBrowserBridge.channelName,
      data,
      (_) {},
    );
  }

  test('captures obfuscated yp:1n00fw session and closes native window', () async {
    final bridge = NativeBrowserBridge(channel: channel);
    final future = bridge.signInWithAuthWindow();
    await Future<void>.delayed(Duration.zero);

    final raw = jsonEncode(<String, dynamic>{
      'access_token': _jwt(sub: 'u-native'),
      'refresh_token': 'ref-native',
      'expires_at': 2000000000,
      'user': <String, dynamic>{'id': 'u-native', 'email': 'u@yapin.gg'},
    });
    final obf = YapperStorageCodec.encodeObfuscated(raw);

    await emitNative('onStorageSnapshot', <String, dynamic>{'obf': obf});

    final session = await future;
    expect(session, isNotNull);
    expect(session!.user.id, 'u-native');
    expect(calls.map((c) => c.method).toList(), <String>[
      'openAuthWindow',
      'closeAuthWindow',
    ]);
  });

  test('updates title and waits for aal2 when user has verified MFA', () async {
    final bridge = NativeBrowserBridge(channel: channel);
    final future = bridge.signInWithAuthWindow();
    await Future<void>.delayed(Duration.zero);

    final aal1 = jsonEncode(<String, dynamic>{
      'access_token': _jwt(sub: 'u-mfa', aal: 'aal1'),
      'refresh_token': 'ref-1',
      'expires_at': 2000000000,
      'user': <String, dynamic>{
        'id': 'u-mfa',
        'factors': <Map<String, String>>[
          <String, String>{'status': 'verified'},
        ],
      },
    });
    await emitNative('onStorageSnapshot', <String, dynamic>{'raw': aal1});
    expect(
      calls.any((c) => c.method == 'setAuthWindowTitle'),
      isTrue,
    );

    final aal2 = jsonEncode(<String, dynamic>{
      'access_token': _jwt(sub: 'u-mfa', aal: 'aal2'),
      'refresh_token': 'ref-2',
      'expires_at': 2000000000,
      'user': <String, dynamic>{
        'id': 'u-mfa',
        'factors': <Map<String, String>>[
          <String, String>{'status': 'verified'},
        ],
      },
    });
    await emitNative('onStorageSnapshot', <String, dynamic>{'raw': aal2});

    final session = await future;
    expect(session, isNotNull);
    expect(session!.requiresMfaAal2, isFalse);
    expect(session.refreshToken, 'ref-2');
  });

  test('returns null when user closes auth window manually', () async {
    final bridge = NativeBrowserBridge(channel: channel);
    final future = bridge.signInWithAuthWindow();
    await Future<void>.delayed(Duration.zero);

    await emitNative('onAuthWindowClosed', null);
    expect(await future, isNull);
  });

  test('openExternalUrl forwards URL to native handler', () async {
    final bridge = NativeBrowserBridge(channel: channel);
    final opened = await bridge.openExternalUrl('https://www.yapin.gg/?auth=in');
    expect(opened, isTrue);
    expect(calls.single.method, 'openExternalUrl');
    expect(
      (calls.single.arguments as Map)['url'],
      'https://www.yapin.gg/?auth=in',
    );
  });

  test('handles MissingPluginException gracefully on unsupported platforms', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    final bridge = NativeBrowserBridge(channel: channel);

    expect(await bridge.signInWithAuthWindow(), isNull);
    expect(await bridge.openExternalUrl('https://www.yapin.gg'), isFalse);
  });
}
