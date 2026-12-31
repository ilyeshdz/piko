import 'dart:math' as math;

import 'message.dart';

class YapinForumPost {
  const YapinForumPost({
    required this.id,
    required this.title,
    required this.createdAt,
    this.lastMessageAt,
    this.authorId,
    this.starterMessageId,
    this.firstMessage,
    this.tagIds = const [],
    this.replyCount = 0,
    this.locked = false,
    this.closedAt,
  });

  final String id;
  final String title;
  final DateTime createdAt;
  final DateTime? lastMessageAt;
  final String? authorId;
  final String? starterMessageId;
  final YapinMessage? firstMessage;
  final List<String> tagIds;
  final int replyCount;
  final bool locked;
  final DateTime? closedAt;

  factory YapinForumPost.fromJson(Map<String, dynamic> json) {
    final first = json['first'];
    final tags = json['tags'];
    final count = json['messages'];
    return YapinForumPost(
      id: json['id']?.toString() ?? '',
      title: json['name']?.toString() ?? 'Untitled post',
      createdAt:
          DateTime.tryParse('${json['created_at']}') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      lastMessageAt: DateTime.tryParse('${json['last_message_at']}'),
      authorId: json['created_by'] as String?,
      starterMessageId: json['starter_message_id'] as String?,
      firstMessage: first is Map
          ? YapinMessage.fromJson(Map<String, dynamic>.from(first))
          : null,
      tagIds: tags is List ? tags.whereType<String>().toList() : const [],
      replyCount: count is num ? math.max(0, count.toInt() - 1) : 0,
      locked: json['locked'] == true,
      closedAt: DateTime.tryParse('${json['closed_at']}'),
    );
  }
}

enum YapinForumSort { activity, newest }
