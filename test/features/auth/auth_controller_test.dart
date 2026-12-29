import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/auth/session_models.dart';
import 'package:piko/core/auth/session_storage.dart';
import 'package:piko/core/auth/yapin_auth_client.dart';
import 'package:piko/core/auth/yapper_storage_codec.dart';
import 'package:piko/core/cache/piko_cache_store.dart';
import 'package:piko/core/models/profile.dart';
import 'package:piko/core/platform/native_browser_bridge.dart';
import 'package:piko/features/auth/auth_controller.dart';

String _jwt(String sub, {String aal = 'aal1', int exp = 2000000000}) {
  final h = base64Url.encode(utf8.encode('{"alg":"HS256"}'));
  final p = base64Url.encode(
    utf8.encode(
      jsonEncode(<String, dynamic>{'sub': sub, 'aal': aal, 'exp': exp}),
    ),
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
  ) async => handler(options);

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

  test(
    'refreshes expiring saved session and clears storage on failure',
    () async {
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
            'expires_at':
                (now.add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
                1000),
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
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.authenticated,
      );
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

      await failingContainer
          .read(authControllerProvider.notifier)
          .restoreSession();
      expect(
        failingContainer.read(authControllerProvider).status,
        AuthStatus.unauthenticated,
      );
      expect(await failingStorage.readSession(), isNull);
    },
  );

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

    await container
        .read(authControllerProvider.notifier)
        .acceptSession(mfaSession);
    expect(
      container.read(authControllerProvider).status,
      AuthStatus.mfaRequired,
    );
    expect(container.read(authControllerProvider).isSignedIn, isFalse);
  });

  test(
    'imports obfuscated yp:1n00fw string and supports demo & sign-out',
    () async {
      final storage = InMemorySessionStorage();
      final cache = PikoCacheStore.inMemory();
      await cache.putProfiles(const <YapinProfile>[
        YapinProfile(id: 'u-prev', username: 'prev'),
      ]);
      final container = ProviderContainer(
        overrides: [
          sessionStorageProvider.overrideWithValue(storage),
          pikoCacheStoreProvider.overrideWithValue(cache),
          authClockProvider.overrideWithValue(() => now),
        ],
      );
      addTearDown(container.dispose);

      final rawJson = jsonEncode(<String, dynamic>{
        'access_token': _jwt('u-import'),
        'refresh_token': 'ref-import',
        'expires_at':
            (now.add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000),
        'user': <String, dynamic>{'id': 'u-import'},
      });
      final encoded = YapperStorageCodec.encodeObfuscated(rawJson);

      await container
          .read(authControllerProvider.notifier)
          .importRawSessionInput(encoded);
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.authenticated,
      );
      expect(
        container.read(authControllerProvider).session?.user.id,
        'u-import',
      );

      await container.read(authControllerProvider.notifier).signOut();
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.unauthenticated,
      );
      expect(await storage.readSession(), isNull);
      expect((await cache.getStats()).profileCount, 0);

      container.read(authControllerProvider.notifier).enterDemoMode();
      expect(container.read(authControllerProvider).status, AuthStatus.demo);
      expect(container.read(authControllerProvider).isSignedIn, isTrue);
    },
  );

  test('signInWithWebView persists valid session and authenticates', () async {
    final session = YapinSession(
      accessToken: _jwt('u-webview'),
      refreshToken: 'ref-webview',
      expiresAt: now.add(const Duration(hours: 1)),
      user: const YapinUser(id: 'u-webview', email: 'wv@yapin.gg'),
    );
    final storage = InMemorySessionStorage();
    final bridge = _FakeBrowserBridge(result: session);
    final container = ProviderContainer(
      overrides: [
        sessionStorageProvider.overrideWithValue(storage),
        nativeBrowserBridgeProvider.overrideWithValue(bridge),
        authClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);

    await container.read(authControllerProvider.notifier).signInWithWebView();

    final state = container.read(authControllerProvider);
    expect(state.status, AuthStatus.authenticated);
    expect(state.session?.user.id, 'u-webview');
    expect((await storage.readSession())?.user.id, 'u-webview');
  });

  test('signInWithWebView returns cleanly without error on cancel', () async {
    final storage = InMemorySessionStorage();
    final bridge = _FakeBrowserBridge(result: null);
    final container = ProviderContainer(
      overrides: [
        sessionStorageProvider.overrideWithValue(storage),
        nativeBrowserBridgeProvider.overrideWithValue(bridge),
        authClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);

    await container.read(authControllerProvider.notifier).signInWithWebView();

    final state = container.read(authControllerProvider);
    expect(state.status, AuthStatus.unauthenticated);
    expect(state.errorMessage, isNull);
  });

  test('signInWithWebView surfaces AuthWindowException message', () async {
    final storage = InMemorySessionStorage();
    final bridge = _FakeBrowserBridge(
      error: const AuthWindowException(
        'WebView2 is required.',
        code: 'webview_unavailable',
      ),
    );
    final container = ProviderContainer(
      overrides: [
        sessionStorageProvider.overrideWithValue(storage),
        nativeBrowserBridgeProvider.overrideWithValue(bridge),
        authClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);

    await container.read(authControllerProvider.notifier).signInWithWebView();

    final state = container.read(authControllerProvider);
    expect(state.status, AuthStatus.unauthenticated);
    expect(state.errorMessage, 'WebView2 is required.');
  });

  test(
    'refreshActiveSession is single-flight across concurrent callers',
    () async {
      final session = YapinSession(
        accessToken: _jwt('u-1'),
        refreshToken: 'ref-initial',
        expiresAt: now.add(const Duration(hours: 1)),
        user: const YapinUser(id: 'u-1'),
      );
      final storage = InMemorySessionStorage(initialSession: session);
      var refreshCalls = 0;
      final gate = Completer<ResponseBody>();
      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = _AsyncAuthAdapter((_) {
          refreshCalls++;
          return gate.future;
        });
      addTearDown(dio.close);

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
      final ctrl = container.read(authControllerProvider.notifier);
      final f1 = ctrl.refreshActiveSession();
      final f2 = ctrl.refreshActiveSession();
      final f3 = ctrl.refreshActiveSession();

      gate.complete(
        _json(200, <String, dynamic>{
          'access_token': _jwt('u-1'),
          'refresh_token': 'ref-rotated',
          'expires_at':
              now.add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000,
          'user': <String, dynamic>{'id': 'u-1'},
        }),
      );

      final results = await Future.wait(<Future<String?>>[f1, f2, f3]);
      expect(refreshCalls, 1);
      expect(results.every((t) => t != null && t.isNotEmpty), isTrue);
      expect((await storage.readSession())?.refreshToken, 'ref-rotated');
    },
  );

  test(
    'network_error never wipes stored session on restore or refresh',
    () async {
      final expiring = YapinSession(
        accessToken: _jwt('u-1'),
        refreshToken: 'ref-keep',
        expiresAt: now.add(const Duration(seconds: 30)),
        user: const YapinUser(id: 'u-1'),
      );
      final storage = InMemorySessionStorage(initialSession: expiring);
      final offlineDio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = _AsyncAuthAdapter((options) async {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
            message: 'offline',
          );
        });
      addTearDown(offlineDio.close);

      final container = ProviderContainer(
        overrides: [
          sessionStorageProvider.overrideWithValue(storage),
          yapinAuthClientProvider.overrideWithValue(
            YapinAuthClient(dio: offlineDio, clock: () => now),
          ),
          authClockProvider.overrideWithValue(() => now),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authControllerProvider.notifier).restoreSession();
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.authenticated,
      );
      expect((await storage.readSession())?.refreshToken, 'ref-keep');

      final refreshed = await container
          .read(authControllerProvider.notifier)
          .refreshActiveSession();
      expect(refreshed, isNull);
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.authenticated,
      );
      expect((await storage.readSession())?.refreshToken, 'ref-keep');
    },
  );

  test(
    'cancelSignIn closes auth window and clears authenticating state',
    () async {
      final pending = Completer<YapinSession?>();
      final bridge = _FakeBrowserBridge(completer: pending);
      final container = ProviderContainer(
        overrides: [
          sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
          nativeBrowserBridgeProvider.overrideWithValue(bridge),
          authClockProvider.overrideWithValue(() => now),
        ],
      );
      addTearDown(container.dispose);

      final signInFuture = container
          .read(authControllerProvider.notifier)
          .signInWithWebView();
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.authenticating,
      );

      await container.read(authControllerProvider.notifier).cancelSignIn();
      await signInFuture;

      expect(bridge.closeCalls, 1);
      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.errorMessage, isNull);
    },
  );
}

class _AsyncAuthAdapter implements HttpClientAdapter {
  _AsyncAuthAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => handler(options);

  @override
  void close({bool force = false}) {}
}

class _FakeBrowserBridge extends NativeBrowserBridge {
  _FakeBrowserBridge({this.result, this.error, this.completer});

  final YapinSession? result;
  final Exception? error;
  final Completer<YapinSession?>? completer;
  int closeCalls = 0;

  @override
  Future<YapinSession?> signInWithAuthWindow({
    String url = 'https://www.yapin.gg/?auth=in',
    String title = "Sign in to Yapin' — Piko",
    DateTime Function()? clock,
  }) async {
    if (completer != null) return completer!.future;
    if (error != null) throw error!;
    return result;
  }

  @override
  Future<void> closeAuthWindow() async {
    closeCalls++;
    final pending = completer;
    if (pending != null && !pending.isCompleted) {
      pending.complete(null);
    }
  }
}
