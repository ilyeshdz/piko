import '../utils/text_initials.dart';

/// Delivery lifecycle state for an outgoing message in the client.
enum MessageSendStatus { sent, sending, failed }

/// Reaction row from Yapin's `reactions` table.
class YapinReaction {
  const YapinReaction({
    required this.id,
    required this.messageId,
    required this.userId,
    required this.emoji,
    this.isSuper = false,
  });

  final String id;
  final String messageId;
  final String userId;
  final String emoji;
  final bool isSuper;

  factory YapinReaction.fromJson(Map<String, dynamic> json) {
    return YapinReaction(
      id: (json['id'] ?? '').toString(),
      messageId: (json['message_id'] ?? json['mid'] ?? '').toString(),
      userId: (json['user_id'] ?? json['uid'] ?? '').toString(),
      emoji: (json['emoji'] ?? json['emoji_id'] ?? '').toString(),
      isSuper:
          json['is_super'] == true ||
          json['super'] == true ||
          json['super_reaction'] == true ||
          json['type'] == 'super',
    );
  }
}

/// Webhook author metadata attached to `messages.webhook`.
class YapinWebhookInfo {
  const YapinWebhookInfo({
    this.id,
    required this.name,
    this.avatarUrl,
    this.avatarPath,
  });

  final String? id;
  final String name;
  final String? avatarUrl;
  final String? avatarPath;

  String get initials => extractInitials(name, fallback: 'W');

  factory YapinWebhookInfo.fromJson(Map<String, dynamic> json) {
    return YapinWebhookInfo(
      id: json['id']?.toString(),
      name: (json['name'] ?? 'Webhook').toString(),
      avatarUrl: json['avatar_url'] is String
          ? json['avatar_url'] as String
          : null,
      avatarPath: json['avatar_path'] is String
          ? json['avatar_path'] as String
          : null,
    );
  }
}

/// Key/value field inside a rich [YapinEmbed].
class YapinEmbedField {
  const YapinEmbedField({
    required this.name,
    required this.value,
    this.inline = false,
  });

  final String name;
  final String value;
  final bool inline;

  factory YapinEmbedField.fromJson(Map<String, dynamic> json) {
    return YapinEmbedField(
      name: (json['name'] ?? '').toString(),
      value: (json['value'] ?? '').toString(),
      inline: json['inline'] == true,
    );
  }
}

/// Rich embed payload stored in `messages.embeds`.
class YapinEmbed {
  const YapinEmbed({
    this.title,
    this.url,
    this.description,
    this.color,
    this.authorName,
    this.authorUrl,
    this.authorIconUrl,
    this.fields = const <YapinEmbedField>[],
    this.thumbnailUrl,
    this.imageUrl,
    this.footerText,
    this.footerIconUrl,
    this.timestamp,
  });

  final String? title;
  final String? url;
  final String? description;
  final String? color;
  final String? authorName;
  final String? authorUrl;
  final String? authorIconUrl;
  final List<YapinEmbedField> fields;
  final String? thumbnailUrl;
  final String? imageUrl;
  final String? footerText;
  final String? footerIconUrl;
  final DateTime? timestamp;

  static String? _normalizeColor(dynamic raw) {
    if (raw is String && raw.trim().isNotEmpty) return raw.trim();
    if (raw is int && raw >= 0 && raw <= 0xFFFFFF) {
      return '#${raw.toRadixString(16).padLeft(6, '0')}';
    }
    return null;
  }

