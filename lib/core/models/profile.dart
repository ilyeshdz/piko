import '../utils/text_initials.dart';

const Object _styleSentinel = Object();
const Object _profileSentinel = Object();

class YapinChatStreak {
  const YapinChatStreak({this.current = 0, this.best = 0, this.lastDay});

  final int current;
  final int best;
  final String? lastDay;

  int get activeCount {
    if (current <= 0 || lastDay == null || lastDay!.isEmpty) return 0;
    final parsed = _parseDay(lastDay!);
    if (parsed == null) return 0;
    final today = DateTime.now().toUtc();
    final currentDay = DateTime.utc(today.year, today.month, today.day);
    final yesterday = currentDay.subtract(const Duration(days: 1));
    return parsed.isBefore(yesterday) ? 0 : current;
  }

  static DateTime? _parseDay(String raw) {
    final text = raw.trim();
    if (RegExp(r'^\d{8}$').hasMatch(text)) {
      final year = int.parse(text.substring(0, 4));
      final month = int.parse(text.substring(4, 6));
      final day = int.parse(text.substring(6, 8));
      return DateTime.utc(year, month, day);
    }
    return DateTime.tryParse(text)?.toUtc();
  }

  factory YapinChatStreak.fromJson(dynamic raw) {
    if (raw is! Map) return const YapinChatStreak();
    final data = Map<String, dynamic>.from(raw);
    final currentRaw = data['cur'] ?? data['current'];
    final bestRaw = data['best'];
    return YapinChatStreak(
      current: currentRaw is num
          ? currentRaw.toInt()
          : int.tryParse('$currentRaw') ?? 0,
      best: bestRaw is num ? bestRaw.toInt() : int.tryParse('$bestRaw') ?? 0,
      lastDay: data['last_day']?.toString(),
    );
  }
}

/// Typography, color, and animation styling stored in `profiles.name_style`.
///
/// Valid keys in the backend constraint: `f` (font enum), `c` (`#RRGGBB`),
/// optional `c2` (`#RRGGBB`, requires `c`), optional `a` (animation enum), and
/// optional `u` (Unix expiry timestamp in seconds or milliseconds).
class YapinNameStyle {
  const YapinNameStyle({
    this.font,
    this.color,
    this.color2,
    this.animation,
    this.animationUntil,
  });

  static const Set<String> validFonts = <String>{
    'rounded',
    'serif',
    'mono',
    'hand',
    'pixel',
    'display',
    'comic',
  };

  static const Set<String> validAnimations = <String>{
    'shimmer',
    'flow',
    'glow',
    'rainbow',
    'xmas',
  };

  static final RegExp _hex6 = RegExp(r'^#[0-9a-fA-F]{6}$');

  final String? font;
  final String? color;
  final String? color2;
  final String? animation;
  final int? animationUntil;

  bool get hasGradient => color != null && color2 != null;

  bool get isAnimationExpired {
    final until = animationUntil;
    if (until == null) return false;
    final expiryMs = until > 100000000000 ? until : until * 1000;
    return DateTime.now().toUtc().millisecondsSinceEpoch > expiryMs;
  }

  String? get effectiveAnimation {
    final anim = animation;
    if (anim == null || !validAnimations.contains(anim) || isAnimationExpired) {
      return null;
    }
    return anim;
  }

  bool get isEmpty =>
      font == null && color == null && color2 == null && animation == null;

  YapinNameStyle copyWith({
    Object? font = _styleSentinel,
    Object? color = _styleSentinel,
    Object? color2 = _styleSentinel,
    Object? animation = _styleSentinel,
    Object? animationUntil = _styleSentinel,
  }) {
    final nextColor = identical(color, _styleSentinel)
        ? this.color
        : color as String?;
    final rawColor2 = identical(color2, _styleSentinel)
        ? this.color2
        : color2 as String?;
    return YapinNameStyle(
      font: identical(font, _styleSentinel) ? this.font : font as String?,
      color: nextColor,
      color2: nextColor != null ? rawColor2 : null,
      animation: identical(animation, _styleSentinel)
          ? this.animation
          : animation as String?,
      animationUntil: identical(animationUntil, _styleSentinel)
          ? this.animationUntil
          : animationUntil as int?,
    );
  }

