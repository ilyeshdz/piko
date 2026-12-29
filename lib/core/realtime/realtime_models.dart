/// Connection lifecycle state for [YapinRealtimeClient].
enum RealtimeConnectionState {
  disconnected,
  connecting,
  authenticating,
  connected,
  reconnecting,
}

/// Typed events emitted by Yapin's custom WebSocket gateway
/// (`wss://rt.yapper.website/ws`).
sealed class RealtimeEvent {
  const RealtimeEvent();
}

class RtAuthAck extends RealtimeEvent {
  const RtAuthAck({
    required this.ok,
    this.capabilities = const <String>{},
  });

  final bool ok;
  final Set<String> capabilities;
}

class RtSubscribed extends RealtimeEvent {
  const RtSubscribed({
    required this.ok,
    this.retry = const <String>[],
  });

  final List<String> ok;
  final List<String> retry;
}

class RtRevoked extends RealtimeEvent {
  const RtRevoked({required this.topics});

  final List<String> topics;
}

class RtMessageEvent extends RealtimeEvent {
  const RtMessageEvent({
    required this.operation,
    required this.record,
    this.oldRecord,
    this.topic,
  });

  final String operation;
  final Map<String, dynamic> record;
  final Map<String, dynamic>? oldRecord;
  final String? topic;
}

class RtReactionEvent extends RealtimeEvent {
  const RtReactionEvent({
    required this.operation,
    required this.record,
    this.oldRecord,
  });

  final String operation;
  final Map<String, dynamic> record;
  final Map<String, dynamic>? oldRecord;
}

class RtTypingEvent extends RealtimeEvent {
  const RtTypingEvent({
    required this.channelId,
    required this.userId,
    this.username,
  });

  final String channelId;
  final String userId;
  final String? username;
}

class RtPresenceEvent extends RealtimeEvent {
  const RtPresenceEvent({
    required this.rows,
    required this.full,
    this.serverId,
  });

  final List<Map<String, dynamic>> rows;
  final bool full;
  final String? serverId;
}

class RtReadEvent extends RealtimeEvent {
  const RtReadEvent({required this.channelIds});

  final List<String> channelIds;
}

class RtServerOrChannelEvent extends RealtimeEvent {
  const RtServerOrChannelEvent({
    required this.eventType,
    required this.table,
    required this.operation,
    this.record,
    this.oldRecord,
  });

  final String eventType;
  final String table;
  final String operation;
  final Map<String, dynamic>? record;
  final Map<String, dynamic>? oldRecord;
}

class RtUnknownEvent extends RealtimeEvent {
  const RtUnknownEvent({
    required this.type,
    required this.raw,
  });

  final String type;
  final Map<String, dynamic> raw;
}
