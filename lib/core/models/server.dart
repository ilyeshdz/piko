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
    this.partnerSince,
    this.discoverable = false,
    this.tag,
    this.rulesChannelId,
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
  final DateTime? partnerSince;
  final bool discoverable;
  final String? tag;
  final String? rulesChannelId;

  bool get isPartner => partnerSince != null;

  String get initials {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'S';
    final words =
        trimmed.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.length >= 2) {
      return '${words[0][0]}${words[1][0]}'.toUpperCase();
    }
    return trimmed.substring(0, trimmed.length >= 2 ? 2 : 1).toUpperCase();
  }

  YapinServer copyWith({
    String? name,
    String? description,
  }) {
    return YapinServer(
      id: id,
      name: name ?? this.name,
      ownerId: ownerId,
      iconPath: iconPath,
      bannerPath: bannerPath,
      bannerX: bannerX,
      bannerY: bannerY,
      bannerZoom: bannerZoom,
      description: description ?? this.description,
      memberCount: memberCount,
      createdAt: createdAt,
      partnerSince: partnerSince,
      discoverable: discoverable,
      tag: tag,
      rulesChannelId: rulesChannelId,
    );
  }

  factory YapinServer.fromJson(Map<String, dynamic> json) {
    final rawCount = json['member_count'];
    final bx = json['banner_x'];
    final by = json['banner_y'];
    final bz = json['banner_zoom'];
    return YapinServer(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Untitled Server').toString(),
      ownerId: (json['owner_id'] ?? '').toString(),
      iconPath:
          json['icon_path'] is String ? json['icon_path'] as String : null,
      bannerPath:
          json['banner_path'] is String ? json['banner_path'] as String : null,
      bannerX: bx is num ? bx.toDouble() : 50,
      bannerY: by is num ? by.toDouble() : 50,
      bannerZoom: bz is num ? bz.toDouble() : 1.0,
      description: (json['description'] ?? '').toString(),
      memberCount: rawCount is num ? rawCount.toInt() : 0,
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)?.toUtc()
          : null,
      partnerSince: json['partner_since'] is String
          ? DateTime.tryParse(json['partner_since'] as String)?.toUtc()
          : null,
      discoverable: json['discoverable'] == true,
      tag: json['tag'] is String ? json['tag'] as String : null,
      rulesChannelId: json['rules_channel_id'] is String
          ? json['rules_channel_id'] as String
          : null,
    );
  }
}

/// Role definition from Yapin's `roles` table.
class YapinRole {
  const YapinRole({
    required this.id,
    required this.serverId,
    required this.name,
    this.color,
    this.position = 0,
  });

  final String id;
  final String serverId;
  final String name;
  final String? color;
  final int position;

  factory YapinRole.fromJson(Map<String, dynamic> json) {
    final rawPos = json['position'];
    return YapinRole(
      id: (json['id'] ?? '').toString(),
      serverId: (json['server_id'] ?? '').toString(),
      name: (json['name'] ?? 'Role').toString(),
      color: json['color'] is String ? json['color'] as String : null,
      position: rawPos is num ? rawPos.toInt() : 0,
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
      'color': color,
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