  factory YapinEmbed.fromJson(Map<String, dynamic> json) {
    final author = json['author'] is Map
        ? Map<String, dynamic>.from(json['author'] as Map)
        : null;
    final thumbnail = json['thumbnail'] is Map
        ? Map<String, dynamic>.from(json['thumbnail'] as Map)
        : null;
    final image = json['image'] is Map
        ? Map<String, dynamic>.from(json['image'] as Map)
        : null;
    final footer = json['footer'] is Map
        ? Map<String, dynamic>.from(json['footer'] as Map)
        : null;

    return YapinEmbed(
      title: json['title'] is String ? json['title'] as String : null,
      url: json['url'] is String ? json['url'] as String : null,
      description: json['description'] is String
          ? json['description'] as String
          : null,
      color: _normalizeColor(json['color']),
      authorName: author?['name'] is String ? author!['name'] as String : null,
      authorUrl: author?['url'] is String ? author!['url'] as String : null,
      authorIconUrl:
          (author?['icon_url'] ?? author?['proxy_icon_url']) is String
          ? (author!['icon_url'] ?? author['proxy_icon_url']) as String
          : null,
      fields: json['fields'] is List
          ? (json['fields'] as List)
                .whereType<Map>()
                .map(
                  (f) => YapinEmbedField.fromJson(Map<String, dynamic>.from(f)),
                )
                .toList()
          : const <YapinEmbedField>[],
      thumbnailUrl: (thumbnail?['url'] ?? thumbnail?['proxy_url']) is String
          ? (thumbnail!['url'] ?? thumbnail['proxy_url']) as String
          : null,
      imageUrl: (image?['url'] ?? image?['proxy_url']) is String
          ? (image!['url'] ?? image['proxy_url']) as String
          : null,
      footerText: footer?['text'] is String ? footer!['text'] as String : null,
      footerIconUrl:
          (footer?['icon_url'] ?? footer?['proxy_icon_url']) is String
          ? (footer!['icon_url'] ?? footer['proxy_icon_url']) as String
          : null,
      timestamp: json['timestamp'] is String
          ? DateTime.tryParse(json['timestamp'] as String)?.toUtc()
          : null,
    );
  }
}

/// Interactive button inside a [YapinComponentRow].
class YapinComponentButton {
  const YapinComponentButton({
    required this.label,
    this.customId,
    this.style = 'secondary',
    this.url,
    this.emoji,
    this.disabled = false,
  });

  final String label;
  final String? customId;
  final String style;
  final String? url;
  final String? emoji;
  final bool disabled;

  bool get isLink => style == 'link' && url != null && url!.isNotEmpty;

  factory YapinComponentButton.fromJson(Map<String, dynamic> json) {
    final rawStyle = json['style'];
    final style = switch (rawStyle) {
      1 || 'primary' => 'primary',
      2 || 'secondary' => 'secondary',
      3 || 'success' => 'success',
      4 || 'danger' => 'danger',
      5 || 'link' => 'link',
      _ => 'secondary',
    };
    final emojiRaw = json['emoji'];
    String? emojiText;
    if (emojiRaw is String) {
      emojiText = emojiRaw;
    } else if (emojiRaw is Map && emojiRaw['name'] is String) {
      emojiText = emojiRaw['name'] as String;
    }
    return YapinComponentButton(
      label: (json['label'] ?? '').toString(),
      customId: json['custom_id'] is String
          ? json['custom_id'] as String
          : null,
      style: style,
      url: json['url'] is String ? json['url'] as String : null,
      emoji: emojiText,
      disabled: json['disabled'] == true,
    );
  }
}

/// Action row of interactive bot components stored in `messages.components`.
class YapinComponentRow {
  const YapinComponentRow({required this.buttons});

  final List<YapinComponentButton> buttons;

  static List<YapinComponentRow> parseList(dynamic raw) {
    if (raw is! List) return const <YapinComponentRow>[];
    final rows = <YapinComponentRow>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      final map = Map<String, dynamic>.from(entry);
      final comps = map['components'];
      if (comps is List) {
        final buttons = <YapinComponentButton>[];
        for (final c in comps) {
          if (c is Map && c['type'] != 'select' && c['type'] != 3) {
            final btn = YapinComponentButton.fromJson(
              Map<String, dynamic>.from(c),
            );
            if (btn.label.isNotEmpty || btn.emoji != null) {
              buttons.add(btn);
            }
          }
        }
        if (buttons.isNotEmpty) {
          rows.add(YapinComponentRow(buttons: buttons));
        }
      }
    }
    return rows;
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
    this.localAttachmentPath,
    this.localAttachmentMime,
    this.uploadProgress,
    this.voiceSecs,
    this.voiceWave,
    this.system = false,
    this.replyToId,
    this.pinnedAt,
    this.webhook,
    this.embeds = const <YapinEmbed>[],
    this.components = const <YapinComponentRow>[],
    this.rawComponents = const <Map<String, dynamic>>[],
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

  /// Local-only source path kept while an attachment is being uploaded.
  final String? localAttachmentPath;
  final String? localAttachmentMime;

  /// Local-only upload progress in the inclusive range 0–1.
  final double? uploadProgress;
  final double? voiceSecs;
  final String? voiceWave;
  final bool system;
  final String? replyToId;
  final DateTime? pinnedAt;
  final YapinWebhookInfo? webhook;
  final List<YapinEmbed> embeds;
  final List<YapinComponentRow> components;
  final List<Map<String, dynamic>> rawComponents;
  final MessageSendStatus sendStatus;
  final String? errorMessage;

