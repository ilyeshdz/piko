import '../utils/text_initials.dart';

/// Server (community) row from Yapin's `servers` table.
class YapinServer {
  const YapinServer({
    required this.id,
    required this.name,
    required this.ownerId,
    this.iconPath,
    this.bannerPath,
    this.bannerX = 50,
    this.bannerY = 50,
    this.bannerZoom = 1.0,
    this.description = '',
    this.memberCount = 0,
    this.createdAt,
    this.deletedAt,
    this.partnerSince,
    this.discoverable = true,
    this.tag,
    this.rulesChannelId,
    this.everyonePerms = const <String, dynamic>{},
    this.verificationLevel = 0,
    this.joinApply = false,
    this.joinQuestions = const <String>[],
    this.tags = const <String>[],
    this.links = const <ServerLink>[],
  });

  final String id;
  final String name;
  final String ownerId;
  final String? iconPath;
  final String? bannerPath;
  final double bannerX;
  final double bannerY;
  final double bannerZoom;
  final String description;
  final int memberCount;
  final DateTime? createdAt;

  /// Yapin keeps deleted servers in the trash for a short recovery window.
  /// They remain in bootstrap responses during that window.
  final DateTime? deletedAt;
  final DateTime? partnerSince;
  final bool discoverable;
  final String? tag;
  final String? rulesChannelId;
  final Map<String, dynamic> everyonePerms;
  final int verificationLevel;
  final bool joinApply;
  final List<String> joinQuestions;

  /// Discovery tags (Yapin allows at most [maxDiscoveryTags]).
  final List<String> tags;

  /// Links shown at the top of the channel list (at most [maxLinks]).
  final List<ServerLink> links;

  static const int maxDiscoveryTags = 5;
  static const int maxLinks = 5;
  static const int maxDescriptionLength = 300;
  static const int minMembersForDiscovery = 5;

  bool get isPartner => partnerSince != null;

  String get initials => extractInitials(name, fallback: 'S');

  YapinServer copyWith({
    String? name,
    String? ownerId,
    Object? iconPath = _serverSentinel,
    Object? bannerPath = _serverSentinel,
    double? bannerX,
    double? bannerY,
    double? bannerZoom,
    String? description,
    bool? discoverable,
    Object? rulesChannelId = _serverSentinel,
    Map<String, dynamic>? everyonePerms,
    int? verificationLevel,
    bool? joinApply,
    List<String>? joinQuestions,
    List<String>? tags,
    List<ServerLink>? links,
  }) {
    return YapinServer(
      id: id,
      name: name ?? this.name,
      ownerId: ownerId ?? this.ownerId,
      iconPath: identical(iconPath, _serverSentinel)
          ? this.iconPath
          : iconPath as String?,
      bannerPath: identical(bannerPath, _serverSentinel)
          ? this.bannerPath
          : bannerPath as String?,
      bannerX: bannerX ?? this.bannerX,
      bannerY: bannerY ?? this.bannerY,
      bannerZoom: bannerZoom ?? this.bannerZoom,
      description: description ?? this.description,
      memberCount: memberCount,
      createdAt: createdAt,
      deletedAt: deletedAt,
      partnerSince: partnerSince,
      discoverable: discoverable ?? this.discoverable,
      tag: tag,
      rulesChannelId: identical(rulesChannelId, _serverSentinel)
          ? this.rulesChannelId
          : rulesChannelId as String?,
      everyonePerms: everyonePerms ?? this.everyonePerms,
      verificationLevel: verificationLevel ?? this.verificationLevel,
      joinApply: joinApply ?? this.joinApply,
      joinQuestions: joinQuestions ?? this.joinQuestions,
      tags: tags ?? this.tags,
      links: links ?? this.links,
    );
  }

