import '../../core/models/message.dart';

/// Histories are unique by ID and chronological. Pages can arrive in either
/// order and overlap both live updates and previously fetched rows.
List<YapinMessage> mergeMessages(
  List<YapinMessage> existing,
  List<YapinMessage> incoming,
) {
  if (incoming.isEmpty) return existing;
  if (incoming.length == 1) {
    final message = incoming.single;
    final index = existing.lastIndexWhere((row) => row.id == message.id);
    if (index >= 0 &&
        existing[index].createdAt.isAtSameMomentAs(message.createdAt)) {
      return List.of(existing, growable: false)..[index] = message;
    }
    final result = List.of(existing);
    if (index >= 0) result.removeAt(index);
    var position = result.length;
    while (position > 0 &&
        result[position - 1].createdAt.isAfter(message.createdAt)) {
      position--;
    }
    return result..insert(position, message);
  }

  final byId = {for (final row in incoming) row.id: row};
  final page = byId.values.toList()
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  final result = <YapinMessage>[];
  var cursor = 0;
  for (final row in existing) {
    if (byId.containsKey(row.id)) continue;
    while (cursor < page.length &&
        page[cursor].createdAt.isBefore(row.createdAt)) {
      result.add(page[cursor++]);
    }
    result.add(row);
  }
  return result..addAll(page.skip(cursor));
}