  factory YapinNameStyle.fromJson(Map<String, dynamic> json) {
    final rawFont = json['f']?.toString().trim().toLowerCase();
    final font = rawFont != null && validFonts.contains(rawFont)
        ? rawFont
        : null;
    final rawC = json['c']?.toString().trim();
    final color = rawC != null && _hex6.hasMatch(rawC) ? rawC : null;
    final rawC2 = json['c2']?.toString().trim();
    final color2 = color != null && rawC2 != null && _hex6.hasMatch(rawC2)
        ? rawC2
        : null;
    final rawAnim = json['a']?.toString().trim().toLowerCase();
    final normalizedAnim = rawAnim == 'shine' ? 'shimmer' : rawAnim;
    final animation =
        normalizedAnim != null && validAnimations.contains(normalizedAnim)
        ? normalizedAnim
        : null;
    final rawUntil = json['u'];
    final animationUntil = rawUntil is num ? rawUntil.toInt() : null;
    return YapinNameStyle(
      font: font,
      color: color,
      color2: color2,
      animation: animation,
      animationUntil: animationUntil,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (font != null) 'f': font,
      if (color != null) 'c': color,
      if (color != null && color2 != null) 'c2': color2,
      if (animation != null) 'a': animation,
      if (animationUntil != null) 'u': animationUntil,
    };
  }

  @override
  bool operator ==(Object other) {
    return other is YapinNameStyle &&
        other.font == font &&
        other.color == color &&
        other.color2 == color2 &&
        other.animation == animation &&
        other.animationUntil == animationUntil;
  }

  @override
  int get hashCode =>
      Object.hash(font, color, color2, animation, animationUntil);
}

/// External link entry stored in `profiles.links`.
class YapinProfileLink {
  const YapinProfileLink({required this.label, required this.url});

  final String label;
  final String url;

  static YapinProfileLink? tryParse(dynamic raw) {
    if (raw is String) {
      final url = raw.trim();
      if (url.isEmpty) return null;
      final host = Uri.tryParse(url)?.host;
      return YapinProfileLink(
        label: (host != null && host.isNotEmpty) ? host : url,
        url: url,
      );
    }
    if (raw is Map) {
      final url = (raw['url'] ?? raw['href'] ?? '').toString().trim();
      if (url.isEmpty) return null;
      final labelRaw = (raw['label'] ?? raw['title'] ?? raw['name'] ?? '')
          .toString()
          .trim();
      final host = Uri.tryParse(url)?.host;
      return YapinProfileLink(
        label: labelRaw.isNotEmpty
            ? labelRaw
            : ((host != null && host.isNotEmpty) ? host : url),
        url: url,
      );
    }
    return null;
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{'label': label, 'url': url};
  }
}

/// Mutual friend & server IDs returned by `rpc('mutuals', {other})`.
class YapinMutuals {
  const YapinMutuals({
    this.friendIds = const <String>[],
    this.serverIds = const <String>[],
  });

  final List<String> friendIds;
  final List<String> serverIds;

  factory YapinMutuals.fromJson(dynamic raw) {
    if (raw is! Map) return const YapinMutuals();
    final friends = raw['friends'] is List
        ? (raw['friends'] as List)
              .map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList()
        : const <String>[];
    final servers = raw['servers'] is List
        ? (raw['servers'] as List)
              .map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList()
        : const <String>[];
    return YapinMutuals(friendIds: friends, serverIds: servers);
  }
}

/// User profile row returned by Yapin's `bootstrap_*`, `channel_messages`, and
/// explicit granted-column `profiles` queries.
class YapinProfile {
  const YapinProfile({
    required this.id,
    required this.username,
    this.displayName,
    this.bio = '',
    this.avatarPath,
    this.bannerPath,
    this.bannerX,
    this.bannerY,
    this.bannerZoom,
    this.customStatus,
    this.pronouns,
    this.accentColor,
    this.accentColor2,
    this.discriminator,
    this.createdAt,
    this.badges = const <String>[],
    this.serverOrder = const <String>[],
    this.plusUntil,
    this.plusBadgeHidden = false,
    this.plusSince,
    this.verifiedAs,
    this.verifiedHidden = false,
    this.serverTag,
    this.tag,
    this.shownBadge,
    this.profileEffect,
    this.avatarDeco,
    this.nameStyle,
    this.nameBanner,
    this.accountLevel,
    this.chatStreak,
    this.giftsGiven = 0,
    this.links = const <YapinProfileLink>[],
  });

