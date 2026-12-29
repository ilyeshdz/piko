import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/core/network/yapin_http_client.dart';
import 'package:piko/core/realtime/yapin_realtime_client.dart';
import 'package:piko/core/repositories/workspace_repository.dart';

class _Adapter implements HttpClientAdapter {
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
  test('server profile mutations use the official RPC contracts', () async {
    final adapter = _Adapter();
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

    await repo.updateServerIdentity('s1', name: ' Piko ', iconPath: 'i.png');
    await repo.setServerDiscovery(
      's1',
      discoverable: false,
      description: 'Hello',
      tags: <String>['art'],
    );
    await repo.setServerLinks('s1', const <ServerLink>[
      ServerLink(label: 'Site', url: 'https://piko.app'),
    ]);
    await repo.setServerBanner(
      's1',
      bannerPath: 'b.png',
      x: 10,
      y: 20,
      zoom: 2,
    );
    await repo.setServerBanner('s1');
    await repo.setServerVerificationLevel('s1', 2);
    await repo.setServerJoinApply(
      's1',
      enabled: true,
      questions: <String>['Why?'],
    );

    String rpc(int i) => adapter.calls[i].path.split('/').last;
    expect(rpc(0), 'update_server');
    expect(adapter.calls[0].data, {
      'sid': 's1',
      'server_name': 'Piko',
      'server_icon': 'i.png',
    });
    expect(rpc(1), 'set_server_discovery');
    expect(adapter.calls[1].data, {
      'sid': 's1',
      'p_on': false,
      'p_description': 'Hello',
      'p_tags': ['art'],
    });
    expect(rpc(2), 'set_server_links');
    expect(adapter.calls[2].data, {
      'sid': 's1',
      'p_links': [
        {'label': 'Site', 'url': 'https://piko.app'},
      ],
    });
    expect(rpc(3), 'set_server_banner');
    expect(adapter.calls[3].data, {
      'sid': 's1',
      'p': 'b.png',
      'bx': 10.0,
      'by': 20.0,
      'bz': 2.0,
    });
    expect((adapter.calls[4].data as Map)['p'], isNull);
    expect(rpc(5), 'set_verification_level');
    expect(adapter.calls[5].data, {'sid': 's1', 'p_level': 2});
    expect(rpc(6), 'set_join_apply');
    expect(adapter.calls[6].data, {
      'sid': 's1',
      'p_on': true,
      'p_questions': ['Why?'],
    });
  });
}
