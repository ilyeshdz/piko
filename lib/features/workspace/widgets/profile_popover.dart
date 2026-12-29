import 'dart:math' as math;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/channel.dart';
import '../../../core/models/emoji.dart';
import '../../../core/models/profile.dart';
import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../ui/piko_ui.dart';
import 'message_formatters.dart';
import 'rich_text_renderer.dart';

const List<String> _monthsShort = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String formatMemberSince(DateTime? date) {
  if (date == null) return 'Unknown';
  final local = date.toLocal();
  return '${_monthsShort[local.month - 1]} ${local.day}, ${local.year}';
}

/// Shared banner renderer supporting `banner_path` alignment (`bannerX`/`bannerY`)
/// and dual-color fallback gradient (`accentColor` -> `accentColor2`).
class _ProfileBanner extends StatelessWidget {
  const _ProfileBanner({
    required this.profile,
    required this.height,
    this.cacheWidth = 640,
  });

  final YapinProfile profile;
  final double height;
  final int cacheWidth;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final parsedC1 = parseHexColor(profile.accentColor);
    final c1 = parsedC1 == null || parsedC1.computeLuminance() > 0.76
        ? colors.accent
        : parsedC1;
    final c2 =
        parseHexColor(profile.accentColor2) ??
        Color.lerp(c1, Colors.black, 0.42)!;
    final bannerUrl = YapinMediaUrlBuilder.resolve(
      'banners',
      profile.bannerPath,
    );

    final fallback = Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: <Color>[c1, c2],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
    );

    if (bannerUrl == null) return fallback;

    final alignX = (((profile.bannerX ?? 50) - 50) / 50).clamp(-1.0, 1.0);
    final alignY = (((profile.bannerY ?? 50) - 50) / 50).clamp(-1.0, 1.0);
    final isSvg = bannerUrl.toLowerCase().split('?').first.endsWith('.svg');

    return SizedBox(
      height: height,
      width: double.infinity,
      child: isSvg
          ? SvgPicture.network(
              bannerUrl,
              fit: BoxFit.cover,
              alignment: Alignment(alignX, alignY),
              placeholderBuilder: (_) => fallback,
              errorBuilder: (_, _, _) => fallback,
            )
          : Image.network(
              bannerUrl,
              cacheWidth: cacheWidth,
              fit: BoxFit.cover,
              alignment: Alignment(alignX, alignY),
              errorBuilder: (_, _, _) => fallback,
            ),
    );
  }
}

({Color primary, Color secondary, Color muted}) _profileTextColors(
  YapinProfile profile,
  PikoColors fallback,
) {
  final first = parseHexColor(profile.accentColor);
  final second = parseHexColor(profile.accentColor2);
  if (first == null && second == null) {
    return (
      primary: fallback.textPrimary,
      secondary: fallback.textSecondary,
      muted: fallback.textMuted,
    );
  }
  final luminance =
      ((first ?? second!).computeLuminance() +
          (second ?? first!).computeLuminance()) /
      2;
  return luminance > 0.52
      ? (
          primary: const Color(0xFF17191F),
          secondary: const Color(0xFF424750),
          muted: const Color(0xFF626A75),
        )
      : (
          primary: Colors.white,
          secondary: const Color(0xFFD1D5DB),
          muted: const Color(0xFF9CA3AF),
        );
}

/// Draws Yapin's profile theme and effect over the complete profile card.
class _ProfileCardBackdrop extends StatelessWidget {
  const _ProfileCardBackdrop({
    required this.profile,
    required this.fallbackSurface,
    required this.child,
  });

  final YapinProfile profile;
  final Color fallbackSurface;
  final Widget child;

  static String? _effectUrl(YapinProfile profile) {
    final effect = profile.profileEffect?.trim();
    if (effect == null || effect.isEmpty) return null;
    if (effect == 'staff' || effect == 'advent') {
      return YapinMediaUrlBuilder.resolve(
        'avatars',
        '/premade/effects/$effect.svg',
      );
    }
    if (effect == 'starry-night' || effect == 'embers') {
      return YapinMediaUrlBuilder.resolve(
        'avatars',
        '/premade/effects/$effect-tile.svg',
      );
    }
    if (effect.startsWith('p:') && effect.length > 2) {
      return YapinMediaUrlBuilder.resolve('avatars', effect.substring(2));
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final first = parseHexColor(profile.accentColor);
    final second = parseHexColor(profile.accentColor2);
    final hasTheme = first != null || second != null;
    final top = first ?? second;
    final bottom = second ?? first;
    final showEffect = PikoCosmeticsScope.of(context).effectiveProfileEffects;
    final effectUrl = showEffect ? _effectUrl(profile) : null;

    return Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.hardEdge,
      children: <Widget>[
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: hasTheme ? null : fallbackSurface,
              gradient: hasTheme
                  ? LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[top!, bottom!],
                    )
                  : null,
            ),
          ),
        ),
        if (effectUrl != null)
          Positioned.fill(
            child: IgnorePointer(child: _ProfileEffectLayer(url: effectUrl)),
          ),
        child,
      ],
    );
  }
}

