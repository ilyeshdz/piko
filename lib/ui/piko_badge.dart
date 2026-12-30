import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/models/channel.dart';
import '../core/models/profile.dart';
import 'tokens.dart';
import 'piko_tooltip.dart';

/// Shared pill primitive reused across status, role, subscription, option,
/// and system badges throughout Piko.
class PikoBadgePill extends StatelessWidget {
  const PikoBadgePill({
    super.key,
    required this.label,
    this.icon,
    this.backgroundColor,
    this.gradient,
    this.foregroundColor,
    this.borderColor,
    this.compact = false,
    this.fontSize,
    this.letterSpacing = 0.35,
  });

  final String label;
  final IconData? icon;
  final Color? backgroundColor;
  final Gradient? gradient;
  final Color? foregroundColor;
  final Color? borderColor;
  final bool compact;
  final double? fontSize;
  final double letterSpacing;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final fg = foregroundColor ?? Colors.white;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5 : 6.5,
        vertical: compact ? 1.5 : 2,
      ),
      decoration: BoxDecoration(
        color: gradient == null ? (backgroundColor ?? colors.composerBg) : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(PikoRadii.xs),
        border: borderColor != null ? Border.all(color: borderColor!) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: compact ? 9.5 : 10.5, color: fg),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: fontSize ?? (compact ? 8.5 : 9.5),
              fontWeight: FontWeight.w800,
              letterSpacing: letterSpacing,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact blurple `BOT` badge for the member list and profile cards.
class PikoBotBadge extends StatelessWidget {
  const PikoBotBadge({super.key, this.label = 'BOT'});

  final String label;

  @override
  Widget build(BuildContext context) {
    return PikoBadgePill(
      label: label,
      backgroundColor: context.pikoColors.accent,
      foregroundColor: Colors.white,
      compact: true,
      fontSize: 9,
      letterSpacing: 0.3,
    );
  }
}

/// Bordered role pill (`● Role Name`) shown inside profile cards and dialogs.
class PikoRolePill extends StatelessWidget {
  const PikoRolePill({
    super.key,
    required this.name,
    this.color,
    this.trailing,
  });

  final String name;
  final Color? color;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final dotColor = color ?? colors.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: colors.composerBg,
        borderRadius: BorderRadius.circular(PikoRadii.sm),
        border: Border.all(color: colors.borderStrong),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            name,
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: 4),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Red numeric unread counter pill: perfect circle for single digits,
/// horizontal pill for 2+ digits.
class PikoUnreadBadge extends StatelessWidget {
  const PikoUnreadBadge({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final label = count > 99 ? '99+' : '$count';
    final isSingleDigit = count <= 9;
    return Container(
      width: isSingleDigit ? 18 : null,
      height: 18,
      constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
      padding: EdgeInsets.symmetric(horizontal: isSingleDigit ? 0 : 5),
      decoration: BoxDecoration(
        color: colors.danger,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Center(
        widthFactor: isSingleDigit ? null : 1.0,
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10,
            fontWeight: FontWeight.w800,
            height: 1.0,
          ),
        ),
      ),
    );
  }
}

/// Red `NEW` marker pill used on unread date dividers.
class PikoNewBadge extends StatelessWidget {
  const PikoNewBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return PikoBadgePill(
      label: 'NEW',
      backgroundColor: context.pikoColors.newDividerRed,
      foregroundColor: Colors.white,
      compact: true,
      fontSize: 9,
      letterSpacing: 0.4,
    );
  }
}

/// Gradient `PLUS` subscription pill shown strictly inside profile popovers
/// and full profile modals (never inline next to chat messages).
class PikoPlusBadge extends StatelessWidget {
  const PikoPlusBadge({super.key, this.compact = false, this.plusSince});

  final bool compact;
  final DateTime? plusSince;

  String get tier {
    final months = plusSince == null
        ? 1
        : (DateTime.now().difference(plusSince!).inDays ~/ 30).clamp(1, 60);
    if (months >= 60) return 'amethyst';
    if (months >= 36) return 'emerald';
    if (months >= 24) return 'ruby';
    if (months >= 12) return 'frost';
    if (months >= 6) return 'gold';
    if (months >= 3) return 'silver';
    return 'bronze';
  }

  Color get _color => switch (tier) {
    'silver' => const Color(0xFFB8C5D6),
    'gold' => const Color(0xFFF6C453),
    'frost' => const Color(0xFF80D7FF),
    'ruby' => const Color(0xFFFF657A),
    'emerald' => const Color(0xFF4ED69B),
    'amethyst' => const Color(0xFFB785FF),
    _ => const Color(0xFFC78355),
  };

