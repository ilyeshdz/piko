import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/message.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/core/realtime/wire_v2_decoder.dart';
import 'package:piko/features/workspace/message_history.dart';
import 'package:piko/features/workspace/workspace_state.dart';

void measure(String label, int repetitions, int Function() run) {
  final times = <int>[];
  var checksum = 0;
  for (var sample = 0; sample < 12; sample++) {
    final timer = Stopwatch()..start();
    for (var i = 0; i < repetitions; i++) {
      checksum += run();
    }
    timer.stop();
    if (sample >= 3) times.add(timer.elapsedMicroseconds);
  }
  times.sort();
  // ignore: avoid_print
  print(
    '$label median ${(times[4] / repetitions).toStringAsFixed(2)} us/op, checksum $checksum',
  );
}

List<int> _uuidBytes(String uuid) {
  final hex = uuid.replaceAll('-', '');
  return List<int>.generate(
    16,
    (i) => int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16),
  );
}

void main() {
  test('workspace hot paths', () {
    YapinMessage message(int i) => YapinMessage(
      id: 'm$i',
      channelId: 'c',
      authorId: 'u',
      content: i % 10 == 0 ? 'example performance message $i' : 'example $i',
      createdAt: DateTime.utc(2026, 1, 1).add(Duration(seconds: i)),
    );

    // Phase 1/2 baseline sizes (400 messages).
    final history400 = List.generate(400, message);
    final insert400 = [message(400)];
    final edit400 = [message(199).copyWith(content: 'edited')];
    measure('append', 2000, () => mergeMessages(history400, insert400).length);
    measure(
      'edit',
      2000,
      () => mergeMessages(history400, edit400)[199].content.length,
    );

    // Large conversation scaling: 100 / 1,000 / 10,000 messages.
    for (final size in <int>[100, 1000, 10000]) {
      final history = List.generate(size, message);
      final append = [message(size)];
      final editIdx = size ~/ 2;
      final edit = [message(editIdx).copyWith(content: 'edited $editIdx')];
      final page50 = List.generate(
        50,
        (i) => YapinMessage(
          id: 'old-$i',
          channelId: 'c',
          authorId: 'u',
          content: 'older $i',
          createdAt: DateTime.utc(2025, 12, 31).add(Duration(seconds: i)),
        ),
      );
      final searchState = WorkspaceState(
        activeChannelId: 'c',
        messagesByChannel: {'c': history},
        messageSearchQuery: 'performance',
      );
      final reps = size >= 10000 ? 100 : (size >= 1000 ? 500 : 2000);
      measure(
        'history_$size.append',
        reps,
        () => mergeMessages(history, append).length,
      );
      measure(
        'history_$size.edit',
        reps,
        () => mergeMessages(history, edit)[editIdx].content.length,
      );
      measure(
        'history_$size.page50',
        reps,
        () => mergeMessages(history, page50).length,
      );
      measure(
        'history_$size.search',
        reps,
        () => searchState.filteredActiveMessages.length,
      );
    }

    // Large workspace: 20 servers, 6,000 channels, 2,000 members.
    final state = WorkspaceState(
      currentUserId: 'u0',
      servers: [
        for (var i = 0; i < 20; i++)
          YapinServer(id: 's$i', name: 'Server $i', ownerId: 'owner'),
      ],
      channels: [
        for (var i = 0; i < 6000; i++)
          YapinChannel(id: 'c$i', serverId: 's${i ~/ 300}', kind: 'text'),
      ],
      mentionsByChannel: {for (var i = 0; i < 6000; i += 100) 'c$i': 1},
      unreadByChannel: {for (var i = 0; i < 6000; i += 10) 'c$i': 3},
      rolesByServer: {
        's0': [
          for (var i = 0; i < 12; i++)
            YapinRole(
              id: 'r$i',
              serverId: 's0',
              name: 'Role $i',
              position: i,
            ),
        ],
      },
      memberRolesByServer: {
        's0': {
          for (var i = 0; i < 2000; i++)
            'u$i': ['r${i % 12}', 'r${(i + 3) % 12}'],
        },
      },
    );
    measure('rail', 100, () {
      final badges = state.notificationCounts();
      var total = 0;
      for (final server in state.servers) {
        total += badges[server.id] ?? 0;
      }
      return total;
    });
    measure('unread_by_server', 100, () {
      final unreads = state.unreadCountsByServer();
      var total = 0;
      for (final server in state.servers) {
        total += unreads[server.id] ?? 0;
      }
      return total;
    });
    measure('primary_role_2000', 20, () {
      var total = 0;
      for (var i = 0; i < 2000; i++) {
        total += state.primaryRoleForMember('s0', 'u$i')?.position ?? 0;
      }
      return total;
    });

    // WireV2 binary vs JSON decoding on a realistic nested message event.
    const msgId = 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee';
    const chanId = '11111111-2222-4333-8444-555555555555';
    final content = utf8.encode('hello world from yapin realtime');
    final binaryFrame = Uint8List.fromList(<int>[
      0x84,
      0, 0xd4, 3, 2,
      1, 0xc7, 17, 4, 90, ..._uuidBytes(chanId),
      2, 0xd4, 3, 67,
      3, 0x82,
      4, 0xd4, 3, 61,
      7, 0x83,
      10, 0xd8, 1, ..._uuidBytes(msgId),
      11, 0xd8, 1, ..._uuidBytes(chanId),
      13, 0xa0 | content.length, ...content,
    ]);
    final jsonFrame = jsonEncode(<String, Object?>{
      'type': 'event',
      'topic': 'chan:$chanId',
      'event': 'message',
      'payload': <String, Object?>{
        'operation': 'INSERT',
        'record': <String, Object?>{
          'id': msgId,
          'channel_id': chanId,
          'content': 'hello world from yapin realtime',
        },
      },
    });
    measure('wire_v2_decode', 2000, () {
      final decoded = WireV2Decoder.decode(binaryFrame) as Map<String, Object?>;
      return (decoded['event'] as String).length;
    });
    measure('json_decode', 2000, () {
      final decoded = jsonDecode(jsonFrame) as Map<String, Object?>;
      return (decoded['event'] as String).length;
    });
  });
}
