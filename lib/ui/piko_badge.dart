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

  @override
  Widget build(BuildContext context) {
    const size = 22.0;
    return Semantics(
      label: 'Yapin Plus $tier badge',
      image: true,
      child: _PikoBadgeArt(path: 'assets/badges/plus_$tier.png', size: size),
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
class _PikoBadgeArt extends StatelessWidget {
  const _PikoBadgeArt({required this.path, required this.size});

  final String path;
  final double size;

  @override
  Widget build(BuildContext context) {
    final canvasSize = size * (32 / 24);
    return SizedBox(
      width: size,
      height: size,
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.center,
          minWidth: canvasSize,
          maxWidth: canvasSize,
          minHeight: canvasSize,
          maxHeight: canvasSize,
          child: Image.asset(
            path,
            width: canvasSize,
            height: canvasSize,
            fit: BoxFit.fill,
            filterQuality: FilterQuality.high,
            cacheWidth: (canvasSize * 2).round(),
            cacheHeight: (canvasSize * 2).round(),
          ),
        ),
      ),
    );
  }
}

class PikoProfileBadgeChip extends StatelessWidget {
  const PikoProfileBadgeChip({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    this.assetPath,
  });

  final IconData icon;
  final String label;
  final Color color;
  final String? assetPath;

  Widget _artwork(double size) => assetPath == null
      ? Icon(icon, size: size, color: color)
      : _PikoBadgeArt(path: assetPath!, size: size);

  String get _description {
    return switch (label) {
      'Bot' || 'Bot account' => 'Owner-run bot account.',
      'Bot Developer' => 'Builds bots for Yapin.',
      'Yapin Bot' => 'Made and run by Yapin.',
      'Verified Bot' => 'Bot checked by Yapin.',
      'Verified' => 'Verified profile identity.',
      _ when label.startsWith('Verified:') => 'Verified profile identity.',
      'Yapin Partner' => 'Owns an active Yapin Partner server.',
      'Yapin Management' => 'Runs Yapin’s staff team.',
      'Early Bird' => 'Here from the start.',
      'OG' => 'One of Yapin’s first 1,000 members.',
      'Bug Hunter' => 'Found and reported a real bug.',
      'Bronze' => 'Account levels 1–4.',
      'Silver' => 'Account levels 5–9.',
      'Gold' => 'Account levels 10–14.',
      'Neon' => 'Account levels 15–19.',
      'Aurora' => 'Account levels 20–24.',
      'Prismatic' => 'Account levels 25–29.',
      'Cosmic' => 'Account levels 30–39.',
      'Legend' => 'Account level 40+.',
      'Supporter' => 'Supports Yapin.',
      'Lead Manager' => 'Leads Yapin Management.',
      'Head Moderator' => 'Leads Yapin’s moderator team.',
      'Moderator' => 'Yapin moderator.',
      'Art Manager' => 'Staff in the Official Yapper Artists server.',
      'Dev Manager' => 'Staff in the Yapper Developers server.',
      'Head Art Manager' => 'Leads Yapin’s art staff.',
      'Lead Artist' => 'Leads Yapin’s art staff.',
      'Art Moderator' => 'Reviews decorations for Yapin.',
      'Staff' => 'Yapin staff member.',
      '1 Month on Staff' => 'Staff member for one month.',
      '3 Months on Staff' => 'Staff member for three months.',
      '6 Months on Staff' => 'Staff member for six months.',
      '1 Year on Staff' => 'Staff member for one year.',
      'Former Staff' => 'Previously on the Yapin staff team.',
      'Developer' => 'Works on Yapin.',
      'Lead Community Manager' => 'Leads Yapin Community Managers.',
      'Community Manager' => 'Helps run the Yapin community.',
      'Creator' => 'Creator Program member.',
      'Pro Creator' => 'Pro tier of the Creator Program.',
      'Elite Creator' => 'Top tier of the Creator Program.',
      'Community Helper' => 'Helps people in the community.',
      'Artist' => 'Creates decorations and profile effects.',
      'Gifter' => 'Gifts Plus to people.',
      'Big Gifter' => 'Gifted Plus 10+ times.',
      'Super Gifter' => 'Gifted Plus 25+ times.',
      'Legendary Gifter' => 'Gifted Plus 50+ times.',
      '7 Day Streak' => 'Chatted 7 days in a row.',
      '14 Day Streak' => 'Chatted 14 days in a row.',
      '30 Day Streak' => 'Chatted 30 days in a row.',
      '90 Day Streak' => 'Chatted 90 days in a row.',
      '100 Day Streak' => 'Chatted 100 days in a row.',
      '180 Day Streak' => 'Chatted 180 days in a row.',
      '365 Day Streak' => 'Chatted every day for a year.',
      'Advent 2026' => 'Opened every Advent door through door 24.',
      'Advent Completionist' => 'Opened every Advent door in 2026.',
      _ when label.startsWith('Santa 2026') =>
        'Gifting Season 2026 • ${label.split(' ').last}.',
      'Translator' => 'Helped translate Yapin.',
      'Event Winner' => 'Won a Yapin community event.',
      _ when label.startsWith('Verified:') => 'Identity verified by Yapin.',
      _ when label.endsWith('level badge') => _levelDescription(label),
      _ when label.startsWith('Yapin Plus ') => _plusDescription(label),
      _ => 'Yapin profile badge.',
    };
  }

