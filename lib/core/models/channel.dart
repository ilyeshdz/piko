import 'profile.dart';

/// Channel row from Yapin's `channels` table (server channels, DMs, groups,
/// voice rooms, forums, and threads).
class YapinChannel {
  const YapinChannel({
    required this.id,
    required this.kind,
    this.name,
    this.serverId,
    this.categoryId,
    this.position = 0,
    this.isPrivate = false,
    this.readOnly = false,
    this.slowmode = 0,
    this.lastMessageAt,
    this.iconPath,
    this.memberIds = const <String>[],
    this.stage = false,
    this.topic,
    this.ticketBy,
    this.ticketPanel,
    this.locked = false,
    this.parentId,
    this.closedAt,
  });

  final String id;
  final String kind;
  final String? name;
  final String? serverId;
  final String? categoryId;
  final int position;
  final bool isPrivate;
  final bool readOnly;
  final int slowmode;
  final DateTime? lastMessageAt;
  final String? iconPath;
  final List<String> memberIds;
  final bool stage;
  final String? topic;
  final String? ticketBy;
  final String? ticketPanel;
  final bool locked;
  final String? parentId;
  final DateTime? closedAt;

  bool get isDm => serverId == null && (kind == 'dm' || kind == 'group');
  bool get isVoice => kind == 'voice';
  bool get isForum => kind == 'forum';
  bool get isThread => kind == 'thread';
  bool get isTicket =>
      (ticketBy != null && ticketBy!.isNotEmpty) ||
      (ticketPanel != null && ticketPanel!.isNotEmpty);
  bool get isTextLike =>
      kind == 'text' ||
      kind == 'dm' ||
      kind == 'group' ||
      kind == 'thread' ||
      kind == 'forum';

  String resolveTitle(
    String currentUserId,
    Map<String, YapinProfile> profiles,
  ) {
    final explicit = name?.trim();
    if (explicit != null && explicit.isNotEmpty) {
      return explicit;
    }
    if (isDm) {
      final others = memberIds
          .where((id) => id != currentUserId)
          .map((id) => profiles[id]?.effectiveName)
          .whereType<String>()
          .where((n) => n.isNotEmpty)
          .toList();
      if (others.isNotEmpty) {
        return others.join(', ');
      }
      return memberIds.length == 1 ? 'Saved Notes' : 'Direct Message';
    }
    return isVoice ? 'voice' : 'general';
  }

  YapinChannel copyWith({
    String? name,
    DateTime? lastMessageAt,
    List<String>? memberIds,
    bool? isPrivate,
    bool? readOnly,
    int? position,
    String? topic,
    Object? iconPath = _channelSentinel,
  }) {
    return YapinChannel(
      id: id,
      kind: kind,
      name: name ?? this.name,
      serverId: serverId,
      categoryId: categoryId,
      position: position ?? this.position,
      isPrivate: isPrivate ?? this.isPrivate,
      readOnly: readOnly ?? this.readOnly,
      slowmode: slowmode,
      lastMessageAt: lastMessageAt ?? this.lastMessageAt,
      iconPath: identical(iconPath, _channelSentinel)
          ? this.iconPath
          : iconPath as String?,
      memberIds: memberIds ?? this.memberIds,
      stage: stage,
      topic: topic ?? this.topic,
      ticketBy: ticketBy,
      ticketPanel: ticketPanel,
      locked: locked,
      parentId: parentId,
      closedAt: closedAt,
    );
  }

  factory YapinChannel.fromJson(
    Map<String, dynamic> json, {
    List<String> memberIds = const <String>[],
  }) {
    final rawPos = json['position'];
    final rawSlow = json['slowmode'];
    final rawTopic = json['topic'] ?? json['guidelines'];
    return YapinChannel(
      id: (json['id'] ?? '').toString(),
      kind: (json['kind'] ?? 'text').toString(),
      name: json['name'] is String ? json['name'] as String : null,
      serverId:
          json['server_id'] is String ? json['server_id'] as String : null,
      categoryId:
          json['category_id'] is String ? json['category_id'] as String : null,
      position: rawPos is num ? rawPos.toInt() : 0,
      isPrivate: json['private'] == true,
      readOnly: json['read_only'] == true,
      slowmode: rawSlow is num ? rawSlow.toInt() : 0,
      lastMessageAt: json['last_message_at'] is String
          ? DateTime.tryParse(json['last_message_at'] as String)
          : null,
      iconPath:
          json['icon_path'] is String ? json['icon_path'] as String : null,
      memberIds: memberIds,
      stage: json['stage'] == true,
      topic: rawTopic is String && rawTopic.trim().isNotEmpty
          ? rawTopic.trim()
          : null,
      ticketBy:
          json['ticket_by'] is String ? json['ticket_by'] as String : null,
      ticketPanel: json['ticket_panel'] is String
          ? json['ticket_panel'] as String
          : null,
      locked: json['locked'] == true,
      parentId:
          json['parent_id'] is String ? json['parent_id'] as String : null,
      closedAt: json['closed_at'] is String
          ? DateTime.tryParse(json['closed_at'] as String)?.toUtc()
          : null,
    );
  }
}

const Object _channelSentinel = Object();
