/// User profile row returned by Yapin's `bootstrap_*` and `channel_messages`
/// RPCs.
class YapinProfile {
  const YapinProfile({
    required this.id,
    required this.username,
    this.displayName,
    this.bio = '',
    this.avatarPath,
    this.bannerPath,
    this.customStatus,
    this.pronouns,
    this.accentColor,
    this.discriminator,
    this.createdAt,
    this.badges = const <String>[],
    this.serverOrder = const <String>[],
  });

  final String id;
  final String username;
  final String? displayName;
  final String bio;
  final String? avatarPath;
  final String? bannerPath;
  final String? customStatus;
  final String? pronouns;
  final String? accentColor;
  final String? discriminator;
  final DateTime? createdAt;
  final List<String> badges;
  final List<String> serverOrder;

  String get effectiveName {
    final display = displayName?.trim();
    if (display != null && display.isNotEmpty) return display;
    return username;
  }

  String get handle {
    if (discriminator != null && discriminator!.isNotEmpty) {
      return '$username#$discriminator';
    }
    return username;
  }

  String get initials {
    final name = effectiveName.trim();
    if (name.isEmpty) return '?';
    final parts = name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.substring(0, name.length >= 2 ? 2 : 1).toUpperCase();
  }

  YapinProfile copyWith({
    String? displayName,
    String? bio,
    String? customStatus,
    String? pronouns,
    String? accentColor,
  }) {
    return YapinProfile(
      id: id,
      username: username,
      displayName: displayName ?? this.displayName,
      bio: bio ?? this.bio,
      avatarPath: avatarPath,
      bannerPath: bannerPath,
      customStatus: customStatus ?? this.customStatus,
      pronouns: pronouns ?? this.pronouns,
      accentColor: accentColor ?? this.accentColor,
      discriminator: discriminator,
      createdAt: createdAt,
      badges: badges,
      serverOrder: serverOrder,
    );
  }

  factory YapinProfile.fromJson(Map<String, dynamic> json) {
    return YapinProfile(
      id: (json['id'] ?? '').toString(),
      username: (json['username'] ?? 'unknown').toString(),
      displayName: json['display_name'] is String
          ? json['display_name'] as String
          : null,
      bio: (json['bio'] ?? '').toString(),
      avatarPath: json['avatar_path'] is String
          ? json['avatar_path'] as String
          : null,
      bannerPath: json['banner_path'] is String
          ? json['banner_path'] as String
          : null,
      customStatus: json['custom_status'] is String
          ? json['custom_status'] as String
          : null,
      pronouns:
          json['pronouns'] is String ? json['pronouns'] as String : null,
      accentColor: json['accent_color'] is String
          ? json['accent_color'] as String
          : null,
      discriminator: json['discriminator'] is String
          ? json['discriminator'] as String
          : null,
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)?.toUtc()
          : null,
      badges: json['badges'] is List
          ? (json['badges'] as List).whereType<String>().toList()
          : const <String>[],
      serverOrder: json['server_order'] is List
          ? (json['server_order'] as List).whereType<String>().toList()
          : const <String>[],
    );
  }

  Map<String, dynamic> toCacheJson() {
    return <String, dynamic>{
      'id': id,
      'username': username,
      if (displayName != null) 'display_name': displayName,
      'bio': bio,
      if (avatarPath != null) 'avatar_path': avatarPath,
      if (bannerPath != null) 'banner_path': bannerPath,
      if (customStatus != null) 'custom_status': customStatus,
      if (pronouns != null) 'pronouns': pronouns,
      if (accentColor != null) 'accent_color': accentColor,
      if (discriminator != null) 'discriminator': discriminator,
      if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
      'badges': badges,
      'server_order': serverOrder,
    };
  }
}