  @override
  Widget build(BuildContext context) {
    final size = compact ? 22.0 : 25.0;
    final color = '#${_color.toARGB32().toRadixString(16).substring(2)}';
    return Semantics(
      label: 'Yapin Plus $tier badge',
      image: true,
      child: SizedBox(
        width: size,
        height: size,
        child: SvgPicture.string(
          '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">'
          '<path d="M16 2.5 28 7v8.4c0 7.1-4.9 11.6-12 14.1C8.9 27 4 22.5 4 15.4V7z" fill="$color" fill-opacity=".2" stroke="$color" stroke-width="2.2"/>'
          '<path d="m16 7 2.2 5.2 5.6.4-4.3 3.6 1.4 5.4-4.9-3-4.9 3 1.4-5.4-4.3-3.6 5.6-.4z" fill="$color"/>'
          '</svg>',
          width: size,
          height: size,
        ),
      ),
    );
  }
}

/// Compact dark bordered server/identity tag pill shown on profiles (e.g. `PIKO`).
class PikoServerTagBadge extends StatelessWidget {
  const PikoServerTagBadge({super.key, required this.tag});

  final String tag;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return PikoBadgePill(
      label: tag.toUpperCase(),
      backgroundColor: colors.composerBg,
      foregroundColor: colors.textSecondary,
      borderColor: colors.borderStrong,
      fontSize: 9.5,
      letterSpacing: 0.4,
    );
  }
}

/// Tooltipped small badge icon used on profile badge bars.
class PikoProfileBadgeChip extends StatelessWidget {
  const PikoProfileBadgeChip({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return PikoTooltip(
      label: label,
      artwork: Icon(icon, size: 44, color: color),
      description: switch (label) {
        'Staff' => 'Member of the Yapin team',
        'Partner' => 'Yapin community partner',
        'Early Supporter' => 'Supported Yapin early on',
        'Bug Hunter' => 'Helped find bugs in Yapin',
        _ => null,
      },
      child: Semantics(
        label: label,
        image: true,
        child: SizedBox(
          width: 24,
          height: 24,
          child: Icon(icon, size: 17, color: color),
        ),
      ),
    );
  }
}

/// Scalloped official / partner home badge reused on server tooltips, headers,
/// and invite cards.
class PartnerHomeBadge extends StatelessWidget {
  const PartnerHomeBadge({super.key, this.size = 16});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Icon(LucideIcons.verified, size: size, color: Colors.white),
          Icon(
            LucideIcons.home,
            size: size * 0.56,
            color: const Color(0xFF1A1D24),
          ),
        ],
      ),
    );
  }
}

/// Reusable channel-type icon picking a distinct glyph for rules, stages,
/// voice rooms, forums, threads, tickets, announcements, read-only, private,
/// DM, and standard text channels.
class PikoChannelIcon extends StatelessWidget {
  const PikoChannelIcon({
    super.key,
    required this.channel,
    this.isRules = false,
    this.size = 17,
    this.color,
  });

  final YapinChannel channel;
  final bool isRules;
  final double size;
  final Color? color;

  static IconData iconFor(YapinChannel channel, {bool isRules = false}) {
    if (channel.isDm) return LucideIcons.atSign;
    final lowerName = (channel.name ?? '').toLowerCase();
    if (isRules || lowerName == 'rules' || lowerName == 'rules-and-info') {
      return LucideIcons.gavel;
    }
    if (channel.isVoice) {
      return channel.stage ? LucideIcons.radio : LucideIcons.volume2;
    }
    if (channel.isForum) return LucideIcons.messagesSquare;
    if (channel.isThread) return LucideIcons.cornerDownRight;
    if (channel.isTicket) return LucideIcons.ticket;
    if (lowerName == 'announcements' ||
        lowerName == 'announcement' ||
        lowerName == 'updates' ||
        lowerName == 'news') {
      return LucideIcons.megaphone;
    }
    if (channel.readOnly) return LucideIcons.bookOpen;
    if (channel.isPrivate) return LucideIcons.lock;
    return LucideIcons.tag;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Icon(
      iconFor(channel, isRules: isRules),
      size: size,
      color: color ?? colors.textMuted,
    );
  }
}

/// Profile badge bar rendering `BOT`, `PLUS`, verified, level, and
/// other profile badges. `PikoPlusBadge` is strictly rendered here (and never
/// inline next to chat messages).
class PikoProfileBadgeStrip extends StatelessWidget {
  const PikoProfileBadgeStrip({
    super.key,
    required this.profile,
    this.compact = false,
  });

