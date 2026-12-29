/// Custom server/global emoji row from Yapin's `emojis` table or
/// `emojis_by_ids` RPC.
class YapinEmoji {
  const YapinEmoji({
    required this.id,
    required this.name,
    required this.path,
    this.animated = false,
    this.serverId,
  });

  final String id;
  final String name;
  final String path;
  final bool animated;
  final String? serverId;

  Map<String, dynamic> toCacheJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'path': path,
      'animated': animated,
      if (serverId != null) 'server_id': serverId,
    };
  }

  factory YapinEmoji.fromJson(Map<String, dynamic> json) {
    return YapinEmoji(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'emoji').toString(),
      path: (json['path'] ?? '').toString(),
      animated: json['animated'] == true,
      serverId: json['server_id'] is String ? json['server_id'] as String : null,
    );
  }
}

/// Preview metadata returned by Yapin's `invite_card` RPC.
class YapinInviteCard {
  const YapinInviteCard({
    required this.code,
    required this.serverId,
    required this.name,
    this.iconPath,
    this.bannerPath,
    this.memberCount = 0,
    this.onlineCount = 0,
    this.alreadyMember = false,
    this.partner = false,
  });

  final String code;
  final String serverId;
  final String name;
  final String? iconPath;
  final String? bannerPath;
  final int memberCount;
  final int onlineCount;
  final bool alreadyMember;
  final bool partner;

  YapinInviteCard copyWith({bool? alreadyMember}) {
    return YapinInviteCard(
      code: code,
      serverId: serverId,
      name: name,
      iconPath: iconPath,
      bannerPath: bannerPath,
      memberCount: memberCount,
      onlineCount: onlineCount,
      alreadyMember: alreadyMember ?? this.alreadyMember,
      partner: partner,
    );
  }

  factory YapinInviteCard.fromJson(String code, Map<String, dynamic> json) {
    return YapinInviteCard(
      code: code,
      serverId: (json['server_id'] ?? '').toString(),
      name: (json['name'] ?? 'Server').toString(),
      iconPath: json['icon_path'] is String ? json['icon_path'] as String : null,
      bannerPath:
          json['banner_path'] is String ? json['banner_path'] as String : null,
      memberCount:
          json['member_count'] is num ? (json['member_count'] as num).toInt() : 0,
      onlineCount:
          json['online_count'] is num ? (json['online_count'] as num).toInt() : 0,
      alreadyMember: json['already_member'] == true,
      partner: json['partner'] == true,
    );
  }
}