  bool get isEdited => editedAt != null;
  bool get hasAttachment =>
      attachmentPath != null && attachmentPath!.isNotEmpty;
  bool get isVoiceMessage =>
      voiceSecs != null &&
      voiceSecs! > 0 &&
      (hasAttachment || localAttachmentPath != null);

  bool get isImageAttachment {
    final path = (attachmentPath ?? '').toLowerCase();
    final name = (attachmentName ?? '').toLowerCase();
    const exts = <String>['.png', '.jpg', '.jpeg', '.gif', '.webp', '.avif'];
    return exts.any((ext) => path.endsWith(ext) || name.endsWith(ext));
  }

  YapinMessage copyWith({
    String? content,
    DateTime? editedAt,
    DateTime? pinnedAt,
    bool clearPinned = false,
    MessageSendStatus? sendStatus,
    double? uploadProgress,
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
      localAttachmentPath: localAttachmentPath,
      localAttachmentMime: localAttachmentMime,
      uploadProgress: uploadProgress ?? this.uploadProgress,
      voiceSecs: voiceSecs,
      voiceWave: voiceWave,
      system: system,
      replyToId: replyToId,
      pinnedAt: clearPinned ? null : (pinnedAt ?? this.pinnedAt),
      webhook: webhook,
      embeds: embeds,
      components: components,
      rawComponents: rawComponents,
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
    final rawVoiceSecs = json['voice_secs'];

    final embedsList = json['embeds'] is List
        ? (json['embeds'] as List)
              .whereType<Map>()
              .map((e) => YapinEmbed.fromJson(Map<String, dynamic>.from(e)))
              .toList()
        : const <YapinEmbed>[];

    final rawComps = json['components'] is List
        ? (json['components'] as List)
              .whereType<Map>()
              .map((c) => Map<String, dynamic>.from(c))
              .toList()
        : const <Map<String, dynamic>>[];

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
      voiceSecs: rawVoiceSecs is num ? rawVoiceSecs.toDouble() : null,
      voiceWave: json['voice_wave'] is String
          ? json['voice_wave'] as String
          : null,
      system: json['system'] == true,
      replyToId: json['reply_to_id'] is String
          ? json['reply_to_id'] as String
          : null,
      pinnedAt: json['pinned_at'] is String
          ? DateTime.tryParse(json['pinned_at'] as String)?.toUtc()
          : null,
      webhook: json['webhook'] is Map
          ? YapinWebhookInfo.fromJson(
              Map<String, dynamic>.from(json['webhook'] as Map),
            )
          : null,
      embeds: embedsList,
      components: YapinComponentRow.parseList(json['components']),
      rawComponents: rawComps,
    );
  }
}

/// Ephemeral/follow-up reply emitted after pressing a bot component button.
class YapinInteractionReply {
  const YapinInteractionReply({
    required this.id,
    required this.interactionId,
    this.content = '',
    this.embeds = const <YapinEmbed>[],
    this.rawComponents = const <Map<String, dynamic>>[],
    this.ephemeral = true,
    this.botName,
    this.createdAt,
  });

  final String id;
  final String interactionId;
  final String content;
  final List<YapinEmbed> embeds;
  final List<Map<String, dynamic>> rawComponents;
  final bool ephemeral;
  final String? botName;
  final DateTime? createdAt;

  factory YapinInteractionReply.fromJson(Map<String, dynamic> json) {
    final embeds = json['embeds'] is List
        ? (json['embeds'] as List)
              .whereType<Map>()
              .map((e) => YapinEmbed.fromJson(Map<String, dynamic>.from(e)))
              .toList()
        : const <YapinEmbed>[];
    final rawComps = json['components'] is List
        ? (json['components'] as List)
              .whereType<Map>()
              .map((c) => Map<String, dynamic>.from(c))
              .toList()
        : const <Map<String, dynamic>>[];
    return YapinInteractionReply(
      id: (json['id'] ?? '').toString(),
      interactionId: (json['interaction_id'] ?? '').toString(),
      content: (json['content'] ?? '').toString(),
      embeds: embeds,
      rawComponents: rawComps,
      ephemeral: json['ephemeral'] != false,
      botName: json['bot_name'] is String ? json['bot_name'] as String : null,
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)?.toUtc()
          : null,
    );
  }
}

