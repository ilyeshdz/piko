import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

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
  const PikoPlusBadge({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return PikoBadgePill(
      label: 'PLUS',
      icon: LucideIcons.sparkles,
      gradient: const LinearGradient(
        colors: <Color>[Color(0xFFFB6C5B), Color(0xFF9B5CF6)],
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
      ),
      foregroundColor: Colors.white,
      compact: compact,
      letterSpacing: 0.45,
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

/// Profile badge bar rendering `BOT`, `PLUS`, server tag, verified, level, and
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
          artwork: const PikoPlusBadge(),
          child: PikoPlusBadge(compact: compact),
        ),
      );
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