  final String id;
  final String username;
  final String? displayName;
  final String bio;
  final String? avatarPath;
  final String? bannerPath;
  final double? bannerX;
  final double? bannerY;
  final double? bannerZoom;
  final String? customStatus;
  final String? pronouns;
  final String? accentColor;
  final String? accentColor2;
  final String? discriminator;
  final DateTime? createdAt;
  final List<String> badges;
  final List<String> serverOrder;
  final DateTime? plusUntil;
  final bool plusBadgeHidden;
  final DateTime? plusSince;
  final String? verifiedAs;
  final bool verifiedHidden;
  final String? serverTag;
  final String? tag;
  final String? shownBadge;
  final String? profileEffect;
  final String? avatarDeco;
  final YapinNameStyle? nameStyle;
  final String? nameBanner;
  final int? accountLevel;
  final YapinChatStreak? chatStreak;
  final int giftsGiven;
  final List<YapinProfileLink> links;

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

  String get initials => extractInitials(effectiveName, fallback: '?');

  bool get isPlus =>
      plusUntil != null &&
      plusUntil!.isAfter(DateTime.now().toUtc()) &&
      !plusBadgeHidden;

  bool get isVerified =>
      verifiedAs != null && verifiedAs!.trim().isNotEmpty && !verifiedHidden;

  String? get effectiveTag {
    final primary = tag?.trim();
    if (primary != null && primary.isNotEmpty) return primary;
    final secondary = serverTag?.trim();
    if (secondary != null && secondary.isNotEmpty) return secondary;
    return null;
  }

  YapinProfile copyWith({
    String? displayName,
    String? bio,
    String? customStatus,
    String? pronouns,
    String? accentColor,
    Object? accentColor2 = _profileSentinel,
    Object? avatarPath = _profileSentinel,
    Object? bannerPath = _profileSentinel,
    Object? profileEffect = _profileSentinel,
    Object? avatarDeco = _profileSentinel,
    Object? nameStyle = _profileSentinel,
    Object? nameBanner = _profileSentinel,
    Object? chatStreak = _profileSentinel,
    List<YapinProfileLink>? links,
  }) {
    return YapinProfile(
      id: id,
      username: username,
      displayName: displayName ?? this.displayName,
      bio: bio ?? this.bio,
      avatarPath: identical(avatarPath, _profileSentinel)
          ? this.avatarPath
          : avatarPath as String?,
      bannerPath: identical(bannerPath, _profileSentinel)
          ? this.bannerPath
          : bannerPath as String?,
      bannerX: bannerX,
      bannerY: bannerY,
      bannerZoom: bannerZoom,
      customStatus: customStatus ?? this.customStatus,
      pronouns: pronouns ?? this.pronouns,
      accentColor: accentColor ?? this.accentColor,
      accentColor2: identical(accentColor2, _profileSentinel)
          ? this.accentColor2
          : accentColor2 as String?,
      discriminator: discriminator,
      createdAt: createdAt,
      badges: badges,
      serverOrder: serverOrder,
      plusUntil: plusUntil,
      plusBadgeHidden: plusBadgeHidden,
      plusSince: plusSince,
      verifiedAs: verifiedAs,
      verifiedHidden: verifiedHidden,
      serverTag: serverTag,
      tag: tag,
      shownBadge: shownBadge,
      profileEffect: identical(profileEffect, _profileSentinel)
          ? this.profileEffect
          : profileEffect as String?,
      avatarDeco: identical(avatarDeco, _profileSentinel)
          ? this.avatarDeco
          : avatarDeco as String?,
      nameStyle: identical(nameStyle, _profileSentinel)
          ? this.nameStyle
          : nameStyle as YapinNameStyle?,
      nameBanner: identical(nameBanner, _profileSentinel)
          ? this.nameBanner
          : nameBanner as String?,
      accountLevel: accountLevel,
      chatStreak: identical(chatStreak, _profileSentinel)
          ? this.chatStreak
          : chatStreak as YapinChatStreak?,
      giftsGiven: giftsGiven,
      links: links ?? this.links,
    );
  }