class _ProfileEffectLayer extends StatelessWidget {
  const _ProfileEffectLayer({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    if (url.toLowerCase().split('?').first.endsWith('.svg')) {
      return SvgPicture.network(
        url,
        fit: BoxFit.fill,
        alignment: Alignment.topCenter,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );
    }
    return Image.network(
      url,
      cacheWidth: 640,
      cacheHeight: 1252,
      fit: BoxFit.fitWidth,
      alignment: Alignment.topCenter,
      repeat: ImageRepeat.repeatY,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
  }
}

/// Profile badge bar rendering `BOT`, `PLUS`, server tag, verified, level, and
/// other profile badges. `PikoPlusBadge` is strictly rendered here (and never
/// inline next to chat messages).
class _ProfileBadgeStrip extends StatelessWidget {
  const _ProfileBadgeStrip({required this.profile, this.compact = false});

  final YapinProfile profile;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final chips = <Widget>[];
    final isBot = profile.badges.contains('bot');
    if (isBot) {
      chips.add(const PikoBotBadge());
    }
    if (profile.isPlus) {
      chips.add(PikoPlusBadge(compact: compact));
    }
    final tag = profile.effectiveTag;
    if (tag != null) {
      chips.add(PikoServerTagBadge(tag: tag));
    }
    if (profile.isVerified) {
      chips.add(
        PikoProfileBadgeChip(
          icon: LucideIcons.verified,
          label: 'Verified: ${profile.verifiedAs}',
          color: const Color(0xFF38BDF8),
        ),
      );
    }
    if (profile.accountLevel != null && profile.accountLevel! > 0) {
      chips.add(
        PikoBadgePill(
          label: 'Lv.${profile.accountLevel}',
          backgroundColor: colors.composerBg,
          foregroundColor: colors.textSecondary,
          borderColor: colors.borderStrong,
          fontSize: 9.5,
          letterSpacing: 0.2,
        ),
      );
    }
    for (final raw in profile.badges) {
      final b = raw.toLowerCase();
      if (b == 'bot' || b == 'plus') continue;
      final spec = _badgeSpec(b);
      if (spec != null) {
        chips.add(
          PikoProfileBadgeChip(
            icon: spec.icon,
            label: spec.label,
            color: spec.color,
          ),
        );
      }
    }

    if (chips.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 5,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: chips,
    );
  }

  ({IconData icon, String label, Color color})? _badgeSpec(String key) {
    switch (key) {
      case 'staff':
        return (
          icon: LucideIcons.shield,
          label: 'Staff',
          color: const Color(0xFF818CF8),
        );
      case 'partner':
        return (
          icon: LucideIcons.home,
          label: 'Partner',
          color: const Color(0xFF60A5FA),
        );
      case 'early':
        return (
          icon: LucideIcons.bolt,
          label: 'Early Supporter',
          color: const Color(0xFFFBBF24),
        );
      case 'supporter':
        return (
          icon: LucideIcons.heart,
          label: 'Supporter',
          color: const Color(0xFFFB7185),
        );
      case 'bug_hunter':
        return (
          icon: LucideIcons.bug,
          label: 'Bug Hunter',
          color: const Color(0xFF34D399),
        );
      default:
        return null;
    }
  }
}

class _ProfileLinksList extends StatelessWidget {
  const _ProfileLinksList({required this.links, this.onLinkTap});

