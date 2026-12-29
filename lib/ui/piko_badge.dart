import 'package:material_ui/material_ui.dart';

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
