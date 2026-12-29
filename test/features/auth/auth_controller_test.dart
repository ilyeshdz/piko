import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/auth/session_models.dart';
import 'package:piko/core/auth/session_storage.dart';
import 'package:piko/core/auth/yapin_auth_client.dart';
import 'package:piko/core/auth/yapper_storage_codec.dart';
import 'package:piko/features/auth/auth_controller.dart';

String _jwt(String sub, {String aal = 'aal1', int exp = 2000000000}) {
  final h = base64Url.encode(utf8.encode('{"alg":"HS256"}'));
  final p = base64Url.encode(
    utf8.encode(jsonEncode(<String, dynamic>{'sub': sub, 'aal': aal, 'exp': exp})),
  );
  return '$h.$p.sig';
}

class _AuthAdapter implements HttpClientAdapter {
  _AuthAdapter(this.handler);

  final ResponseBody Function(RequestOptions) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(int status, Object body) => ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: const <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );

void main() {
  final now = DateTime.utc(2026, 12, 29, 12, 0);

  test('restores valid saved session automatically', () async {
    final saved = YapinSession(
      accessToken: _jwt('u-1'),
      refreshToken: 'ref-1',
      expiresAt: now.add(const Duration(hours: 1)),
      user: const YapinUser(id: 'u-1', email: 'a@b.com'),
    );
    final storage = InMemorySessionStorage(initialSession: saved);
    final container = ProviderContainer(
      overrides: [
        sessionStorageProvider.overrideWithValue(storage),
        authClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);

    container.read(authControllerProvider);
    await container.read(authControllerProvider.notifier).restoreSession();

    final state = container.read(authControllerProvider);
    expect(state.status, AuthStatus.authenticated);
    expect(state.session?.user.id, 'u-1');
    expect(state.deviceId, isNotNull);
  });

  test('refreshes expiring saved session and clears storage on failure', () async {
    final expiring = YapinSession(
      accessToken: _jwt('u-1'),
      refreshToken: 'ref-old',
      expiresAt: now.add(const Duration(seconds: 30)),
      user: const YapinUser(id: 'u-1'),
    );
    final storage = InMemorySessionStorage(initialSession: expiring);
    final dio = Dio(BaseOptions(validateStatus: (_) => true))
      ..httpClientAdapter = _AuthAdapter(
        (_) => _json(200, <String, dynamic>{
          'access_token': _jwt('u-1'),
          'refresh_token': 'ref-new',
          'expires_at': (now.add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000),
          'user': <String, dynamic>{'id': 'u-1'},
        }),
      );

    final container = ProviderContainer(
      overrides: [
        sessionStorageProvider.overrideWithValue(storage),
        yapinAuthClientProvider.overrideWithValue(
          YapinAuthClient(dio: dio, clock: () => now),
        ),
        authClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);

    await container.read(authControllerProvider.notifier).restoreSession();
    expect(container.read(authControllerProvider).status, AuthStatus.authenticated);
    expect((await storage.readSession())?.refreshToken, 'ref-new');

    // Now simulate failed refresh
    final failingStorage = InMemorySessionStorage(initialSession: expiring);
    final failingDio = Dio(BaseOptions(validateStatus: (_) => true))
      ..httpClientAdapter = _AuthAdapter(
        (_) => _json(401, <String, dynamic>{'msg': 'invalid refresh token'}),
      );
    final failingContainer = ProviderContainer(
      overrides: [
        sessionStorageProvider.overrideWithValue(failingStorage),
        yapinAuthClientProvider.overrideWithValue(
          YapinAuthClient(dio: failingDio, clock: () => now),
        ),
        authClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(failingContainer.dispose);

    await failingContainer.read(authControllerProvider.notifier).restoreSession();
    expect(
      failingContainer.read(authControllerProvider).status,
      AuthStatus.unauthenticated,
    );
    expect(await failingStorage.readSession(), isNull);
  });

  test('gates session with verified MFA factor lacking aal2', () async {
    final mfaSession = YapinSession(
      accessToken: _jwt('u-mfa', aal: 'aal1'),
      refreshToken: 'ref-mfa',
      expiresAt: now.add(const Duration(hours: 1)),
      user: const YapinUser(id: 'u-mfa', verifiedFactorCount: 1),
    );
    final storage = InMemorySessionStorage();
    final container = ProviderContainer(
      overrides: [
        sessionStorageProvider.overrideWithValue(storage),
        authClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);

    await container.read(authControllerProvider.notifier).acceptSession(mfaSession);
    expect(container.read(authControllerProvider).status, AuthStatus.mfaRequired);
    expect(container.read(authControllerProvider).isSignedIn, isFalse);
  });

  test('imports obfuscated yp:1n00fw string and supports demo & sign-out', () async {
    final storage = InMemorySessionStorage();
    final container = ProviderContainer(
      overrides: [
        sessionStorageProvider.overrideWithValue(storage),
        authClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);

    final rawJson = jsonEncode(<String, dynamic>{
      'access_token': _jwt('u-import'),
      'refresh_token': 'ref-import',
      'expires_at': (now.add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000),
      'user': <String, dynamic>{'id': 'u-import'},
    });
    final encoded = YapperStorageCodec.encodeObfuscated(rawJson);

    await container.read(authControllerProvider.notifier).importRawSessionInput(encoded);
    expect(container.read(authControllerProvider).status, AuthStatus.authenticated);
    expect(container.read(authControllerProvider).session?.user.id, 'u-import');

    await container.read(authControllerProvider.notifier).signOut();
    expect(container.read(authControllerProvider).status, AuthStatus.unauthenticated);
    expect(await storage.readSession(), isNull);

    container.read(authControllerProvider.notifier).enterDemoMode();
    expect(container.read(authControllerProvider).status, AuthStatus.demo);
    expect(container.read(authControllerProvider).isSignedIn, isTrue);
  });
}
