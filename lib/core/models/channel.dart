import 'profile.dart';

/// Role/everyone permission override row from Yapin's `channel_overrides` table.
class YapinChannelOverride {
  const YapinChannelOverride({
    required this.id,
    required this.serverId,
    this.channelId,
    this.categoryId,
    this.roleId,
    this.allow = const <String>{},
    this.deny = const <String>{},
  });

  final String id;
  final String serverId;
  final String? channelId;
  final String? categoryId;
  final String? roleId;
  final Set<String> allow;
  final Set<String> deny;

  factory YapinChannelOverride.fromJson(Map<String, dynamic> json) {
    Set<String> parsePermSet(dynamic raw) {
      if (raw is Iterable) {
        return raw
            .map((e) => e?.toString() ?? '')
            .where((e) => e.isNotEmpty)
            .toSet();
      }
      if (raw is Map) {
        return raw.entries
            .where((e) => e.value == true)
            .map((e) => e.key.toString())
            .where((e) => e.isNotEmpty)
            .toSet();
      }
      return const <String>{};
    }

    String? nullableString(dynamic raw) {
      if (raw is! String) return null;
      final trimmed = raw.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    return YapinChannelOverride(
      id: (json['id'] ?? '').toString(),
      serverId: (json['server_id'] ?? '').toString(),
      channelId: nullableString(json['channel_id']),
      categoryId: nullableString(json['category_id']),
      roleId: nullableString(json['role_id']),
      allow: parsePermSet(json['allow']),
      deny: parsePermSet(json['deny']),
    );
  }
}

class YapinForumTag {
  const YapinForumTag({required this.id, required this.name});
  final String id;
  final String name;
}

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
    this.allowedRoles = const <String>[],
    this.postRoles = const <String>[],
    this.stage = false,
    this.noImages = false,
    this.noGifs = false,
    this.reactionSlowmode = 0,
    this.suggestions = false,
    this.topic,
    this.ticketBy,
    this.ticketPanel,
    this.locked = false,
    this.parentId,
    this.starterMessageId,
    this.threadCreatorId,
    this.threadCreatedAt,
    this.threadReplyCount,
    this.closedAt,
    this.forumTags = const [],
    this.requireForumTag = false,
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
  final List<String> allowedRoles;
  final List<String> postRoles;
  final bool stage;
  final bool? noImages;
  final bool? noGifs;
  final int? reactionSlowmode;
  final bool? suggestions;
  final String? topic;
  final String? ticketBy;
  final String? ticketPanel;
  final bool locked;
  final String? parentId;
  final String? starterMessageId;
  final String? threadCreatorId;
  final DateTime? threadCreatedAt;
  final int? threadReplyCount;
  final DateTime? closedAt;
  final List<YapinForumTag> forumTags;
  final bool requireForumTag;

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
    Object? categoryId = _channelSentinel,
    DateTime? lastMessageAt,
    List<String>? memberIds,
    List<String>? allowedRoles,
    List<String>? postRoles,
    bool? isPrivate,
    bool? readOnly,
    int? slowmode,
    bool? stage,
    bool? noImages,
    bool? noGifs,
    int? reactionSlowmode,
    bool? suggestions,
    bool? locked,
    int? position,
    String? topic,
    Object? iconPath = _channelSentinel,
    Object? closedAt = _channelSentinel,
  }) {
    return YapinChannel(
      id: id,
      kind: kind,
      name: name ?? this.name,
      serverId: serverId,
      categoryId: identical(categoryId, _channelSentinel)
          ? this.categoryId
          : categoryId as String?,
      position: position ?? this.position,
      isPrivate: isPrivate ?? this.isPrivate,
      readOnly: readOnly ?? this.readOnly,
      slowmode: slowmode ?? this.slowmode,
      lastMessageAt: lastMessageAt ?? this.lastMessageAt,
      iconPath: identical(iconPath, _channelSentinel)
          ? this.iconPath
          : iconPath as String?,
      memberIds: memberIds ?? this.memberIds,
      allowedRoles: allowedRoles ?? this.allowedRoles,
      postRoles: postRoles ?? this.postRoles,
      stage: stage ?? this.stage,
      noImages: noImages ?? this.noImages ?? false,
      noGifs: noGifs ?? this.noGifs ?? false,
      reactionSlowmode: reactionSlowmode ?? this.reactionSlowmode ?? 0,
      suggestions: suggestions ?? this.suggestions ?? false,
      topic: topic ?? this.topic,
      ticketBy: ticketBy,
      ticketPanel: ticketPanel,
      locked: locked ?? this.locked,
      parentId: parentId,
      starterMessageId: starterMessageId,
      threadCreatorId: threadCreatorId,
      threadCreatedAt: threadCreatedAt,
      threadReplyCount: threadReplyCount,
      forumTags: forumTags,
      requireForumTag: requireForumTag,
      closedAt: identical(closedAt, _channelSentinel)
          ? this.closedAt
          : closedAt as DateTime?,
    );
  }

  factory YapinChannel.fromJson(
    Map<String, dynamic> json, {
    List<String> memberIds = const <String>[],
    List<String>? allowedRoles,
    List<String>? postRoles,
  }) {
    List<String> parseRoleList(dynamic raw) {
      if (raw is! List) return const <String>[];
      final result = <String>[];
      final seen = <String>{};
      for (final item in raw) {
        final id = item?.toString() ?? '';
        if (id.isNotEmpty && seen.add(id)) result.add(id);
      }
      return result;
    }

    final rawPos = json['position'];
    final rawSlow = json['slowmode'];
    final rawTopic = json['topic'] ?? json['guidelines'];
    final resolvedAllowedRoles =
        allowedRoles ??
        parseRoleList(json['allowed_roles'] ?? json['allowedRoles']);
    final resolvedPostRoles =
        postRoles ?? parseRoleList(json['post_roles'] ?? json['postRoles']);
    final rawTags = json['forum_tags'];
    return YapinChannel(
      requireForumTag: json['require_tag'] == true,
      forumTags: rawTags is List
          ? [
              for (final tag in rawTags.whereType<Map>())
                if (tag['id'] is String && tag['name'] is String)
                  YapinForumTag(
                    id: tag['id'] as String,
                    name: tag['name'] as String,
                  ),
            ]
          : const [],
      id: (json['id'] ?? '').toString(),
      kind: (json['kind'] ?? 'text').toString(),
      name: json['name'] is String ? json['name'] as String : null,
      serverId: json['server_id'] is String
          ? json['server_id'] as String
          : null,
      categoryId: json['category_id'] is String
          ? json['category_id'] as String
          : null,
      position: rawPos is num ? rawPos.toInt() : 0,
      isPrivate: json['private'] == true,
      readOnly: json['read_only'] == true,
      slowmode: rawSlow is num ? rawSlow.toInt() : 0,
      lastMessageAt: json['last_message_at'] is String
          ? DateTime.tryParse(json['last_message_at'] as String)
          : null,
      iconPath: json['icon_path'] is String
          ? json['icon_path'] as String
          : null,
      memberIds: memberIds,
      allowedRoles: resolvedAllowedRoles,
      postRoles: resolvedPostRoles,
      stage: json['stage'] == true,
      noImages: json['no_images'] == true,
      noGifs: json['no_gifs'] == true,
      reactionSlowmode: json['reaction_slowmode'] is num
          ? (json['reaction_slowmode'] as num).toInt()
          : 0,
      suggestions: json['suggestions'] == true,
      topic: rawTopic is String && rawTopic.trim().isNotEmpty
          ? rawTopic.trim()
          : null,
      ticketBy: json['ticket_by'] is String
          ? json['ticket_by'] as String
          : null,
      ticketPanel: json['ticket_panel'] is String
          ? json['ticket_panel'] as String
          : null,
      locked: json['locked'] == true,
      starterMessageId: json['starter_message_id'] as String?,
      threadCreatorId: json['kind'] == 'thread'
          ? json['created_by'] as String?
          : null,
      threadCreatedAt: json['kind'] == 'thread'
          ? DateTime.tryParse('${json['created_at']}')
          : null,
      parentId: json['parent_id'] is String
          ? json['parent_id'] as String
          : null,
      closedAt: json['closed_at'] is String
          ? DateTime.tryParse(json['closed_at'] as String)?.toUtc()
          : null,
    );
  }
}

const Object _channelSentinel = Object();