  factory YapinServer.fromJson(Map<String, dynamic> json) {
    final rawCount = json['member_count'];
    final bx = json['banner_x'];
    final by = json['banner_y'];
    final bz = json['banner_zoom'];
    final rawVerif = json['verification_level'];
    return YapinServer(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Untitled Server').toString(),
      ownerId: (json['owner_id'] ?? '').toString(),
      iconPath: json['icon_path'] is String
          ? json['icon_path'] as String
          : null,
      bannerPath: json['banner_path'] is String
          ? json['banner_path'] as String
          : null,
      bannerX: bx is num ? bx.toDouble() : 50,
      bannerY: by is num ? by.toDouble() : 50,
      bannerZoom: bz is num ? bz.toDouble() : 1.0,
      description: (json['description'] ?? '').toString(),
      memberCount: rawCount is num ? rawCount.toInt() : 0,
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)?.toUtc()
          : null,
      deletedAt: json['deleted_at'] is String
          ? DateTime.tryParse(json['deleted_at'] as String)?.toUtc()
          : null,
      partnerSince: json['partner_since'] is String
          ? DateTime.tryParse(json['partner_since'] as String)?.toUtc()
          : null,
      discoverable: json['discoverable'] != false,
      tag: json['tag'] is String ? json['tag'] as String : null,
      rulesChannelId: json['rules_channel_id'] is String
          ? json['rules_channel_id'] as String
          : null,
      everyonePerms: json['everyone_perms'] is Map
          ? Map<String, dynamic>.from(json['everyone_perms'] as Map)
          : const <String, dynamic>{},
      verificationLevel: rawVerif is num ? rawVerif.toInt() : 0,
      joinApply: json['join_apply'] == true,
      joinQuestions: _stringList(json['join_questions']),
      tags: _stringList(json['tags']),
      links: json['links'] is List
          ? <ServerLink>[
              for (final raw in json['links'] as List)
                if (raw is Map && ServerLink.tryParse(raw) != null)
                  ServerLink.tryParse(raw)!,
            ]
          : const <ServerLink>[],
    );
  }
}

List<String> _stringList(Object? raw) => raw is List
    ? <String>[
        for (final item in raw)
          if (item != null && item.toString().trim().isNotEmpty)
            item.toString(),
      ]
    : const <String>[];

/// A labelled external link configured on a server (`servers.links`).
class ServerLink {
  const ServerLink({required this.label, required this.url});

  static const int maxLabelLength = 40;
  static const int maxUrlLength = 200;

  final String label;
  final String url;

  static ServerLink? tryParse(Map<dynamic, dynamic> raw) {
    final url = (raw['url'] ?? '').toString().trim();
    if (url.isEmpty) return null;
    return ServerLink(label: (raw['label'] ?? '').toString().trim(), url: url);
  }

  /// Returns a normalised `https://` URL, or `null` when [input] is not a
  /// valid web address.
  static String? normalizeUrl(String input) {
    var value = input.trim();
    if (value.isEmpty || value.length > maxUrlLength) return null;
    if (!value.contains('://')) value = 'https://$value';
    final uri = Uri.tryParse(value);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        !uri.host.contains('.')) {
      return null;
    }
    return uri.toString();
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'label': label,
    'url': url,
  };

  @override
  bool operator ==(Object other) =>
      other is ServerLink && other.label == label && other.url == url;

  @override
  int get hashCode => Object.hash(label, url);
}

/// Role definition from Yapin's `roles` table.
class YapinRole {
  const YapinRole({
    required this.id,
    required this.serverId,
    required this.name,
    this.color,
    this.color2,
    this.position = 0,
    this.manageServer = false,
    this.manageMessages = false,
    this.mentionable = false,
    this.auto = false,
    this.autoMode,
    this.perms = const <String, dynamic>{},
  });

  final String id;
  final String serverId;
  final String name;
  final String? color;
  final String? color2;
  final int position;
  final bool manageServer;
  final bool manageMessages;
  final bool mentionable;
  final bool auto;
  final String? autoMode;
  final Map<String, dynamic> perms;

  bool get isManualRole => !auto;