  final List<YapinProfileLink> links;
  final ValueChanged<String>? onLinkTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    if (links.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: <Widget>[
        for (final link in links)
          PikoTooltip(
            label: 'Open ${link.url} in your browser',
            child: Semantics(
              button: true,
              label: 'Open ${link.label}, ${link.url}, in external browser',
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: onLinkTap == null ? null : () => onLinkTap!(link.url),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colors.composerBg,
                      borderRadius: BorderRadius.circular(PikoRadii.sm),
                      border: Border.all(color: colors.borderStrong),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        _ProfileLinkIcon(url: link.url, color: colors.accent),
                        const SizedBox(width: 5),
                        Text(
                          link.label,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          LucideIcons.externalLink,
                          size: 11,
                          color: colors.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ProfileLinkIcon extends StatelessWidget {
  const _ProfileLinkIcon({required this.url, required this.color});

  final String url;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(url);
    final isHttp =
        uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.hasAuthority;
    final favicon = !isHttp
        ? null
        : 'https://www.google.com/s2/favicons?domain_url=${Uri.encodeComponent(uri.origin)}&sz=64';
    if (favicon == null) {
      return Icon(LucideIcons.link, size: 13, color: color);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: Image.network(
        favicon,
        width: 14,
        height: 14,
        cacheWidth: 32,
        cacheHeight: 32,
        errorBuilder: (_, _, _) =>
            Icon(LucideIcons.link, size: 13, color: color),
      ),
    );
  }
}

/// Shows the bottom-left self profile card.
Future<void> showSelfProfilePopover({
  required BuildContext context,
  required YapinProfile profile,
  required String presenceStatus,
  required ValueChanged<String> onChangePresence,
  required VoidCallback onEditProfile,
  required VoidCallback onSignOut,
  Map<String, YapinProfile> profiles = const <String, YapinProfile>{},
  List<YapinChannel> channels = const <YapinChannel>[],
  Map<String, YapinEmoji> emojisById = const <String, YapinEmoji>{},
  ValueChanged<String>? onLinkTap,
  VoidCallback? onViewFullProfile,
  bool developerMode = false,
}) {
  return showPikoPopover<void>(
    context: context,
    barrierLabel: 'Dismiss profile',
    builder: (dialogContext) {
      return Stack(
        children: <Widget>[
          Positioned(
            left: 12,
            bottom: 62,
            child: SelfProfilePopover(
              profile: profile,
              presenceStatus: presenceStatus,
              profiles: profiles,
              channels: channels,
              emojisById: emojisById,
              onLinkTap: onLinkTap,
              developerMode: developerMode,
              onChangePresence: onChangePresence,
              onEditProfile: () {
                Navigator.of(dialogContext).pop();
                onEditProfile();
              },
              onViewFullProfile: onViewFullProfile == null
                  ? null
                  : () {
                      Navigator.of(dialogContext).pop();
                      onViewFullProfile();
                    },
              onSignOut: () {
                Navigator.of(dialogContext).pop();
                onSignOut();
              },
              onCopyId: () async {
                await Clipboard.setData(ClipboardData(text: profile.id));
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
              },
            ),
          ),
        ],
      );
    },
  );
}

class SelfProfilePopover extends StatefulWidget {
  const SelfProfilePopover({
    super.key,
    required this.profile,
    required this.presenceStatus,
    required this.onChangePresence,
    required this.onEditProfile,
    required this.onSignOut,
    required this.onCopyId,
    this.profiles = const <String, YapinProfile>{},
    this.channels = const <YapinChannel>[],
    this.emojisById = const <String, YapinEmoji>{},
    this.onLinkTap,
    this.onViewFullProfile,
    this.developerMode = false,
  });

  final YapinProfile profile;
  final String presenceStatus;
  final ValueChanged<String> onChangePresence;
  final VoidCallback onEditProfile;
  final VoidCallback onSignOut;
  final VoidCallback onCopyId;
  final Map<String, YapinProfile> profiles;
  final List<YapinChannel> channels;
  final Map<String, YapinEmoji> emojisById;
  final ValueChanged<String>? onLinkTap;
  final VoidCallback? onViewFullProfile;
  final bool developerMode;

  @override
  State<SelfProfilePopover> createState() => _SelfProfilePopoverState();
}

class _SelfProfilePopoverState extends State<SelfProfilePopover> {
  bool _pickingStatus = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final profile = widget.profile;
    final bannerTint = parseHexColor(profile.accentColor) ?? colors.accent;
    final profileText = _profileTextColors(profile, colors);
    final avatarUrl = YapinMediaUrlBuilder.resolve(
      'avatars',
      profile.avatarPath,
    );

    return PikoPopoverSurface(
      width: 310,
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(PikoRadii.lg),
        child: _ProfileCardBackdrop(
          profile: profile,
          fallbackSurface: colors.surfaceElevated,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                height: 118,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    _ProfileBanner(profile: profile, height: 86),
                    Positioned(
                      top: 10,
                      right: 10,
                      child: PikoIconButton(
                        icon: LucideIcons.edit,
                        tooltip: 'Edit profile',
                        color: Colors.white,
                        size: 28,
                        iconSize: 15,
                        onPressed: widget.onEditProfile,
                      ),
                    ),
                    Positioned(
                      left: 14,
                      bottom: 0,
                      child: _ClickableProfileAvatar(
                        profile: profile,
                        avatarUrl: avatarUrl,
                        tint: bannerTint,
                        presenceStatus: widget.presenceStatus,
                        cutoutColor: colors.surfaceElevated,
                        onTap: widget.onViewFullProfile,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    PikoStyledName(
                      text: profile.effectiveName,
                      nameStyle: profile.nameStyle,
                      fallbackColor: profileText.primary,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                    const SizedBox(height: 1),
                    Text(
                      profile.handle,
                      style: TextStyle(
                        color: profileText.secondary,
                        fontSize: 12.5,
                      ),
                    ),
                    if (profile.pronouns != null &&
                        profile.pronouns!.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        profile.pronouns!,
                        style: TextStyle(
                          color: profileText.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    _ProfileBadgeStrip(profile: profile, compact: true),
                    if (profile.customStatus != null &&
                        profile.customStatus!.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 8),
                      PikoRichText(
                        text: profile.customStatus!,
                        profiles: widget.profiles,
                        channels: widget.channels,
                        roles: const <YapinRole>[],
                        emojisById: widget.emojisById,
                        baseStyle: TextStyle(
                          color: profileText.secondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                    if (profile.bio.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 8),
                      PikoRichText(
                        text: profile.bio,
                        profiles: widget.profiles,
                        channels: widget.channels,
                        roles: const <YapinRole>[],
                        emojisById: widget.emojisById,
                        selectable: true,
                        onLinkTap: widget.onLinkTap,
                        baseStyle: TextStyle(
                          color: profileText.primary,
                          fontSize: 12.5,
                          height: 1.38,
                        ),
                      ),
                    ],
                    if (profile.links.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 8),
                      _ProfileLinksList(
                        links: profile.links,
                        onLinkTap: widget.onLinkTap,
                      ),
                    ],
                    const SizedBox(height: 12),
                    Container(
                      decoration: BoxDecoration(
                        color: colors.chatBg,
                        borderRadius: BorderRadius.circular(PikoRadii.md),
                        border: Border.all(color: colors.border),
                      ),
                      padding: const EdgeInsets.all(4),
                      child: PikoMenuList(
                        entries: <PikoMenuEntry>[
                          PikoMenuEntry(
                            label: colors.presenceLabel(widget.presenceStatus),
                            hasSubmenu: true,
                            leadingWidget: Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: colors.presenceColor(
                                  widget.presenceStatus,
                                ),
                                shape: BoxShape.circle,
                              ),
                            ),
                            onTap: () => setState(
                              () => _pickingStatus = !_pickingStatus,
                            ),
                          ),
                          if (_pickingStatus) ...<PikoMenuEntry>[
                            for (final st in const <String>[
                              'online',
                              'idle',
                              'dnd',
                              'invisible',
                            ])
                              PikoMenuEntry(
                                label: colors.presenceLabel(st),
                                leadingWidget: Container(
                                  width: 8,
                                  height: 8,
                                  margin: const EdgeInsets.only(left: 8),
                                  decoration: BoxDecoration(
                                    color: colors.presenceColor(st),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                onTap: () {
                                  widget.onChangePresence(st);
                                  setState(() => _pickingStatus = false);
                                },
                              ),
                          ],
                          const PikoMenuEntry.divider(),
                          PikoMenuEntry(
                            label: 'Switch account / Sign out',
                            leadingWidget: Icon(
                              LucideIcons.repeat2,
                              size: 16,
                              color: profileText.secondary,
                            ),
                            onTap: widget.onSignOut,
                          ),
                          if (widget.developerMode)
                            PikoMenuEntry(
                              label: 'Copy user ID',
                              leadingWidget: Icon(
                                LucideIcons.badge,
                                size: 16,
                                color: profileText.secondary,
                              ),
                              onTap: widget.onCopyId,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    PikoButton(
                      label: 'Edit profile',
                      icon: LucideIcons.edit,
                      expand: true,
                      onPressed: widget.onEditProfile,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows a member profile card popover when clicking a user in chat or the
/// member list.
Future<void> showMemberProfilePopover({
  required BuildContext context,
  required YapinProfile profile,
  required String? presenceStatus,
  required List<YapinRole> roles,
  required bool isSelf,
  required VoidCallback onMessage,
  ValueChanged<String>? onQuickMessage,
  Offset? anchor,
  Map<String, YapinProfile> profiles = const <String, YapinProfile>{},
  List<YapinChannel> channels = const <YapinChannel>[],
  Map<String, YapinEmoji> emojisById = const <String, YapinEmoji>{},
  ValueChanged<String>? onLinkTap,
  VoidCallback? onViewFullProfile,
}) {
  return showPikoPopover<void>(
    context: context,
    barrierLabel: 'Dismiss member profile',
    builder: (dialogContext) {
      final size = MediaQuery.of(dialogContext).size;
      const width = 320.0;
      final maxLeft = math.max(16.0, size.width - width - 16.0);
      final left = anchor != null
          ? (anchor.dx - width - 16).clamp(16.0, maxLeft)
          : (size.width - width - 252.0).clamp(16.0, maxLeft);
      final maxTop = math.max(44.0, size.height - 480.0);
      final top = anchor != null ? anchor.dy.clamp(44.0, maxTop) : 72.0;

      return Stack(
        children: <Widget>[
          Positioned(
            left: left,
            top: top,
            child: MemberProfilePopover(
              profile: profile,
              presenceStatus: presenceStatus,
              roles: roles,
              isSelf: isSelf,
              profiles: profiles,
              channels: channels,
              emojisById: emojisById,
              onLinkTap: onLinkTap,
              onMessage: () {
                Navigator.of(dialogContext).pop();
                onMessage();
              },
              onQuickMessage: onQuickMessage == null
                  ? null
                  : (text) {
                      Navigator.of(dialogContext).pop();
                      onQuickMessage(text);
                    },
              onViewFullProfile: onViewFullProfile == null
                  ? null
                  : () {
                      Navigator.of(dialogContext).pop();
                      onViewFullProfile();
                    },
            ),
          ),
        ],
      );
    },
  );
}

class _ClickableProfileAvatar extends StatefulWidget {
  const _ClickableProfileAvatar({
    required this.profile,
    required this.avatarUrl,
    required this.tint,
    required this.presenceStatus,
    required this.cutoutColor,
    this.onTap,
  });

  final YapinProfile profile;
  final String? avatarUrl;
  final Color tint;
  final String? presenceStatus;
  final Color cutoutColor;
  final VoidCallback? onTap;

  @override
  State<_ClickableProfileAvatar> createState() =>
      _ClickableProfileAvatarState();
}

class _ClickableProfileAvatarState extends State<_ClickableProfileAvatar> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final avatar = PikoAvatar(
      initials: widget.profile.initials,
      imageUrl: widget.avatarUrl,
      radius: 32,
      tint: widget.tint,
      decoration: widget.profile.avatarDeco,
      presenceStatus: widget.presenceStatus ?? 'off',
      cutoutColor: widget.cutoutColor,
      showRing: true,
    );
    if (widget.onTap == null) return avatar;
    return PikoTooltip(
      label: 'View full profile',
      direction: PikoTooltipDirection.right,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          key: const ValueKey<String>('profile-popover-avatar'),
          onTap: widget.onTap,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              avatar,
              if (_hovered)
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.42),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    LucideIcons.maximize,
                    size: 18,
                    color: Colors.white,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class MemberProfilePopover extends StatefulWidget {
  const MemberProfilePopover({
    super.key,
    required this.profile,
    required this.presenceStatus,
    required this.roles,
    required this.isSelf,
    required this.onMessage,
    this.onQuickMessage,
    this.profiles = const <String, YapinProfile>{},
    this.channels = const <YapinChannel>[],
    this.emojisById = const <String, YapinEmoji>{},
    this.onLinkTap,
    this.onViewFullProfile,
  });

  final YapinProfile profile;
  final String? presenceStatus;
  final List<YapinRole> roles;
  final bool isSelf;
  final VoidCallback onMessage;
  final ValueChanged<String>? onQuickMessage;
  final Map<String, YapinProfile> profiles;
  final List<YapinChannel> channels;
  final Map<String, YapinEmoji> emojisById;
  final ValueChanged<String>? onLinkTap;
  final VoidCallback? onViewFullProfile;

  @override
  State<MemberProfilePopover> createState() => _MemberProfilePopoverState();
}

class _MemberProfilePopoverState extends State<MemberProfilePopover> {
  final _dmController = TextEditingController();

  @override
  void dispose() {
    _dmController.dispose();
    super.dispose();
  }

  void _sendQuickDm() {
    final text = _dmController.text.trim();
    if (text.isEmpty) {
      widget.onMessage();
      return;
    }
    _dmController.clear();
    if (widget.onQuickMessage != null) {
      widget.onQuickMessage!(text);
    } else {
      widget.onMessage();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final profile = widget.profile;
    final bannerTint = parseHexColor(profile.accentColor) ?? colors.accent;
    final profileText = _profileTextColors(profile, colors);
    final avatarUrl = YapinMediaUrlBuilder.resolve(
      'avatars',
      profile.avatarPath,
    );

    return PikoPopoverSurface(
      width: 320,
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(PikoRadii.lg),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(PikoRadii.lg),
            border: Border.all(color: bannerTint.withValues(alpha: 0.45)),
          ),
          child: _ProfileCardBackdrop(
            profile: profile,
            fallbackSurface: colors.surfaceElevated,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SizedBox(
                  height: 118,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      _ProfileBanner(profile: profile, height: 86),
                      Positioned(
                        left: 14,
                        bottom: 0,
                        child: _ClickableProfileAvatar(
                          profile: profile,
                          avatarUrl: avatarUrl,
                          tint: bannerTint,
                          presenceStatus: widget.presenceStatus,
                          cutoutColor: colors.surfaceElevated,
                          onTap: widget.onViewFullProfile,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      PikoStyledName(
                        text: profile.effectiveName,
                        nameStyle: profile.nameStyle,
                        fallbackColor: profileText.primary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                      const SizedBox(height: 1),
                      Text(
                        profile.handle,
                        style: TextStyle(
                          color: profileText.secondary,
                          fontSize: 12.5,
                        ),
                      ),
                      if (profile.pronouns != null &&
                          profile.pronouns!.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(
                          profile.pronouns!,
                          style: TextStyle(
                            color: profileText.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      _ProfileBadgeStrip(profile: profile, compact: true),
                      if (profile.customStatus != null &&
                          profile.customStatus!.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 8),
                        PikoRichText(
                          text: profile.customStatus!,
                          profiles: widget.profiles,
                          channels: widget.channels,
                          roles: const <YapinRole>[],
                          emojisById: widget.emojisById,
                          baseStyle: TextStyle(
                            color: profileText.secondary,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                      if (profile.bio.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 10),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 110),
                          child: SingleChildScrollView(
                            child: PikoRichText(
                              text: profile.bio,
                              profiles: widget.profiles,
                              channels: widget.channels,
                              roles: const <YapinRole>[],
                              emojisById: widget.emojisById,
                              selectable: true,
                              onLinkTap: widget.onLinkTap,
                              baseStyle: TextStyle(
                                color: profileText.primary,
                                fontSize: 12.5,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (profile.links.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 8),
                        _ProfileLinksList(
                          links: profile.links,
                          onLinkTap: widget.onLinkTap,
                        ),
                      ],
                      if (profile.createdAt != null) ...<Widget>[
                        const SizedBox(height: 12),
                        Text(
                          'Member since',
                          style: TextStyle(
                            color: profileText.secondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          formatMemberSince(profile.createdAt),
                          style: TextStyle(
                            color: profileText.primary,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                      if (widget.roles.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 12),
                        Text(
                          'Roles',
                          style: TextStyle(
                            color: profileText.secondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: <Widget>[
                            for (final role in widget.roles)
                              PikoRolePill(
                                name: role.name,
                                color: parseHexColor(role.color),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 14),
                      if (widget.isSelf)
                        PikoButton(
                          label: 'Edit profile',
                          icon: LucideIcons.edit,
                          expand: true,
                          onPressed: widget.onMessage,
                        )
                      else
                        PikoInput(
                          controller: _dmController,
                          isDense: true,
                          hintText: 'Message @${profile.username}',
                          onSubmitted: (_) => _sendQuickDm(),
                          suffix: Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: PikoIconButton(
                              icon: LucideIcons.send,
                              tooltip: 'Send message',
                              color: colors.accent,
                              size: 24,
                              iconSize: 14,
                              onPressed: _sendQuickDm,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens the large scrollable profile modal with `Overview`, `Mutual friends`,
/// and `Mutual servers` tabs plus the `⋯` actions menu.
Future<void> showFullProfileModal({
  required BuildContext context,
  required YapinProfile profile,
  required String? presenceStatus,
  required List<YapinRole> roles,
  required bool isSelf,
  required bool isBlocked,
  required Map<String, YapinProfile> profiles,
  required List<YapinServer> servers,
  required List<YapinChannel> channels,
  required Map<String, YapinEmoji> emojisById,
  required Future<YapinMutuals> Function(String userId) onFetchMutuals,
  required VoidCallback onMessage,
  required ValueChanged<String> onToggleBlock,
  required ValueChanged<String> onSelectServer,
  required ValueChanged<String> onOpenDm,
  ValueChanged<String>? onLinkTap,
  List<PikoMenuEntry> extraMenuEntries = const <PikoMenuEntry>[],
  bool developerMode = false,
}) {
  return showPikoDialog<void>(
    context: context,
    barrierLabel: 'Close profile modal',
    barrierColor: const Color(0x99000000),
    builder: (dialogContext) {
      return FullProfileModal(
        profile: profile,
        presenceStatus: presenceStatus,
        roles: roles,
        isSelf: isSelf,
        isBlocked: isBlocked,
        profiles: profiles,
        servers: servers,
        channels: channels,
        emojisById: emojisById,
        onFetchMutuals: onFetchMutuals,
        onMessage: () {
          Navigator.of(dialogContext).pop();
          onMessage();
        },
        onToggleBlock: onToggleBlock,
        onSelectServer: (sid) {
          Navigator.of(dialogContext).pop();
          onSelectServer(sid);
        },
        onOpenDm: (uid) {
          Navigator.of(dialogContext).pop();
          onOpenDm(uid);
        },
        onLinkTap: onLinkTap,
        extraMenuEntries: extraMenuEntries,
        developerMode: developerMode,
        onClose: () => Navigator.of(dialogContext).pop(),
      );
    },
  );
}

enum _ProfileModalTab { overview, mutualFriends, mutualServers }

class FullProfileModal extends StatefulWidget {
  const FullProfileModal({
    super.key,
    required this.profile,
    required this.presenceStatus,
    required this.roles,
    required this.isSelf,
    required this.isBlocked,
    required this.profiles,
    required this.servers,
    required this.channels,
    required this.emojisById,
    required this.onFetchMutuals,
    required this.onMessage,
    required this.onToggleBlock,
    required this.onSelectServer,
    required this.onOpenDm,
    required this.onClose,
    this.onLinkTap,
    this.extraMenuEntries = const <PikoMenuEntry>[],
    this.developerMode = false,
  });

  final YapinProfile profile;
  final String? presenceStatus;
  final List<YapinRole> roles;
  final bool isSelf;
  final bool isBlocked;
  final Map<String, YapinProfile> profiles;
  final List<YapinServer> servers;
  final List<YapinChannel> channels;
  final Map<String, YapinEmoji> emojisById;
  final Future<YapinMutuals> Function(String userId) onFetchMutuals;
  final VoidCallback onMessage;
  final ValueChanged<String> onToggleBlock;
  final ValueChanged<String> onSelectServer;
  final ValueChanged<String> onOpenDm;
  final VoidCallback onClose;
  final ValueChanged<String>? onLinkTap;
  final List<PikoMenuEntry> extraMenuEntries;
  final bool developerMode;

  @override
  State<FullProfileModal> createState() => _FullProfileModalState();
}

class _FullProfileModalState extends State<FullProfileModal> {
  _ProfileModalTab _tab = _ProfileModalTab.overview;
  YapinMutuals _mutuals = const YapinMutuals();
  bool _loadingMutuals = false;
  late bool _blocked;

  @override
  void initState() {
    super.initState();
    _blocked = widget.isBlocked;
    if (!widget.isSelf) {
      _loadMutuals();
    }
  }

  Future<void> _loadMutuals() async {
    setState(() => _loadingMutuals = true);
    try {
      final result = await widget.onFetchMutuals(widget.profile.id);
      if (mounted) {
        setState(() {
          _mutuals = result;
          _loadingMutuals = false;
        });
      }
    } on Object {
      if (mounted) {
        setState(() => _loadingMutuals = false);
      }
    }
  }

  void _openMoreMenu(Offset position) {
    final avatarUrl = YapinMediaUrlBuilder.resolve(
      'avatars',
      widget.profile.avatarPath,
    );
    showPikoPopoverMenu(
      context: context,
      position: position,
      width: 216,
      entries: <PikoMenuEntry>[
        PikoMenuEntry(
          label: 'Copy username',
          icon: LucideIcons.atSign,
          onTap: () =>
              Clipboard.setData(ClipboardData(text: widget.profile.handle)),
        ),
        if (widget.developerMode)
          PikoMenuEntry(
            label: 'Copy user ID',
            icon: LucideIcons.badge,
            onTap: () =>
                Clipboard.setData(ClipboardData(text: widget.profile.id)),
          ),
        if (avatarUrl != null) ...<PikoMenuEntry>[
          const PikoMenuEntry.divider(),
          PikoMenuEntry(
            label: 'Copy avatar URL',
            icon: LucideIcons.link,
            onTap: () => Clipboard.setData(ClipboardData(text: avatarUrl)),
          ),
          if (widget.onLinkTap != null)
            PikoMenuEntry(
              label: 'Open avatar in browser',
              icon: LucideIcons.externalLink,
              onTap: () => widget.onLinkTap!(avatarUrl),
            ),
        ],
        if (widget.extraMenuEntries.isNotEmpty) ...<PikoMenuEntry>[
          const PikoMenuEntry.divider(),
          ...widget.extraMenuEntries,
        ],
        if (!widget.isSelf) ...<PikoMenuEntry>[
          const PikoMenuEntry.divider(),
          PikoMenuEntry(
            label: _blocked ? 'Unblock user' : 'Block user',
            icon: _blocked ? LucideIcons.lockOpen : LucideIcons.ban,
            isDanger: !_blocked,
            onTap: () {
              setState(() => _blocked = !_blocked);
              widget.onToggleBlock(widget.profile.id);
            },
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final profile = widget.profile;
    final bannerTint = parseHexColor(profile.accentColor) ?? colors.accent;
    final profileText = _profileTextColors(profile, colors);
    final avatarUrl = YapinMediaUrlBuilder.resolve(
      'avatars',
      profile.avatarPath,
    );

    return PikoModalFrame(
      maxWidth: 580,
      maxHeight: 680,
      borderColor: bannerTint.withValues(alpha: 0.45),
      child: _ProfileCardBackdrop(
        profile: profile,
        fallbackSurface: colors.surfaceElevated,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                height: 202,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    _ProfileBanner(
                      profile: profile,
                      height: 150,
                      cacheWidth: 1160,
                    ),
                    Positioned(
                      top: 12,
                      right: 12,
                      child: PikoIconButton(
                        icon: LucideIcons.x,
                        tooltip: 'Close',
                        color: Colors.white,
                        size: 30,
                        iconSize: 18,
                        onPressed: widget.onClose,
                      ),
                    ),
                    Positioned(
                      left: 22,
                      bottom: 0,
                      child: PikoAvatar(
                        initials: profile.initials,
                        imageUrl: avatarUrl,
                        radius: 44,
                        tint: bannerTint,
                        decoration: profile.avatarDeco,
                        presenceStatus: widget.presenceStatus ?? 'off',
                        cutoutColor: colors.surfaceElevated,
                        showRing: true,
                      ),
                    ),
                    Positioned(
                      right: 20,
                      bottom: 8,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          PikoButton(
                            label: widget.isSelf ? 'Edit profile' : 'Message',
                            icon: widget.isSelf
                                ? LucideIcons.edit
                                : LucideIcons.messageCircle,
                            size: PikoButtonSize.sm,
                            onPressed: widget.onMessage,
                          ),
                          const SizedBox(width: 8),
                          Builder(
                            builder: (btnCtx) => PikoIconButton(
                              icon: LucideIcons.ellipsis,
                              tooltip: 'More actions',
                              size: 32,
                              iconSize: 18,
                              onPressed: () {
                                final box =
                                    btnCtx.findRenderObject() as RenderBox?;
                                final pos = box != null
                                    ? box.localToGlobal(
                                        Offset(
                                          box.size.width - 216,
                                          box.size.height + 6,
                                        ),
                                      )
                                    : const Offset(400, 260);
                                _openMoreMenu(pos);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 10, 22, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    PikoStyledName(
                      text: profile.effectiveName,
                      nameStyle: profile.nameStyle,
                      fallbackColor: profileText.primary,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: <Widget>[
                        Text(
                          profile.handle,
                          style: TextStyle(
                            color: profileText.secondary,
                            fontSize: 13.5,
                          ),
                        ),
                        if (profile.pronouns != null &&
                            profile.pronouns!.isNotEmpty) ...<Widget>[
                          Text(
                            '  •  ${profile.pronouns}',
                            style: TextStyle(
                              color: profileText.muted,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    _ProfileBadgeStrip(profile: profile),
                    if (profile.customStatus != null &&
                        profile.customStatus!.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 10),
                      PikoRichText(
                        text: profile.customStatus!,
                        profiles: widget.profiles,
                        channels: widget.channels,
                        roles: const <YapinRole>[],
                        emojisById: widget.emojisById,
                        baseStyle: TextStyle(
                          color: profileText.secondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    // Tabs bar
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: colors.borderStrong),
                        ),
                      ),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: <Widget>[
                            _TabButton(
                              label: 'Overview',
                              active: _tab == _ProfileModalTab.overview,
                              onTap: () => setState(
                                () => _tab = _ProfileModalTab.overview,
                              ),
                            ),
                            if (!widget.isSelf) ...<Widget>[
                              const SizedBox(width: 16),
                              _TabButton(
                                label:
                                    'Mutual friends (${_mutuals.friendIds.length})',
                                active: _tab == _ProfileModalTab.mutualFriends,
                                onTap: () => setState(
                                  () => _tab = _ProfileModalTab.mutualFriends,
                                ),
                              ),
                              const SizedBox(width: 16),
                              _TabButton(
                                label:
                                    'Mutual servers (${_mutuals.serverIds.length})',
                                active: _tab == _ProfileModalTab.mutualServers,
                                onTap: () => setState(
                                  () => _tab = _ProfileModalTab.mutualServers,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _buildTabBody(colors),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTabBody(PikoColors colors) {
    final profile = widget.profile;
    final profileText = _profileTextColors(profile, colors);
    switch (_tab) {
      case _ProfileModalTab.overview:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (profile.bio.isNotEmpty) ...<Widget>[
              _sectionHeading(colors, 'ABOUT ME'),
              const SizedBox(height: 6),
              PikoRichText(
                text: profile.bio,
                profiles: widget.profiles,
                channels: widget.channels,
                roles: const <YapinRole>[],
                emojisById: widget.emojisById,
                selectable: true,
                onLinkTap: widget.onLinkTap,
                baseStyle: TextStyle(
                  color: profileText.primary,
                  fontSize: 13.5,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (profile.links.isNotEmpty) ...<Widget>[
              _sectionHeading(colors, 'LINKS'),
              const SizedBox(height: 6),
              _ProfileLinksList(
                links: profile.links,
                onLinkTap: widget.onLinkTap,
              ),
              const SizedBox(height: 16),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (profile.createdAt != null)
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        _sectionHeading(colors, 'MEMBER SINCE'),
                        const SizedBox(height: 5),
                        Text(
                          formatMemberSince(profile.createdAt),
                          style: TextStyle(
                            color: profileText.primary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (profile.plusSince != null && profile.isPlus)
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        _sectionHeading(colors, 'PLUS SINCE'),
                        const SizedBox(height: 5),
                        Text(
                          formatMemberSince(profile.plusSince),
                          style: TextStyle(
                            color: profileText.primary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            if (widget.roles.isNotEmpty) ...<Widget>[
              const SizedBox(height: 16),
              _sectionHeading(colors, 'ROLES'),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final role in widget.roles)
                    PikoRolePill(
                      name: role.name,
                      color: parseHexColor(role.color),
                    ),
                ],
              ),
            ],
          ],
        );
      case _ProfileModalTab.mutualFriends:
        if (_loadingMutuals) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: PikoSpinner(size: 24),
            ),
          );
        }
        if (_mutuals.friendIds.isEmpty) {
          return Text(
            'No mutual friends yet.',
            style: TextStyle(color: profileText.muted, fontSize: 13),
          );
        }
        return Column(
          children: <Widget>[
            for (final uid in _mutuals.friendIds)
              _MutualFriendRow(
                profile:
                    widget.profiles[uid] ??
                    YapinProfile(id: uid, username: uid),
                onTap: () => widget.onOpenDm(uid),
              ),
          ],
        );
      case _ProfileModalTab.mutualServers:
        if (_loadingMutuals) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: PikoSpinner(size: 24),
            ),
          );
        }
        final matched = widget.servers
            .where((s) => _mutuals.serverIds.contains(s.id))
            .toList();
        if (matched.isEmpty) {
          return Text(
            'No mutual servers yet.',
            style: TextStyle(color: profileText.muted, fontSize: 13),
          );
        }
        return Column(
          children: <Widget>[
            for (final srv in matched)
              _MutualServerRow(
                server: srv,
                onTap: () => widget.onSelectServer(srv.id),
              ),
          ],
        );
    }
  }

  Widget _sectionHeading(PikoColors colors, String label) {
    final profileText = _profileTextColors(widget.profile, colors);
    return Text(
      label,
      style: TextStyle(
        color: profileText.muted,
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.6,
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: active ? colors.accent : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: active ? colors.textPrimary : colors.textMuted,
              fontSize: 13,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _MutualFriendRow extends StatelessWidget {
  const _MutualFriendRow({required this.profile, required this.onTap});

  final YapinProfile profile;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final avatarUrl = YapinMediaUrlBuilder.resolve(
      'avatars',
      profile.avatarPath,
    );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(PikoRadii.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        child: Row(
          children: <Widget>[
            PikoAvatar(
              initials: profile.initials,
              imageUrl: avatarUrl,
              radius: 16,
              tint: parseHexColor(profile.accentColor),
              decoration: profile.avatarDeco,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PikoStyledName(
                text: profile.effectiveName,
                nameStyle: profile.nameStyle,
                fallbackColor: colors.textPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              profile.handle,
              style: TextStyle(color: colors.textMuted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _MutualServerRow extends StatelessWidget {
  const _MutualServerRow({required this.server, required this.onTap});

  final YapinServer server;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final iconUrl = YapinMediaUrlBuilder.resolve('icons', server.iconPath);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(PikoRadii.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        child: Row(
          children: <Widget>[
            PikoServerIcon(
              initials: server.initials,
              imageUrl: iconUrl,
              size: 32,
              borderRadius: 9,
              fontSize: 12,
              backgroundColor: colors.composerBg,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                server.name,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(LucideIcons.chevronRight, size: 18, color: colors.textMuted),
          ],
        ),
      ),
    );
  }
}