  String _levelDescription(String value) {
    final tier = value.split(' ').first.toLowerCase();
    final range = switch (tier) {
      'bronze' => 'Levels 1–4.',
      'silver' => 'Levels 5–9.',
      'gold' => 'Levels 10–14.',
      'neon' => 'Levels 15–19.',
      'aurora' => 'Levels 20–24.',
      'prismatic' => 'Levels 25–29.',
      'cosmic' => 'Levels 30–39.',
      _ => 'Level 40 and above.',
    };
    return 'Account level • $range';
  }

  String _plusDescription(String value) {
    final tier = value.split(' ').last.toLowerCase();
    final months = switch (tier) {
      'silver' => '3–5 months',
      'gold' => '6–11 months',
      'frost' => '12–23 months',
      'ruby' => '24–35 months',
      'emerald' => '36–59 months',
      'amethyst' => '60+ months',
      _ => '1–2 months',
    };
    return 'Yapin Plus • $months.';
  }

  @override
  Widget build(BuildContext context) {
    return PikoTooltip(
      label: label,
      artwork: _artwork(44),
      description: _description,
      child: Semantics(
        label: label,
        image: true,
        child: SizedBox(width: 22, height: 22, child: _artwork(22)),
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
        const PikoProfileBadgeChip(
          icon: LucideIcons.bot,
          label: 'Bot',
          color: Color(0xFF80CFFF),
          assetPath: 'assets/badges/bot.png',
        ),
      );
    }
    if (profile.isPlus) {
      final badge = PikoPlusBadge(plusSince: profile.plusSince);
      chips.add(
        PikoTooltip(
          label: 'Yapin Plus ${badge.tier}',
          artwork: PikoPlusBadge(plusSince: profile.plusSince),
          description: _plusBadgeDescription(badge.tier),
          child: badge,
        ),
      );
    }
    if (profile.isVerified) {
      chips.add(
        PikoProfileBadgeChip(
          icon: LucideIcons.verified,
          label: 'Verified: ${profile.verifiedAs}',
          color: const Color(0xFF38BDF8),
          assetPath: 'assets/badges/verified.png',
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
          label: '${_streakAsset(activeStreak).substring(7)}-day Streak',
          color: const Color(0xFFFF8A4C),
          assetPath: 'assets/badges/${_streakAsset(activeStreak)}.png',
        ),
      );
    }
    for (final raw in profile.badges) {
      final b = raw.toLowerCase();
      if (b == 'bot' || b == 'plus' || b == 'server_tag') continue;
      final spec = _badgeSpec(b);
      chips.add(
        PikoProfileBadgeChip(
          icon: spec.$1,
          label: spec.$2,
          color: spec.$3,
          assetPath: spec.$4 == null ? null : 'assets/badges/${spec.$4}.png',
        ),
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
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: chips,
        ),
      ),
    );
  }

  String _streakAsset(int days) {
    if (days >= 365) return 'streak_365';
    if (days >= 180) return 'streak_180';
    if (days >= 90) return 'streak_90';
    if (days >= 30) return 'streak_30';
    if (days >= 14) return 'streak_14';
    return 'streak_7';
  }

  String _plusBadgeDescription(String tier) {
    final months = switch (tier) {
      'silver' => '3–5 months',
      'gold' => '6–11 months',
      'frost' => '12–23 months',
      'ruby' => '24–35 months',
      'emerald' => '36–59 months',
      'amethyst' => '60 months or more',
      _ => '1–2 months',
    };
    return 'Plus membership • $months.';
  }

  (IconData, String, Color, String?) _badgeSpec(String key) {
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
      case 'dev_manager':
      case 'staff_t1':
      case 'staff_t3':
      case 'staff_t6':
      case 'staff_t12':
      case 'former_staff':
      case 'lead_manager':
        return (
          LucideIcons.shield,
          switch (key) {
            'staff' => 'Staff',
            'management' => 'Yapin Management',
            'head_mod' => 'Head Moderator',
            'mod' => 'Moderator',
            'dev_manager' => 'Dev Manager',
            'staff_t1' => '1 Month on Staff',
            'staff_t3' => '3 Months on Staff',
            'staff_t6' => '6 Months on Staff',
            'staff_t12' => '1 Year on Staff',
            'former_staff' => 'Former Staff',
            'lead_manager' => 'Lead Manager',
            _ => 'Staff',
          },
          const Color(0xFF818CF8),
          switch (key) {
            'management' || 'lead_manager' => 'management',
            'dev_manager' => 'dev_manager',
            'head_mod' => 'head_mod',
            'mod' => 'mod',
            'staff_t1' => 'staff_t1',
            'staff_t3' => 'staff_t3',
            'staff_t6' => 'staff_t6',
            'staff_t12' => 'staff_t12',
            'former_staff' => 'former_staff',
            _ => 'staff',
          },
        );
      case 'partner':
        return (
          LucideIcons.home,
          'Yapin Partner',
          const Color(0xFF60A5FA),
          'partner',
        );
      case 'verified':
        return (
          LucideIcons.verified,
          'Verified',
          const Color(0xFF38BDF8),
          'verified',
        );
      case 'early':
        return (
          LucideIcons.bolt,
          'Early Bird',
          const Color(0xFFFBBF24),
          'early',
        );
      case 'og':
        return (LucideIcons.bolt, 'OG', const Color(0xFFFBBF24), 'early');
      case 'supporter':
        return (LucideIcons.heart, 'Supporter', const Color(0xFFFB7185), null);
      case 'bug_hunter':
        return (
          LucideIcons.bug,
          'Bug Hunter',
          const Color(0xFF34D399),
          'bug_hunter',
        );
      case 'developer':
        return (
          LucideIcons.code,
          'Developer',
          const Color(0xFF38BDF8),
          'developer',
        );
      case 'bot_dev':
      case 'botdev':
        return (
          LucideIcons.code,
          'Bot Developer',
          const Color(0xFF38BDF8),
          'bot_dev',
        );
      case 'creator_1':
        return (
          LucideIcons.video,
          'Creator',
          const Color(0xFFFF6B9D),
          'creator_1',
        );
      case 'creator_2':
        return (
          LucideIcons.video,
          'Pro Creator',
          const Color(0xFFFF6B9D),
          'creator_2',
        );
      case 'creator_3':
        return (
          LucideIcons.video,
          'Elite Creator',
          const Color(0xFFFF6B9D),
          'creator_3',
        );
      case 'artist':
      case 'lead_artist':
      case 'art_manager':
      case 'head_art_manager':
      case 'art_moderator':
        return (LucideIcons.palette, label, const Color(0xFFB785FF), key);
      case 'community_helper':
      case 'community_manager':
      case 'lead_community_manager':
        return (LucideIcons.users, label, const Color(0xFF4ED69B), key);
      case 'gifter_1':
      case 'gifter_2':
      case 'gifter_3':
      case 'gifter_4':
        return (
          LucideIcons.gift,
          switch (key) {
            'gifter_1' => 'Gifter',
            'gifter_2' => 'Big Gifter',
            'gifter_3' => 'Super Gifter',
            _ => 'Legendary Gifter',
          },
          const Color(0xFFF6C453),
          key,
        );
      case 'advent_2026':
        return (
          LucideIcons.calendarDays,
          'Advent 2026',
          const Color(0xFF4ED69B),
          'advent_2026',
        );
      case 'advent_complete':
        return (
          LucideIcons.calendarCheck,
          'Advent Completionist',
          const Color(0xFFF6C453),
          'advent_complete',
        );
      case 'santa_2026':
      case 'santa_2026_2':
      case 'santa_2026_3':
      case 'santa_2026_4':
        final tier = key == 'santa_2026' ? 1 : int.parse(key.substring(11));
        return (
          LucideIcons.gift,
          'Santa 2026, Tier $tier',
          const Color(0xFFFF6B6B),
          key,
        );
      case 'translator':
        return (
          LucideIcons.languages,
          'Translator',
          const Color(0xFF4ED69B),
          'translator',
        );
      case 'event_winner':
        return (
          LucideIcons.trophy,
          'Event Winner',
          const Color(0xFFF6C453),
          'event_winner',
        );
      case 'official_bot':
        return (
          LucideIcons.bot,
          'Yapin Bot',
          const Color(0xFF80CFFF),
          'official_bot',
        );
      case 'verified_bot':
        return (
          LucideIcons.badgeCheck,
          'Verified Bot',
          const Color(0xFF38BDF8),
          'verified_bot',
        );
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
        return (
          LucideIcons.flame,
          switch (key) {
            'streak_7' || 'streak_lv7' => '7-day Streak',
            'streak_lv14' => '14-day Streak',
            'streak_30' || 'streak_lv30' => '30-day Streak',
            'streak_100' || 'streak_lv90' => '90-day Streak',
            'streak_lv180' => '180-day Streak',
            _ => '365-day Streak',
          },
          const Color(0xFFFF8A4C),
          switch (key) {
            'streak_7' || 'streak_lv7' => 'streak_7',
            'streak_30' || 'streak_lv30' => 'streak_30',
            'streak_100' || 'streak_lv90' => 'streak_90',
            'streak_365' || 'streak_lv365' => 'streak_365',
            'streak_lv14' => 'streak_14',
            _ => 'streak_180',
          },
        );
      default:
        return (LucideIcons.award, label, const Color(0xFFB785FF), null);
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
    final asset = switch (level) {
      >= 40 => 'legend',
      >= 30 => 'cosmic',
      >= 25 => 'prismatic',
      >= 20 => 'aurora',
      >= 15 => 'neon',
      >= 10 => 'gold',
      >= 5 => 'silver',
      _ => 'bronze',
    };
    return PikoProfileBadgeChip(
      icon: icon,
      label: label,
      color: color,
      assetPath: 'assets/badges/level_$asset.png',
    );
  }
}
