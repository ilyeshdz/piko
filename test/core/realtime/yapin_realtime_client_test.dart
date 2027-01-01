import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/realtime/realtime_models.dart';
import 'package:piko/core/realtime/yapin_realtime_client.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class _FakeWebSocketChannel implements WebSocketChannel {
  _FakeWebSocketChannel()
    : _incoming = StreamController<dynamic>.broadcast(),
      _outgoing = StreamController<dynamic>.broadcast();

  final StreamController<dynamic> _incoming;
  final StreamController<dynamic> _outgoing;
  final List<Map<String, dynamic>> sentJson = <Map<String, dynamic>>[];

  @override
  Stream<dynamic> get stream => _incoming.stream;

  @override
  WebSocketSink get sink => _FakeSink(_outgoing, sentJson);

  @override
  Future<void> get ready => Future<void>.value();

  @override
  int? closeCode;

  @override
  String? closeReason;

  @override
  String? get protocol => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  void pushServerJson(Map<String, dynamic> data) {
    _incoming.add(jsonEncode(data));
  }

  void pushServerBinary(Uint8List bytes) {
    _incoming.add(bytes);
  }

  Future<void> closeFromServer() async {
    await _incoming.close();
  }
}

class _FakeSink implements WebSocketSink {
  _FakeSink(this._controller, this._sentJson);

  final StreamController<dynamic> _controller;
  final List<Map<String, dynamic>> _sentJson;

