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
    final row = {
      'id': 'e1',
      'server_id': 's1',
      'title': 'Game night',
      'starts_at': '2027-01-02T18:00:00Z',
    };
    final result = options.path.endsWith('server_events_list')
        ? [row]
        : options.path.endsWith('event_save')
        ? row
        : null;
    return ResponseBody.fromString(
      jsonEncode(result),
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
  const data = <String, dynamic>{
    'title': 'Game night',
    'starts_at': '2027-01-02T18:00:00Z',
    'location': 'Online',
  };
  test('live events use the observed RPC names and payloads', () async {
    final adapter = Adapter();
    final dio = Dio()..httpClientAdapter = adapter;
    final repo = LiveYapinRepository(
      httpClient: YapinHttpClient(
        dio: dio,
        getAccessToken: () => 'token',
        refreshAccessToken: () async => null,
        useHetznerProxy: false,
      ),
      realtimeClient: YapinRealtimeClient(),
      currentUserId: 'u',
    );
    addTearDown(repo.dispose);
    expect((await repo.fetchServerEvents('s1')).single.title, 'Game night');
    expect((await repo.saveServerEvent('s1', null, data)).id, 'e1');
    await repo.setEventInterest('e1', true);
    await repo.performEventAction('e1', 'cancel');
    expect(adapter.calls.map((c) => c.path.split('/').last), [
      'server_events_list',
      'event_save',
      'event_interest_set',
      'event_action',
    ]);
    expect(adapter.calls[1].data, {'sid': 's1', 'eid': null, 'p': data});
    expect(adapter.calls[2].data, {'eid': 'e1', 'want': true});
    expect(adapter.calls[3].data, {'eid': 'e1', 'what': 'cancel'});
  });
  test('demo persists event changes, interest and cancellation', () async {
    final repo = DemoWorkspaceRepository(simulateReplies: false);
    addTearDown(repo.dispose);
    final event = await repo.saveServerEvent('s1', null, data);
    await repo.setEventInterest(event.id, true);
    final interested = (await repo.fetchServerEvents('s1')).single;
    expect(interested.interested, isTrue);
    expect(interested.interestedCount, 1);
    await repo.performEventAction(event.id, 'cancel');
    expect(await repo.fetchServerEvents('s1'), isEmpty);
  });
}
