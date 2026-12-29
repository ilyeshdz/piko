import 'package:material_ui/material_ui.dart';

import '../core/models/channel.dart';
import 'tokens.dart';

/// Compact blurple `BOT` badge for the member list and profile cards.
class PikoBotBadge extends StatelessWidget {
  const PikoBotBadge({super.key, this.label = 'BOT'});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: colors.accent,
        borderRadius: BorderRadius.circular(PikoRadii.xs),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
          height: 1.1,
        ),
      ),
    );
  }
}

/// Bordered role pill (`● Role Name`) shown inside profile cards.
class PikoRolePill extends StatelessWidget {
  const PikoRolePill({
    super.key,
    required this.name,
    this.color,
  });

  final String name;
  final Color? color;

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
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
            ),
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
    final colors = context.pikoColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: colors.newDividerRed,
        borderRadius: BorderRadius.circular(3),
      ),
      child: const Text(
        'NEW',
        style: TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
        ),
      ),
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
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5 : 6.5,
        vertical: compact ? 1.5 : 2,
      ),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: <Color>[Color(0xFFFB6C5B), Color(0xFF9B5CF6)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(PikoRadii.xs),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.auto_awesome_rounded,
            size: compact ? 9.5 : 10.5,
            color: Colors.white,
          ),
          const SizedBox(width: 3),
          Text(
            'PLUS',
            style: TextStyle(
              color: Colors.white,
              fontSize: compact ? 8.5 : 9.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.45,
              height: 1.1,
            ),
          ),
        ],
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5),
      decoration: BoxDecoration(
        color: colors.composerBg,
        borderRadius: BorderRadius.circular(PikoRadii.xs),
        border: Border.all(color: colors.borderStrong),
      ),
      child: Text(
        tag.toUpperCase(),
        style: TextStyle(
          color: colors.textSecondary,
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
          height: 1.1,
        ),
      ),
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
    final colors = context.pikoColors;
    return Tooltip(
      message: label,
      child: Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: colors.composerBg,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: colors.borderStrong),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 12.5, color: color),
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
    if (channel.isDm) return Icons.alternate_email_rounded;
    final lowerName = (channel.name ?? '').toLowerCase();
    if (isRules || lowerName == 'rules' || lowerName == 'rules-and-info') {
      return Icons.gavel_rounded;
    }
    if (channel.isVoice) {
      return channel.stage ? Icons.podcasts_rounded : Icons.volume_up_rounded;
    }
    if (channel.isForum) return Icons.forum_outlined;
    if (channel.isThread) return Icons.subdirectory_arrow_right_rounded;
    if (channel.isTicket) return Icons.confirmation_number_outlined;
    if (lowerName == 'announcements' ||
        lowerName == 'announcement' ||
        lowerName == 'updates' ||
        lowerName == 'news') {
      return Icons.campaign_rounded;
    }
    if (channel.readOnly) return Icons.menu_book_outlined;
    if (channel.isPrivate) return Icons.lock_outline_rounded;
    return Icons.tag_rounded;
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
