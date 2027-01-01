import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/message.dart';
import 'package:piko/core/models/server.dart';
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
  print('$label median ${times[4] / repetitions} us/op, checksum $checksum');
}

void main() {
  test('workspace hot paths', () {
    YapinMessage message(int i) => YapinMessage(
      id: 'm$i',
      channelId: 'c',
      authorId: 'u',
      content: 'example',
      createdAt: DateTime.utc(2026, 1, 1, 0, 0, i),
    );
    final history = List.generate(400, message);
    final insert = [message(400)];
    final edit = [message(199).copyWith(content: 'edited')];
    measure('append', 2000, () => mergeMessages(history, insert).length);
    measure(
      'edit',
      2000,
      () => mergeMessages(history, edit)[199].content.length,
    );
    final state = WorkspaceState(
      currentUserId: 'u',
      servers: [
        for (var i = 0; i < 20; i++)
          YapinServer(id: 's$i', name: 'Server', ownerId: 'owner'),
      ],
      channels: [
        for (var i = 0; i < 6000; i++)
          YapinChannel(id: 'c$i', serverId: 's${i ~/ 300}', kind: 'text'),
      ],
      mentionsByChannel: {for (var i = 0; i < 6000; i += 100) 'c$i': 1},
    );
    measure('rail', 100, () {
      final badges = state.notificationCounts();
      var total = 0;
      for (final server in state.servers) {
        total += badges[server.id] ?? 0;
      }
      return total;
    });
  });
}