  /// Merges a potentially partial profile row (e.g. from a 4-column fallback
  /// fetch or message page) while preserving richer cached metadata and
  /// cosmetics when the incoming row omits them.
  YapinProfile mergeWith(YapinProfile incoming) {
    return YapinProfile(
      id: incoming.id.isNotEmpty ? incoming.id : id,
      username: incoming.username.isNotEmpty && incoming.username != 'unknown'
          ? incoming.username
          : username,
      displayName: incoming.displayName ?? displayName,
      bio: incoming.bio.isNotEmpty ? incoming.bio : bio,
      avatarPath: incoming.avatarPath ?? avatarPath,
      bannerPath: incoming.bannerPath ?? bannerPath,
      bannerX: incoming.bannerX ?? bannerX,
      bannerY: incoming.bannerY ?? bannerY,
      bannerZoom: incoming.bannerZoom ?? bannerZoom,
      customStatus: incoming.customStatus ?? customStatus,
      pronouns: incoming.pronouns ?? pronouns,
      accentColor: incoming.accentColor ?? accentColor,
      accentColor2: incoming.accentColor2 ?? accentColor2,
      discriminator: incoming.discriminator ?? discriminator,
      createdAt: incoming.createdAt ?? createdAt,
      badges: incoming.badges.isNotEmpty ? incoming.badges : badges,
      serverOrder: incoming.serverOrder.isNotEmpty
          ? incoming.serverOrder
          : serverOrder,
      plusUntil: incoming.plusUntil ?? plusUntil,
      plusBadgeHidden: incoming.plusBadgeHidden || plusBadgeHidden,
      plusSince: incoming.plusSince ?? plusSince,
      verifiedAs: incoming.verifiedAs ?? verifiedAs,
      verifiedHidden: incoming.verifiedHidden || verifiedHidden,
      serverTag: incoming.serverTag ?? serverTag,
      tag: incoming.tag ?? tag,
      shownBadge: incoming.shownBadge ?? shownBadge,
      profileEffect: incoming.profileEffect ?? profileEffect,
      avatarDeco: incoming.avatarDeco ?? avatarDeco,
      nameStyle: incoming.nameStyle ?? nameStyle,
      nameBanner: incoming.nameBanner ?? nameBanner,
      accountLevel: incoming.accountLevel ?? accountLevel,
      chatStreak: incoming.chatStreak ?? chatStreak,
      giftsGiven: incoming.giftsGiven > 0 ? incoming.giftsGiven : giftsGiven,
      links: incoming.links.isNotEmpty ? incoming.links : links,
    );
  }

