/// Server (community) row from Yapin's `servers` table.
class YapinServer {
  const YapinServer({
    required this.id,
    required this.name,
    required this.ownerId,
    this.iconPath,
    this.bannerPath,
    this.description = '',
    this.memberCount = 0,
    this.createdAt,
  });

  final String id;
  final String name;
  final String ownerId;
  final String? iconPath;
  final String? bannerPath;
  final String description;
  final int memberCount;
  final DateTime? createdAt;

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

  factory YapinServer.fromJson(Map<String, dynamic> json) {
    final rawCount = json['member_count'];
    return YapinServer(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Untitled Server').toString(),
      ownerId: (json['owner_id'] ?? '').toString(),
      iconPath:
          json['icon_path'] is String ? json['icon_path'] as String : null,
      bannerPath:
          json['banner_path'] is String ? json['banner_path'] as String : null,
      description: (json['description'] ?? '').toString(),
      memberCount: rawCount is num ? rawCount.toInt() : 0,
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)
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