  YapinRole copyWith({
    String? name,
    String? color,
    bool clearColor = false,
    String? color2,
    bool clearColor2 = false,
    int? position,
    bool? manageServer,
    bool? manageMessages,
    bool? mentionable,
    bool? auto,
    String? autoMode,
    Map<String, dynamic>? perms,
  }) {
    final nextAuto = auto ?? this.auto;
    final nextAutoMode =
        autoMode ??
        ((auto != null && auto != this.auto && this.autoMode != null)
            ? (auto ? 'join' : 'none')
            : this.autoMode);
    return YapinRole(
      id: id,
      serverId: serverId,
      name: name ?? this.name,
      color: clearColor ? null : (color ?? this.color),
      color2: clearColor2 ? null : (color2 ?? this.color2),
      position: position ?? this.position,
      manageServer: manageServer ?? this.manageServer,
      manageMessages: manageMessages ?? this.manageMessages,
      mentionable: mentionable ?? this.mentionable,
      auto: nextAuto,
      autoMode: nextAutoMode,
      perms: perms ?? this.perms,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'name': name,
      'color': color,
      'color2': color2,
      'position': position,
      'manage_server': manageServer,
      'manage_messages': manageMessages,
      'mentionable': mentionable,
      'auto': autoMode ?? auto,
      'perms': perms,
    };
  }

  factory YapinRole.fromJson(Map<String, dynamic> json) {
    final rawPos = json['position'];
    final rawAuto = json['auto'];
    String? autoMode;
    var isAuto = false;
    if (rawAuto is String) {
      autoMode = rawAuto;
      final normalized = rawAuto.trim().toLowerCase();
      isAuto = normalized.isNotEmpty && normalized != 'none';
    } else if (rawAuto is bool) {
      isAuto = rawAuto;
    }
    return YapinRole(
      id: (json['id'] ?? '').toString(),
      serverId: (json['server_id'] ?? '').toString(),
      name: (json['name'] ?? 'Role').toString(),
      color: json['color'] is String ? json['color'] as String : null,
      color2: json['color2'] is String ? json['color2'] as String : null,
      position: rawPos is num ? rawPos.toInt() : 0,
      manageServer: json['manage_server'] == true,
      manageMessages: json['manage_messages'] == true,
      mentionable: json['mentionable'] == true,
      auto: isAuto,
      autoMode: autoMode,
      perms: json['perms'] is Map
          ? Map<String, dynamic>.from(json['perms'] as Map)
          : const <String, dynamic>{},
    );
  }
}

/// Active ban entry from `server_bans`.
class YapinServerBan {
  const YapinServerBan({
    required this.serverId,
    required this.userId,
    this.reason,
    this.bannedBy,
    this.createdAt,
  });

  final String serverId;
  final String userId;
  final String? reason;
  final String? bannedBy;
  final DateTime? createdAt;

  factory YapinServerBan.fromJson(Map<String, dynamic> json) {
    return YapinServerBan(
      serverId: (json['server_id'] ?? '').toString(),
      userId: (json['user_id'] ?? '').toString(),
      reason: json['reason'] is String ? json['reason'] as String : null,
      bannedBy: json['banned_by'] is String
          ? json['banned_by'] as String
          : null,
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)?.toUtc()
          : null,
    );
  }
}

/// Timeout entry from `server_timeouts`.
class YapinServerTimeout {
  const YapinServerTimeout({
    required this.serverId,
    required this.userId,
    required this.until,
    this.reason,
    this.by,
    this.createdAt,
  });

  final String serverId;
  final String userId;
  final DateTime until;
  final String? reason;
  final String? by;
  final DateTime? createdAt;

  bool get isActive => until.isAfter(DateTime.now().toUtc());

  factory YapinServerTimeout.fromJson(Map<String, dynamic> json) {
    final rawUntil = json['until'] ?? json['expires_at'];
    return YapinServerTimeout(
      serverId: (json['server_id'] ?? '').toString(),
      userId: (json['user_id'] ?? '').toString(),
      until: rawUntil is String
          ? (DateTime.tryParse(rawUntil)?.toUtc() ?? DateTime.now().toUtc())
          : DateTime.now().toUtc(),
      reason: (json['why'] ?? json['reason']) is String
          ? (json['why'] ?? json['reason']) as String
          : null,
      by: json['by'] is String ? json['by'] as String : null,
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)?.toUtc()
          : null,
    );
  }
}

