import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/auth/session_models.dart';
import 'package:piko/core/auth/yapin_auth_client.dart';

typedef _Handler = ResponseBody Function(RequestOptions options);

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this.handler);

  final _Handler handler;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(int status, Object body) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

String _jwt(String sub, {int exp = 2000000000}) {
  final h = base64Url.encode(utf8.encode('{"alg":"HS256"}'));
  final p = base64Url.encode(
    utf8.encode(jsonEncode(<String, dynamic>{'sub': sub, 'exp': exp})),
  );
  return '$h.$p.sig';
}

void main() {
  group('YapinAuthClient', () {
    test('signInWithEmail posts GoTrue password grant with captcha', () async {
      final adapter = _MockAdapter((opts) {
        return _json(200, <String, dynamic>{
          'access_token': _jwt('u-email'),
          'refresh_token': 'ref-email',
          'expires_in': 3600,
          'user': <String, dynamic>{'id': 'u-email', 'email': 'a@b.com'},
        });
      });
      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = adapter;
      final client = YapinAuthClient(dio: dio);

      final session = await client.signInWithEmail(
        email: '  A@B.COM ',
        password: 'secret',
        captchaToken: 'tok-123',
      );

      expect(session.user.id, 'u-email');
      expect(adapter.requests, hasLength(1));
      final req = adapter.requests.single;
      expect(req.path, contains('/auth/v1/token?grant_type=password'));
      final body = req.data as Map<String, dynamic>;
      expect(body['email'], 'a@b.com');
      expect(
        (body['gotrue_meta_security'] as Map<String, dynamic>)['captcha_token'],
        'tok-123',
      );
    });

    test(
      'signInWithUsername calls /api/login then fetches /auth/v1/user',
      () async {
        final adapter = _MockAdapter((opts) {
          if (opts.path.endsWith('/api/login')) {
            return _json(200, <String, dynamic>{
              'access_token': _jwt('u-name'),
              'refresh_token': 'ref-name',
            });
          }
          if (opts.path.endsWith('/auth/v1/user')) {
            return _json(200, <String, dynamic>{
              'id': 'u-name',
              'email': 'name@yapin.gg',
            });
          }
          return _json(404, <String, dynamic>{'error': 'not found'});
        });
        final dio = Dio(BaseOptions(validateStatus: (_) => true))
          ..httpClientAdapter = adapter;
        final client = YapinAuthClient(dio: dio);

        final session = await client.signInWithUsername(
          username: 'alex',
          password: 'pw',
        );

        expect(session.user.id, 'u-name');
        expect(session.refreshToken, 'ref-name');
        expect(adapter.requests, hasLength(2));
        expect(adapter.requests[0].path, contains('/api/login'));
        expect(
          adapter.requests[1].headers['Authorization'],
          'Bearer ${session.accessToken}',
        );
      },
    );

    test('detects captcha-required error on 400 response', () async {
      final adapter = _MockAdapter(
        (_) => _json(400, <String, dynamic>{
          'error_code': 'captcha_failed',
          'msg': 'captcha protection: request disallowed',
        }),
      );
      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = adapter;
      final client = YapinAuthClient(dio: dio);

      await expectLater(
        client.signInWithEmail(email: 'a@b.com', password: 'pw'),
        throwsA(
          isA<YapinAuthException>()
              .having((e) => e.requiresCaptcha, 'requiresCaptcha', isTrue)
              .having((e) => e.statusCode, 'statusCode', 400),
        ),
      );
    });

    test('maps 429 rate limit to friendly message', () async {
      final adapter = _MockAdapter(
        (_) => _json(429, <String, dynamic>{'error': 'rate limit'}),
      );
      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = adapter;
      final client = YapinAuthClient(dio: dio);

      await expectLater(
        client.refreshSession('old-ref'),
        throwsA(
          isA<YapinAuthException>()
              .having((e) => e.statusCode, 'statusCode', 429)
              .having((e) => e.message, 'message', contains('Too many')),
        ),
      );
    });

    test('signOut swallows DioException cleanly', () async {
      final adapter = _MockAdapter((_) => throw StateError('boom'));
      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = adapter;
      final client = YapinAuthClient(dio: dio);

      // Should throw YapinAuthException only on non-signOut calls; wrap via DioException test.
      final dioErrAdapter = _ThrowingDioAdapter();
      final dio2 = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = dioErrAdapter;
      final client2 = YapinAuthClient(dio: dio2);
      await client2.signOut('tok');
      expect(client, isNotNull);
    });
  });
}

class _ThrowingDioAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    throw DioException(requestOptions: options, message: 'offline');
  }

  @override
  void close({bool force = false}) {}
}