/// Single option in a [YapinPoll].
class YapinPollOption {
  const YapinPollOption({
    required this.id,
    required this.text,
    this.emoji,
    this.votes = 0,
    this.mine = false,
  });

  final String id;
  final String text;
  final String? emoji;
  final int votes;
  final bool mine;

  YapinPollOption copyWith({int? votes, bool? mine}) {
    return YapinPollOption(
      id: id,
      text: text,
      emoji: emoji,
      votes: votes ?? this.votes,
      mine: mine ?? this.mine,
    );
  }

  factory YapinPollOption.fromJson(Map<String, dynamic> json) {
    return YapinPollOption(
      id: (json['id'] ?? '').toString(),
      text: (json['text'] ?? json['label'] ?? '').toString(),
      emoji: json['emoji'] is String ? json['emoji'] as String : null,
      votes: json['votes'] is num
          ? (json['votes'] as num).toInt()
          : (json['count'] is num ? (json['count'] as num).toInt() : 0),
      mine: json['mine'] == true || json['voted'] == true,
    );
  }
}

/// Poll metadata from `polls` + live counts from `poll_view`.
class YapinPoll {
  const YapinPoll({
    required this.id,
    required this.messageId,
    required this.channelId,
    required this.question,
    this.options = const <YapinPollOption>[],
    this.multi = false,
    this.closesAt,
    this.quiz = false,
    this.anonymous = false,
  });

  final String id;
  final String messageId;
  final String channelId;
  final String question;
  final List<YapinPollOption> options;
  final bool multi;
  final DateTime? closesAt;
  final bool quiz;
  final bool anonymous;

  int get totalVotes => options.fold<int>(0, (sum, o) => sum + o.votes);

  bool get isClosed =>
      closesAt != null && DateTime.now().toUtc().isAfter(closesAt!);

  YapinPoll copyWith({List<YapinPollOption>? options}) {
    return YapinPoll(
      id: id,
      messageId: messageId,
      channelId: channelId,
      question: question,
      options: options ?? this.options,
      multi: multi,
      closesAt: closesAt,
      quiz: quiz,
      anonymous: anonymous,
    );
  }

  factory YapinPoll.fromJson(
    Map<String, dynamic> json, {
    Map<String, dynamic>? view,
  }) {
    final rawOptions = view?['options'] ?? json['options'];
    final countsMap = <String, int>{};
    if (view?['counts'] is Map) {
      (view!['counts'] as Map).forEach((k, v) {
        if (v is num) countsMap[k.toString()] = v.toInt();
      });
    }
    final myVotes = <String>{};
    final rawMine = view?['my_votes'] ?? view?['mine'];
    if (rawMine is List) {
      for (final item in rawMine) {
        myVotes.add(item.toString());
      }
    }

    final parsedOptions = <YapinPollOption>[];
    if (rawOptions is List) {
      for (var i = 0; i < rawOptions.length; i++) {
        final item = rawOptions[i];
        if (item is Map) {
          final map = Map<String, dynamic>.from(item);
          final opt = YapinPollOption.fromJson(map);
          final optId = opt.id.isNotEmpty ? opt.id : '$i';
          parsedOptions.add(
            YapinPollOption(
              id: optId,
              text: opt.text,
              emoji: opt.emoji,
              votes: countsMap[optId] ?? opt.votes,
              mine: myVotes.contains(optId) || opt.mine,
            ),
          );
        } else if (item is String) {
          final optId = '$i';
          parsedOptions.add(
            YapinPollOption(
              id: optId,
              text: item,
              votes: countsMap[optId] ?? 0,
              mine: myVotes.contains(optId),
            ),
          );
        }
      }
    }

    return YapinPoll(
      id: (json['id'] ?? view?['id'] ?? '').toString(),
      messageId: (json['message_id'] ?? view?['message_id'] ?? '').toString(),
      channelId: (json['channel_id'] ?? view?['channel_id'] ?? '').toString(),
      question: (json['question'] ?? view?['question'] ?? '').toString(),
      options: parsedOptions,
      multi: json['multi'] == true || view?['multi'] == true,
      closesAt: json['closes_at'] is String
          ? DateTime.tryParse(json['closes_at'] as String)?.toUtc()
          : (view?['closes_at'] is String
                ? DateTime.tryParse(view!['closes_at'] as String)?.toUtc()
                : null),
      quiz: json['quiz'] == true || view?['quiz'] == true,
      anonymous: json['anonymous'] == true || view?['anonymous'] == true,
    );
  }
}
