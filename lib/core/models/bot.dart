/// A publicly listed Yapin community bot.
class YapinCommunityBot {
  const YapinCommunityBot({
    required this.id,
    required this.name,
    this.description = '',
    this.ownerName = '',
    this.avatarPath,
    this.category = 'Other',
    this.serverCount = 0,
    this.supportInvite,
  });

  final String id;
  final String name;
  final String description;
  final String ownerName;
  final String? avatarPath;
  final String category;
  final int serverCount;
  final String? supportInvite;

  factory YapinCommunityBot.fromJson(Map<String, dynamic> json) {
    final count = json['servers'];
    final avatar = json['avatar_path'];
    final supportInvite = json['support_invite'];
    return YapinCommunityBot(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Bot').toString(),
      description: (json['description'] ?? '').toString(),
      ownerName: (json['owner_name'] ?? '').toString(),
      avatarPath: avatar is String && avatar.isNotEmpty ? avatar : null,
      category: (json['category'] ?? 'Other').toString(),
      serverCount: count is num ? count.toInt() : int.tryParse('$count') ?? 0,
      supportInvite: supportInvite is String && supportInvite.isNotEmpty
          ? supportInvite
          : null,
    );
  }
}

/// A bot's enablement and JSON configuration for one server.
class YapinServerBot {
  const YapinServerBot({
    required this.bot,
    this.enabled = false,
    this.config = const <String, dynamic>{},
  });

  final String bot;
  final bool enabled;
  final Map<String, dynamic> config;

  factory YapinServerBot.fromJson(Map<String, dynamic> json) {
    final rawConfig = json['config'];
    return YapinServerBot(
      bot: (json['bot'] ?? '').toString(),
      enabled: json['enabled'] == true,
      config: rawConfig is Map
          ? Map<String, dynamic>.from(rawConfig)
          : const <String, dynamic>{},
    );
  }
}

/// A server where the current user can add a community bot.
class YapinBotServerTarget {
  const YapinBotServerTarget({
    required this.id,
    required this.name,
    this.iconPath,
    this.added = false,
  });

  final String id;
  final String name;
  final String? iconPath;
  final bool added;

  factory YapinBotServerTarget.fromJson(Map<String, dynamic> json) {
    final icon = json['icon_path'];
    return YapinBotServerTarget(
      id: (json['id'] ?? json['server_id'] ?? '').toString(),
      name: (json['name'] ?? 'Server').toString(),
      iconPath: icon is String && icon.isNotEmpty ? icon : null,
      added: json['added'] == true,
    );
  }
}
