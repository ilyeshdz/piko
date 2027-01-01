import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/config/yapin_endpoints.dart';
import 'package:piko/core/network/yapin_http_client.dart';
import 'package:piko/core/network/yapin_voice_api.dart';

class _QueueAdapter implements HttpClientAdapter {
  _QueueAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions opts) handler;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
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

void main() {
  group('YapinVoiceApi', () {
    test('requests an authenticated encrypted room ticket', () async {
      final adapter = _QueueAdapter(
        (_) async => _json(200, <String, dynamic>{
          'url': 'wss://lk.yapper.website',
          'token': 'test-room-token',
          'e2ee': true,
          'voiceMuted': true,
          'fallback': true,
          'stage': 'listener',
        }),
      );
      final http = YapinHttpClient(
        dio: Dio(BaseOptions(validateStatus: (_) => true))
          ..httpClientAdapter = adapter,
        getAccessToken: () => 'test-session-token',
        refreshAccessToken: () async => null,
      );
      addTearDown(http.dispose);

      final ticket = await YapinVoiceApi(http).requestTicket(
        'voice-channel',
        fast: true,
        lostServer: Uri.parse('wss://lk2.yapper.website'),
      );

      final request = adapter.requests.single;
      expect(request.uri.path, '/api/livekit-token');
      expect(request.method, 'POST');
      expect(request.headers['Authorization'], 'Bearer test-session-token');
      expect(request.data, <String, dynamic>{
        'channelId': 'voice-channel',
        'e2ee': true,
        'fast': true,
        'lost': 'wss://lk2.yapper.website',
      });
      expect(ticket.url, Uri.parse('wss://lk.yapper.website'));
      expect(ticket.token, 'test-room-token');
      expect(ticket.encrypted, isTrue);
      expect(ticket.serverMuted, isTrue);
      expect(ticket.usesCloudflare, isFalse);
      expect(ticket.isFallback, isTrue);
      expect(ticket.stage, 'listener');
    });

    test('rejects a ticket that uses an insecure signaling URL', () async {
      final adapter = _QueueAdapter(
        (_) async => _json(200, <String, dynamic>{
          'url': 'ws://lk.yapper.website',
          'token': 'test-room-token',
        }),
      );
      final http = YapinHttpClient(
        dio: Dio(BaseOptions(validateStatus: (_) => true))
          ..httpClientAdapter = adapter,
        getAccessToken: () => 'test-session-token',
        refreshAccessToken: () async => null,
      );
      addTearDown(http.dispose);

      await expectLater(
        YapinVoiceApi(http).requestTicket('voice-channel'),
        throwsA(isA<YapinApiException>()),
      );
    });
  });

  group('YapinHttpClient', () {
    test('falls back from Hetzner API to Supabase on 503', () async {
      final adapter = _QueueAdapter((opts) async {
        if (opts.path.startsWith(YapinEndpoints.hetznerApiUrl)) {
          return _json(503, <String, dynamic>{'message': 'upstream down'});
        }
        return _json(200, <String, dynamic>{'ok': true});
      });
      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = adapter;

      final client = YapinHttpClient(
        dio: dio,
        getAccessToken: () => 'tok-1',
        refreshAccessToken: () async => null,
      );

      final result = await client.rpc('bootstrap_v5');
      expect(result, <String, dynamic>{'ok': true});
      expect(adapter.requests, hasLength(2));
      expect(
        adapter.requests[0].path,
        startsWith(YapinEndpoints.hetznerApiUrl),
      );
      expect(adapter.requests[1].path, startsWith(YapinEndpoints.supabaseUrl));
    });

    test('falls back from Hetzner API to Supabase on DioException', () async {
      final adapter = _QueueAdapter((opts) async {
        if (opts.path.startsWith(YapinEndpoints.hetznerApiUrl)) {
          throw DioException(requestOptions: opts, message: 'conn reset');
        }
        return _json(200, <String, dynamic>{'fallback': true});
      });
      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = adapter;

      final client = YapinHttpClient(
        dio: dio,
        getAccessToken: () => 'tok-1',
        refreshAccessToken: () async => null,
      );

      final result = await client.rpc('bootstrap');
      expect(result, <String, dynamic>{'fallback': true});
      expect(adapter.requests, hasLength(2));
    });

    test('refreshes JWT once on 401 jwt expired and retries', () async {
      var token = 'expired-token';
      var refreshCalls = 0;
      final adapter = _QueueAdapter((opts) async {
        if (opts.headers['Authorization'] == 'Bearer expired-token') {
          return _json(401, <String, dynamic>{'message': 'JWT expired'});
        }
        return _json(200, <Map<String, dynamic>>[
          <String, dynamic>{'id': 'm-1'},
        ]);
      });
      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = adapter;

      final client = YapinHttpClient(
        dio: dio,
        useHetznerProxy: false,
        getAccessToken: () => token,
        refreshAccessToken: () async {
          refreshCalls++;
          token = 'fresh-token';
          return token;
        },
      );

      final data = await client.restGet('messages');
      expect(refreshCalls, 1);
      expect(data, isA<List<dynamic>>());
      expect(
        adapter.requests[1].headers['Authorization'],
        'Bearer fresh-token',
      );
    });

    test('triggers onMfaRequired on 403 aal2 error', () async {
      var mfaTriggered = false;
      final adapter = _QueueAdapter(
        (_) async => _json(403, <String, dynamic>{
          'message': 'Finish signing in with your 2FA code',
        }),
      );
      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = adapter;

      final client = YapinHttpClient(
        dio: dio,
        useHetznerProxy: false,
        getAccessToken: () => 'tok',
        refreshAccessToken: () async => null,
        onMfaRequired: () => mfaTriggered = true,
      );

      await expectLater(
        client.rpc('bootstrap'),
        throwsA(
          isA<YapinApiException>().having((e) => e.requiresMfa, 'mfa', isTrue),
        ),
      );
      expect(mfaTriggered, isTrue);
    });

    test(
      'executeWithLinkCheck calls /api/links/check and retries once',
      () async {
        var attempts = 0;
        final adapter = _QueueAdapter((opts) async {
          if (opts.path.endsWith('/api/links/check')) {
            return _json(200, <String, dynamic>{'ok': true});
          }
          return _json(200, <String, dynamic>{});
        });
        final dio = Dio(BaseOptions(validateStatus: (_) => true))
          ..httpClientAdapter = adapter;

        final client = YapinHttpClient(
          dio: dio,
          getAccessToken: () => 'tok',
          refreshAccessToken: () async => null,
        );

        final out = await client.executeWithLinkCheck(
          'ch-1',
          'check https://example.com',
          () async {
            attempts++;
            if (attempts == 1) {
              throw const YapinApiException(
                'Link check required',
                hint: 'link_check',
              );
            }
            return 'sent-ok';
          },
        );

        expect(out, 'sent-ok');
        expect(attempts, 2);
        expect(adapter.requests.single.path, contains('/api/links/check'));
      },
    );

    test('executeWithLinkCheck throws link_blocked when rejected', () async {
      final adapter = _QueueAdapter(
        (_) async => _json(200, <String, dynamic>{
          'ok': false,
          'error': 'Scam link refused.',
        }),
      );
      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = adapter;

      final client = YapinHttpClient(
        dio: dio,
        getAccessToken: () => 'tok',
        refreshAccessToken: () async => null,
      );

      await expectLater(
        client.executeWithLinkCheck(
          'ch-1',
          'bad link',
          () => Future<String>.error(
            const YapinApiException('blocked', hint: 'link_check'),
          ),
        ),
        throwsA(
          isA<YapinApiException>()
              .having((e) => e.code, 'code', 'link_blocked')
              .having((e) => e.message, 'message', 'Scam link refused.'),
        ),
      );
    });
  });
}