/// Server audit log entry from `audit_log`.
class YapinAuditEntry {
  const YapinAuditEntry({
    required this.id,
    required this.serverId,
    required this.actorId,
    required this.action,
    this.targetId,
    this.details,
    this.createdAt,
  });

  final String id;
  final String serverId;
  final String actorId;
  final String action;
  final String? targetId;
  final String? details;
  final DateTime? createdAt;

  factory YapinAuditEntry.fromJson(Map<String, dynamic> json) {
    final rawDetails = json['details'] ?? json['meta'];
    String? detailsText;
    if (rawDetails is String) {
      detailsText = rawDetails;
    } else if (rawDetails is Map && rawDetails.isNotEmpty) {
      detailsText = rawDetails.entries
          .map((e) => '${e.key}: ${e.value}')
          .join(', ');
    }
    return YapinAuditEntry(
      id: (json['id'] ?? '').toString(),
      serverId: (json['server_id'] ?? '').toString(),
      actorId: (json['actor_id'] ?? json['by'] ?? '').toString(),
      action: (json['action'] ?? 'event').toString(),
      targetId: json['target_id'] is String
          ? json['target_id'] as String
          : null,
      details: detailsText,
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)?.toUtc()
          : null,
    );
  }
}

/// Invite link row from `invites`.
class YapinServerInvite {
  const YapinServerInvite({
    required this.code,
    required this.serverId,
    this.createdBy,
    this.createdAt,
    this.uses = 0,
    this.vanity = false,
    this.skipApply = false,
  });

  final String code;
  final String serverId;
  final String? createdBy;
  final DateTime? createdAt;
  final int uses;
  final bool vanity;
  final bool skipApply;

  String get url => 'https://www.yapin.gg/invite/$code';

  factory YapinServerInvite.fromJson(Map<String, dynamic> json) {
    final rawUses = json['uses'];
    return YapinServerInvite(
      code: (json['code'] ?? '').toString(),
      serverId: (json['server_id'] ?? '').toString(),
      createdBy: json['created_by'] is String
          ? json['created_by'] as String
          : null,
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)?.toUtc()
          : null,
      uses: rawUses is num ? rawUses.toInt() : 0,
      vanity: json['vanity'] == true,
      skipApply: json['skip_apply'] == true,
    );
  }
}

/// Channel category row from Yapin's `channel_categories` table.
class ChannelCategory {
  const ChannelCategory({
    required this.id,
    required this.serverId,
    required this.name,
    required this.position,
  });

  final String id;
  final String serverId;
  final String name;
  final int position;

  factory ChannelCategory.fromJson(Map<String, dynamic> json) {
    final rawPos = json['position'];
    return ChannelCategory(
      id: (json['id'] ?? '').toString(),
      serverId: (json['server_id'] ?? '').toString(),
      name: (json['name'] ?? 'Category').toString(),
      position: rawPos is num ? rawPos.toInt() : 0,
    );
  }
}

/// Backend-persisted server folder from Yapin's `user_server_folders` table.
class YapinServerFolder {
  const YapinServerFolder({
    required this.id,
    this.name,
    this.color,
    required this.serverIds,
  });

  final String id;
  final String? name;
  final String? color;
  final List<String> serverIds;

  YapinServerFolder copyWith({
    String? name,
    String? color,
    List<String>? serverIds,
  }) {
    return YapinServerFolder(
      id: id,
      name: name ?? this.name,
      color: color ?? this.color,
      serverIds: serverIds ?? this.serverIds,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'color': color?.toLowerCase(),
      'servers': serverIds,
    };
  }

  factory YapinServerFolder.fromJson(Map<String, dynamic> json) {
    final rawServers = json['servers'];
    return YapinServerFolder(
      id: (json['id'] ?? '').toString(),
      name: json['name'] is String && (json['name'] as String).trim().isNotEmpty
          ? (json['name'] as String).trim()
          : null,
      color: json['color'] is String ? json['color'] as String : null,
      serverIds: rawServers is List
          ? rawServers.whereType<String>().toList()
          : const <String>[],
    );
  }
}

const Object _serverSentinel = Object();