  static double? _parseDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  static int? _parseInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v);
    return null;
  }

  static DateTime? _parseDate(dynamic v) {
    if (v is String && v.isNotEmpty) return DateTime.tryParse(v)?.toUtc();
    return null;
  }

  factory YapinProfile.fromJson(Map<String, dynamic> json) {
    YapinNameStyle? parsedStyle;
    final rawStyle = json['name_style'];
    if (rawStyle is Map) {
      final ns = YapinNameStyle.fromJson(Map<String, dynamic>.from(rawStyle));
      if (!ns.isEmpty) parsedStyle = ns;
    }

    final links = <YapinProfileLink>[];
    final rawLinks = json['links'];
    if (rawLinks is List) {
      for (final item in rawLinks) {
        final parsed = YapinProfileLink.tryParse(item);
        if (parsed != null) links.add(parsed);
      }
    }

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
      bannerX: _parseDouble(json['banner_x']),
      bannerY: _parseDouble(json['banner_y']),
      bannerZoom: _parseDouble(json['banner_zoom']),
      customStatus: json['custom_status'] is String
          ? json['custom_status'] as String
          : null,
      pronouns: json['pronouns'] is String ? json['pronouns'] as String : null,
      accentColor: json['accent_color'] is String
          ? json['accent_color'] as String
          : null,
      accentColor2: json['accent_color2'] is String
          ? json['accent_color2'] as String
          : null,
      discriminator: json['discriminator'] is String
          ? json['discriminator'] as String
          : null,
      createdAt: _parseDate(json['created_at']),
      badges: json['badges'] is List
          ? (json['badges'] as List).whereType<String>().toList()
          : const <String>[],
      serverOrder: json['server_order'] is List
          ? (json['server_order'] as List).whereType<String>().toList()
          : const <String>[],
      plusUntil: _parseDate(json['plus_until']),
      plusBadgeHidden: json['plus_badge_hidden'] == true,
      plusSince: _parseDate(json['plus_since']),
      verifiedAs: json['verified_as'] is String
          ? json['verified_as'] as String
          : null,
      verifiedHidden: json['verified_hidden'] == true,
      serverTag: json['server_tag'] is String
          ? json['server_tag'] as String
          : null,
      tag: json['tag'] is String ? json['tag'] as String : null,
      shownBadge: json['shown_badge'] is String
          ? json['shown_badge'] as String
          : null,
      profileEffect: json['profile_effect'] is String
          ? json['profile_effect'] as String
          : null,
      avatarDeco: json['avatar_deco'] is String
          ? json['avatar_deco'] as String
          : null,
      nameStyle: parsedStyle,
      nameBanner: json['name_banner'] is String
          ? json['name_banner'] as String
          : null,
      accountLevel: _parseInt(json['account_level']),
      chatStreak: json['chat_streak'] == null
          ? null
          : YapinChatStreak.fromJson(json['chat_streak']),
      giftsGiven: _parseInt(json['gifts_given']) ?? 0,
      links: links,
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
      if (bannerX != null) 'banner_x': bannerX,
      if (bannerY != null) 'banner_y': bannerY,
      if (bannerZoom != null) 'banner_zoom': bannerZoom,
      if (customStatus != null) 'custom_status': customStatus,
      if (pronouns != null) 'pronouns': pronouns,
      if (accentColor != null) 'accent_color': accentColor,
      if (accentColor2 != null) 'accent_color2': accentColor2,
      if (discriminator != null) 'discriminator': discriminator,
      if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
      'badges': badges,
      'server_order': serverOrder,
      if (plusUntil != null) 'plus_until': plusUntil!.toIso8601String(),
      if (plusBadgeHidden) 'plus_badge_hidden': true,
      if (plusSince != null) 'plus_since': plusSince!.toIso8601String(),
      if (verifiedAs != null) 'verified_as': verifiedAs,
      if (verifiedHidden) 'verified_hidden': true,
      if (serverTag != null) 'server_tag': serverTag,
      if (tag != null) 'tag': tag,
      if (shownBadge != null) 'shown_badge': shownBadge,
      if (profileEffect != null) 'profile_effect': profileEffect,
      if (avatarDeco != null) 'avatar_deco': avatarDeco,
      if (nameStyle != null && !nameStyle!.isEmpty)
        'name_style': nameStyle!.toJson(),
      if (nameBanner != null) 'name_banner': nameBanner,
      if (accountLevel != null) 'account_level': accountLevel,
      if (chatStreak != null)
        'chat_streak': <String, dynamic>{
          'cur': chatStreak!.current,
          'best': chatStreak!.best,
          if (chatStreak!.lastDay != null) 'last_day': chatStreak!.lastDay,
        },
      if (giftsGiven > 0) 'gifts_given': giftsGiven,
      if (links.isNotEmpty) 'links': links.map((l) => l.toJson()).toList(),
    };
  }
}

enum YapinCosmeticKind {
  decoration('c:', 'not.in.(profile,banner)'),
  effect('p:', 'eq.profile'),
  nameplate('c:', 'eq.banner');

  const YapinCosmeticKind(this.prefix, this.directoryFilter);

  final String prefix;
  final String directoryFilter;
}

class YapinCommunityCosmetic {
  const YapinCommunityCosmetic({required this.name, required this.value});

  final String name;
  final String value;
}
