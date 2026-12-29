import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/network/yapin_http_client.dart';
import 'package:piko/core/realtime/yapin_realtime_client.dart';
import 'package:piko/core/repositories/workspace_repository.dart';

class Adapter implements HttpClientAdapter {
  final calls = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    return ResponseBody.fromString(
      jsonEncode(null),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test(
    'nickname changes use the official RPC including empty nickname',
    () async {
      final adapter = Adapter();
      final repo = LiveYapinRepository(
        httpClient: YapinHttpClient(
          dio: Dio()..httpClientAdapter = adapter,
          getAccessToken: () => 'token',
          refreshAccessToken: () async => null,
          useHetznerProxy: false,
        ),
        realtimeClient: YapinRealtimeClient(),
        currentUserId: 'u1',
      );
      addTearDown(repo.dispose);
      await repo.setMemberNickname('s1', 'u1', '  New name  ');
      await repo.setMemberNickname('s1', 'u1', '  ');
      expect(
        adapter.calls.map((call) => call.path),
        everyElement(endsWith('/rpc/set_nickname')),
      );
      expect(adapter.calls.first.data, {
        'sid': 's1',
        'target': 'u1',
        'nick': 'New name',
      });
      expect(adapter.calls.last.data, {
        'sid': 's1',
        'target': 'u1',
        'nick': '',
      });
    },
  );
}
