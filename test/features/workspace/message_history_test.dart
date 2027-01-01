import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/models/message.dart';
import 'package:piko/features/workspace/message_history.dart';

void main() {
  test('merges unordered pages, overlapping IDs, edits and late arrivals', () {
    YapinMessage row(int id, [int? time]) => YapinMessage(
      id: '$id',
      channelId: 'a',
      authorId: 'b',
      content: 'value',
      createdAt: DateTime.utc(2026, 1, 1, 0, 0, time ?? id),
    );
    final original = [row(2), row(4)];
    final edit = row(2).copyWith(content: 'updated');
    final merged = mergeMessages(original, [row(3), row(2), row(1), edit]);
    expect(merged.map((m) => m.id), ['1', '2', '3', '4']);
    expect(merged[1], same(edit));
    expect(mergeMessages(original, [row(3)]).map((m) => m.id), ['2', '3', '4']);
    expect(mergeMessages(original, [row(4, 1)]).first.id, '4');
    expect(mergeMessages(original, [edit]).first, same(edit));
    expect(original.first.content, 'value');
    expect(original, hasLength(2));
  });
}