  @override
  void add(dynamic data) {
    if (data is String) {
      _sentJson.add(Map<String, dynamic>.from(jsonDecode(data) as Map));
    }
    if (!_controller.isClosed) _controller.add(data);
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<dynamic> addStream(Stream<dynamic> stream) => Future<void>.value();

  @override
  Future<dynamic> close([int? closeCode, String? closeReason]) async {
    if (!_controller.isClosed) await _controller.close();
  }

  @override
  Future<dynamic> get done => _controller.done;
}

void main() {
  group('YapinRealtimeClient', () {
    test('publishes voice presence only after the server subscribes', () async {
      final fake = _FakeWebSocketChannel();
      final client = YapinRealtimeClient(connector: (_) => fake);
      addTearDown(client.dispose);

      await client.connect('test-token');
      client.setTopics(<String>{'server:s1'});
      fake.pushServerJson(<String, dynamic>{'type': 'auth', 'ok': true});
      await Future<void>.delayed(Duration.zero);
      expect(
        client.sendVoicePresence(serverId: 's1', channelId: 'c1'),
        isFalse,
      );

      fake.pushServerJson(<String, dynamic>{
        'type': 'subscribed',
        'ok': <String>['server:s1'],
      });
      await Future<void>.delayed(Duration.zero);
      expect(
        client.sendVoicePresence(
          serverId: 's1',
          channelId: 'c1',
          deafened: true,
          sharing: true,
        ),
        isTrue,
      );
      expect(fake.sentJson.last, <String, dynamic>{
        'type': 'voice',
        'server': 's1',
        'channel': 'c1',
        'muted': true,
        'deafened': true,
        'sharing': true,
      });

      expect(client.sendVoicePresence(serverId: 's1', channelId: null), isTrue);
      expect(fake.sentJson.last, <String, dynamic>{
        'type': 'voice',
        'server': 's1',
        'channel': null,
      });
    });

    test(
      'dispatches full voice rosters and duplicate-session events',
      () async {
        final fake = _FakeWebSocketChannel();
        final client = YapinRealtimeClient(connector: (_) => fake);
        addTearDown(client.dispose);
        final events = <RealtimeEvent>[];
        client.events.listen(events.add);
        await client.connect('test-token');
        for (final members in <List<Object>>[
          <Object>[
            <String, dynamic>{
              'channel_id': 'c1',
              'user_id': 'u1',
              'muted': true,
              'sharing': true,
            },
            <String, dynamic>{'channel_id': 'c2', 'user_id': 'u1'},
            <String, dynamic>{'user_id': 'invalid'},
          ],
          <Object>[],
        ]) {
          fake.pushServerJson(<String, dynamic>{
            'type': 'event',
            'event': 'voice',
            'payload': <String, dynamic>{'server_id': 's1', 'members': members},
          });
        }
        fake.pushServerJson(<String, dynamic>{'type': 'voice_elsewhere'});
        await Future<void>.delayed(Duration.zero);

        final rosters = events.whereType<RtVoiceRoster>().toList();
        expect(rosters, hasLength(2));
        expect(rosters.first.serverId, 's1');
        final member = rosters.first.members.single;
        expect(member.userId, 'u1');
        expect(member.channelId, 'c1');
        expect(member.muted, isTrue);
        expect(member.deafened, isFalse);
        expect(member.sharing, isTrue);
        expect(rosters.last.members, isEmpty);
        expect(events.last, isA<RtVoiceElsewhere>());
      },
    );

    test(
      'authenticates, syncs capabilities, and diffs topic subscriptions',
      () async {
        late _FakeWebSocketChannel fake;
        final client = YapinRealtimeClient(
          connector: (_) => fake = _FakeWebSocketChannel(),
        );
        final states = <RealtimeConnectionState>[];
        final events = <RealtimeEvent>[];
        client.connectionStates.listen(states.add);
        client.events.listen(events.add);

        await client.connect('jwt-1');
        expect(fake.sentJson.single, <String, dynamic>{
          'type': 'auth',
          'token': 'jwt-1',
        });

        client.setTopics(<String>{'all', 'server:s1', 'chan:c1'});
        fake.pushServerJson(<String, dynamic>{
          'type': 'auth',
          'ok': true,
          'caps': <String>['boot', 'read_batch'],
        });
        await Future<void>.delayed(Duration.zero);

        expect(client.state, RealtimeConnectionState.connected);
        expect(client.capabilities, <String>{'boot', 'read_batch'});
        final subFrame = fake.sentJson.last;
        expect(subFrame['type'], 'subscribe');
        expect((subFrame['topics'] as List).toSet(), <String>{
          'all',
          'server:s1',
          'chan:c1',
        });

        fake.pushServerJson(<String, dynamic>{
          'type': 'subscribed',
          'ok': <String>['all', 'server:s1', 'chan:c1'],
        });
        await Future<void>.delayed(Duration.zero);

        // Update topics -> minimal diff (unsub chan:c1, sub chan:c2)
        client.setTopics(<String>{'all', 'server:s1', 'chan:c2'});
        expect(
          fake.sentJson.any(
            (f) =>
                f['type'] == 'subscribe' &&
                (f['topics'] as List).contains('chan:c2'),
          ),
          isTrue,
        );
        expect(
          fake.sentJson.any(
            (f) =>
                f['type'] == 'unsubscribe' &&
                (f['topics'] as List).contains('chan:c1'),
          ),
          isTrue,
        );

        // Live token refresh
        client.updateAccessToken('jwt-2');
        expect(fake.sentJson.last, <String, dynamic>{
          'type': 'auth',
          'token': 'jwt-2',
        });

        await client.dispose();
      },
    );

    test('stops cleanly when server rejects auth', () async {
      late _FakeWebSocketChannel fake;
      final client = YapinRealtimeClient(
        connector: (_) => fake = _FakeWebSocketChannel(),
      );
      await client.connect('bad-jwt');
      fake.pushServerJson(<String, dynamic>{'type': 'auth', 'ok': false});
      await Future<void>.delayed(Duration.zero);
      expect(client.state, RealtimeConnectionState.disconnected);
      await client.dispose();
    });

    test(
      'parses message, reaction, typing, presence, read, revoked events',
      () async {
        late _FakeWebSocketChannel fake;
        final client = YapinRealtimeClient(
          connector: (_) => fake = _FakeWebSocketChannel(),
        );
        final events = <RealtimeEvent>[];
        client.events.listen(events.add);

        await client.connect('jwt');
        fake.pushServerJson(<String, dynamic>{'type': 'auth', 'ok': true});
        fake.pushServerJson(<String, dynamic>{
          'type': 'event',
          'event': 'message',
          'topic': 'chan:c1',
          'payload': <String, dynamic>{
            'operation': 'INSERT',
            'record': <String, dynamic>{
              'id': 'm1',
              'channel_id': 'c1',
              'content': 'yo',
            },
          },
        });
        fake.pushServerJson(<String, dynamic>{
          'type': 'event',
          'event': 'reaction',
          'payload': <String, dynamic>{
            'operation': 'INSERT',
            'record': <String, dynamic>{
              'message_id': 'm1',
              'user_id': 'u1',
              'emoji': '🔥',
            },
          },
        });
        fake.pushServerJson(<String, dynamic>{
          'type': 'event',
          'event': 'typing',
          'payload': <String, dynamic>{
            'channel_id': 'c1',
            'user_id': 'u2',
            'username': 'Maya',
          },
        });
        fake.pushServerJson(<String, dynamic>{
          'type': 'event',
          'event': 'server_members',
          'payload': <String, dynamic>{
            'operation': 'DELETE',
            'old_record': <String, dynamic>{'server_id': 's1', 'user_id': 'u2'},
          },
        });
        fake.pushServerJson(<String, dynamic>{
          'type': 'presence',
          'full': true,
          'rows': <Map<String, dynamic>>[
            <String, dynamic>{'uid': 'u2', 'st': 'online'},
          ],
        });
        fake.pushServerJson(<String, dynamic>{
          'type': 'read_many',
          'channels': <String>['c1', 'c2'],
        });
        fake.pushServerJson(<String, dynamic>{
          'type': 'revoked',
          'topics': <String>['server:s1'],
        });

        await Future<void>.delayed(Duration.zero);

        expect(
          events.whereType<RtMessageEvent>().single.record['content'],
          'yo',
        );
        expect(
          events.whereType<RtReactionEvent>().single.record['emoji'],
          '🔥',
        );
        fake.pushServerJson(<String, dynamic>{
          'type': 'event',
          'event': 'reaction_burst',
          'payload': <String, dynamic>{
            'reaction_id': 'r1',
            'message_id': 'm1',
            'user_id': 'u1',
            'emoji': '🔥',
          },
        });
        await Future<void>.delayed(Duration.zero);
        final burst = events.whereType<RtReactionEvent>().last;
        expect(burst.record['id'], 'r1');
        expect(burst.record['super'], isTrue);
        expect(events.whereType<RtTypingEvent>().single.username, 'Maya');
        final memberEvent = events.whereType<RtServerOrChannelEvent>().single;
        expect(memberEvent.eventType, 'server_members');
        expect(memberEvent.table, 'server_members');
        expect(memberEvent.operation, 'DELETE');
        expect(events.whereType<RtPresenceEvent>().single.full, isTrue);
        expect(events.whereType<RtReadEvent>().single.channelIds, <String>[
          'c1',
          'c2',
        ]);
        expect(events.whereType<RtRevoked>().single.topics, <String>[
          'server:s1',
        ]);

        // Array-style live presence rows + presence_ask outbound frame
        fake.pushServerJson(<String, dynamic>{
          'type': 'presence',
          'full': false,
          'rows': <List<dynamic>>[
            <dynamic>[
              'u-live',
              'dnd',
              <String, dynamic>{'name': 'Coding'},
            ],
          ],
        });
        await Future<void>.delayed(Duration.zero);
        final latestPresence = events.whereType<RtPresenceEvent>().last;
        expect(latestPresence.rows.single['uid'], 'u-live');
        expect(latestPresence.rows.single['st'], 'dnd');

        expect(
          client.sendPresenceAsk(ids: <String>['u-live'], serverId: 's1'),
          isTrue,
        );
        expect(fake.sentJson.last, <String, dynamic>{
          'type': 'presence_ask',
          'ids': <String>['u-live'],
          'server': 's1',
          'bots': true,
        });

        await client.dispose();
      },
    );

    test('decodes binary ?v=2 frame and appends v=2 query parameter', () async {
      late Uri connectedUri;
      late _FakeWebSocketChannel fake;
      final client = YapinRealtimeClient(
        useBinaryV2: true,
        connector: (uri) {
          connectedUri = uri;
          return fake = _FakeWebSocketChannel();
        },
      );
      final events = <RealtimeEvent>[];
      client.events.listen(events.add);

      await client.connect('jwt');
      expect(connectedUri.queryParameters['v'], '2');

      // Binary fixmap: {0 ("type"): ext3(86 = "auth"), 51 ("ok"): true}
      fake.pushServerBinary(
        Uint8List.fromList(<int>[0x82, 0, 0xd4, 3, 86, 51, 0xc3]),
      );
      await Future<void>.delayed(Duration.zero);

      expect(client.state, RealtimeConnectionState.connected);
      expect(events.whereType<RtAuthAck>().single.ok, isTrue);
      await client.dispose();
    });

    test(
      'updateAccessToken reconnects after auth rejection and retries topics',
      () async {
        final channels = <_FakeWebSocketChannel>[];
        final client = YapinRealtimeClient(
          retrySubscribeDelay: const Duration(milliseconds: 20),
          connector: (_) {
            final ch = _FakeWebSocketChannel();
            channels.add(ch);
            return ch;
          },
        );

        client.setTopics(<String>{'all', 'chan:c1'});
        await client.connect('expired-jwt');
        channels.last.pushServerJson(<String, dynamic>{
          'type': 'auth',
          'ok': false,
        });
        await Future<void>.delayed(Duration.zero);
        expect(client.state, RealtimeConnectionState.disconnected);

        client.updateAccessToken('fresh-jwt');
        await Future<void>.delayed(Duration.zero);
        expect(channels, hasLength(2));
        expect(channels.last.sentJson.first, <String, dynamic>{
          'type': 'auth',
          'token': 'fresh-jwt',
        });

        channels.last.pushServerJson(<String, dynamic>{
          'type': 'auth',
          'ok': true,
        });
        await Future<void>.delayed(Duration.zero);
        channels.last.pushServerJson(<String, dynamic>{
          'type': 'subscribed',
          'ok': <String>['all'],
          'retry': <String>['chan:c1'],
        });
        await Future<void>.delayed(const Duration(milliseconds: 60));

        final retrySubs = channels.last.sentJson
            .where(
              (frame) =>
                  frame['type'] == 'subscribe' &&
                  (frame['topics'] as List).contains('chan:c1'),
            )
            .toList();
        expect(retrySubs.length, greaterThanOrEqualTo(2));
        await client.dispose();
      },
    );
  });
}