  final YapinProfile profile;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final chips = <Widget>[];
    final isBot = profile.badges.contains('bot');
    if (isBot) {
      chips.add(
        const PikoTooltip(
          label: 'Bot account',
          artwork: Icon(LucideIcons.bot, size: 44),
          child: PikoBotBadge(),
        ),
      );
    }
    if (profile.isPlus) {
      chips.add(
        PikoTooltip(
          label: 'Yapin Plus',
          artwork: PikoPlusBadge(plusSince: profile.plusSince),
          child: PikoPlusBadge(compact: compact, plusSince: profile.plusSince),
        ),
      );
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
      chips.add(_PikoLevelBadge(level: profile.accountLevel!));
    }
    final activeStreak = profile.chatStreak?.activeCount ?? 0;
    if (activeStreak > 0) {
      chips.add(
        PikoProfileBadgeChip(
          icon: LucideIcons.flame,
          label: '$activeStreak day chat streak',
          color: const Color(0xFFFF8A4C),
        ),
      );
    }
    for (final raw in profile.badges) {
      final b = raw.toLowerCase();
      if (b == 'bot' || b == 'plus' || b == 'server_tag') continue;
      final spec = _badgeSpec(b);
      chips.add(
        PikoProfileBadgeChip(icon: spec.$1, label: spec.$2, color: spec.$3),
      );
    }

    if (chips.isEmpty) return const SizedBox.shrink();
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.composerBg,
        borderRadius: BorderRadius.circular(PikoRadii.md),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Wrap(
          spacing: 4,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: chips,
        ),
      ),
    );
  }

  (IconData, String, Color) _badgeSpec(String key) {
    final normalized = key.replaceAll('_', ' ').trim();
    final label = normalized.isEmpty
        ? 'Yapin badge'
        : normalized
              .split(' ')
              .map(
                (part) => part.isEmpty
                    ? ''
                    : '${part[0].toUpperCase()}${part.substring(1)}',
              )
              .join(' ');
    switch (key) {
      case 'staff':
      case 'management':
      case 'head_mod':
      case 'mod':
      case 'staff_t1':
      case 'staff_t3':
      case 'staff_t6':
      case 'staff_t12':
      case 'former_staff':
        return (LucideIcons.shield, label, const Color(0xFF818CF8));
      case 'partner':
        return (LucideIcons.home, 'Partner', const Color(0xFF60A5FA));
      case 'early':
      case 'og':
        return (LucideIcons.bolt, 'Early Supporter', const Color(0xFFFBBF24));
      case 'supporter':
        return (LucideIcons.heart, 'Supporter', const Color(0xFFFB7185));
      case 'bug_hunter':
        return (LucideIcons.bug, 'Bug Hunter', const Color(0xFF34D399));
      case 'developer':
      case 'botdev':
        return (LucideIcons.code, 'Bot developer', const Color(0xFF38BDF8));
      case 'creator_1':
      case 'creator_2':
      case 'creator_3':
        return (LucideIcons.video, 'Creator', const Color(0xFFFF6B9D));
      case 'artist':
      case 'lead_artist':
      case 'art_manager':
      case 'head_art_manager':
        return (LucideIcons.palette, label, const Color(0xFFB785FF));
      case 'community_helper':
      case 'community_manager':
      case 'lead_community_manager':
        return (LucideIcons.users, label, const Color(0xFF4ED69B));
      case 'gifter_1':
      case 'gifter_2':
      case 'gifter_3':
      case 'gifter_4':
        return (LucideIcons.gift, 'Yapin Plus gifter', const Color(0xFFF6C453));
      case 'streak_7':
      case 'streak_lv7':
      case 'streak_30':
      case 'streak_lv14':
      case 'streak_100':
      case 'streak_lv30':
      case 'streak_lv90':
      case 'streak_lv180':
      case 'streak_365':
      case 'streak_lv365':
        return (LucideIcons.flame, 'Chat streak', const Color(0xFFFF8A4C));
      default:
        return (LucideIcons.award, label, const Color(0xFFB785FF));
    }
  }
}

class _PikoLevelBadge extends StatelessWidget {
  const _PikoLevelBadge({required this.level});

  final int level;

  @override
  Widget build(BuildContext context) {
    final (label, icon, color) = switch (level) {
      >= 40 => ('Legend', LucideIcons.crown, const Color(0xFFFFD166)),
      >= 30 => ('Cosmic', LucideIcons.orbit, const Color(0xFFB785FF)),
      >= 25 => ('Prismatic', LucideIcons.gem, const Color(0xFF62D5FF)),
      >= 20 => ('Aurora', LucideIcons.sparkles, const Color(0xFF4ED69B)),
      >= 15 => ('Neon', LucideIcons.zap, const Color(0xFFFB7185)),
      >= 10 => ('Gold', LucideIcons.star, const Color(0xFFF6C453)),
      >= 5 => ('Silver', LucideIcons.shield, const Color(0xFFB8C5D6)),
      _ => ('Bronze', LucideIcons.shield, const Color(0xFFC78355)),
    };
    return PikoProfileBadgeChip(
      icon: icon,
      label: '$label level badge',
      color: color,
    );
  }
}
