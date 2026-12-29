/// Delivery lifecycle state for an outgoing message in the client.
enum MessageSendStatus {
  sent,
  sending,
  failed,
}

/// Reaction row from Yapin's `reactions` table.
class YapinReaction {
  const YapinReaction({
    required this.id,
    required this.messageId,
    required this.userId,
    required this.emoji,
  });

  final String id;
  final String messageId;
  final String userId;
  final String emoji;

  factory YapinReaction.fromJson(Map<String, dynamic> json) {
    return YapinReaction(
      id: (json['id'] ?? '').toString(),
      messageId: (json['message_id'] ?? '').toString(),
      userId: (json['user_id'] ?? '').toString(),
      emoji: (json['emoji'] ?? '').toString(),
    );
  }
}

/// Message row from Yapin's `messages` table.
class YapinMessage {
  const YapinMessage({
    required this.id,
    required this.channelId,
    required this.authorId,
    required this.content,
    required this.createdAt,
    this.editedAt,
    this.attachmentPath,
    this.attachmentName,
    this.attachmentSize,
    this.attachmentWidth,
    this.attachmentHeight,
    this.replyToId,
    this.pinnedAt,
    this.sendStatus = MessageSendStatus.sent,
    this.errorMessage,
  });

  final String id;
  final String channelId;
  final String authorId;
  final String content;
  final DateTime createdAt;
  final DateTime? editedAt;
  final String? attachmentPath;
  final String? attachmentName;
  final int? attachmentSize;
  final int? attachmentWidth;
  final int? attachmentHeight;
  final String? replyToId;
  final DateTime? pinnedAt;
  final MessageSendStatus sendStatus;
  final String? errorMessage;

  bool get isEdited => editedAt != null;
  bool get hasAttachment => attachmentPath != null && attachmentPath!.isNotEmpty;

  YapinMessage copyWith({
    String? content,
    DateTime? editedAt,
    MessageSendStatus? sendStatus,
    String? errorMessage,
    bool clearError = false,
  }) {
    return YapinMessage(
      id: id,
      channelId: channelId,
      authorId: authorId,
      content: content ?? this.content,
      createdAt: createdAt,
      editedAt: editedAt ?? this.editedAt,
      attachmentPath: attachmentPath,
      attachmentName: attachmentName,
      attachmentSize: attachmentSize,
      attachmentWidth: attachmentWidth,
      attachmentHeight: attachmentHeight,
      replyToId: replyToId,
      pinnedAt: pinnedAt,
      sendStatus: sendStatus ?? this.sendStatus,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  factory YapinMessage.fromJson(Map<String, dynamic> json) {
    final createdRaw = json['created_at'];
    final createdAt = createdRaw is String
        ? (DateTime.tryParse(createdRaw)?.toUtc() ?? DateTime.now().toUtc())
        : DateTime.now().toUtc();
    final rawSize = json['attachment_size'];
    final rawW = json['attachment_width'];
    final rawH = json['attachment_height'];

    return YapinMessage(
      id: (json['id'] ?? '').toString(),
      channelId: (json['channel_id'] ?? '').toString(),
      authorId: (json['author_id'] ?? '').toString(),
      content: (json['content'] ?? '').toString(),
      createdAt: createdAt,
      editedAt: json['edited_at'] is String
          ? DateTime.tryParse(json['edited_at'] as String)?.toUtc()
          : null,
      attachmentPath: json['attachment_path'] is String
          ? json['attachment_path'] as String
          : null,
      attachmentName: json['attachment_name'] is String
          ? json['attachment_name'] as String
          : null,
      attachmentSize: rawSize is num ? rawSize.toInt() : null,
      attachmentWidth: rawW is num ? rawW.toInt() : null,
      attachmentHeight: rawH is num ? rawH.toInt() : null,
      replyToId:
          json['reply_to_id'] is String ? json['reply_to_id'] as String : null,
      pinnedAt: json['pinned_at'] is String
          ? DateTime.tryParse(json['pinned_at'] as String)?.toUtc()
          : null,
    );
  }
}
