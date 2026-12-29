import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'piko_icon_button.dart';
import 'tokens.dart';

enum PikoBannerVariant { info, success, warning, danger }

/// Inline feedback card or full-bleed strip notice for info, success, warning,
/// and error states.
class PikoBanner extends StatelessWidget {
  const PikoBanner({
    super.key,
    required this.message,
    this.variant = PikoBannerVariant.info,
    this.icon,
    this.onDismiss,
    this.fullBleed = false,
  });

  final String message;
  final PikoBannerVariant variant;
  final IconData? icon;
  final VoidCallback? onDismiss;
  final bool fullBleed;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final (Color accent, Color bg, Color borderColor, IconData defaultIcon) =
        switch (variant) {
          PikoBannerVariant.info => (
            colors.accent,
            colors.accentSoft,
            colors.accent.withValues(alpha: 0.35),
            LucideIcons.info,
          ),
          PikoBannerVariant.success => (
            colors.online,
            colors.online.withValues(alpha: 0.14),
            colors.online.withValues(alpha: 0.35),
            LucideIcons.circleCheck,
          ),
          PikoBannerVariant.warning => (
            colors.idle,
            colors.idle.withValues(alpha: 0.14),
            colors.idle.withValues(alpha: 0.35),
            LucideIcons.triangleAlert,
          ),
          PikoBannerVariant.danger => (
            colors.danger,
            colors.danger.withValues(alpha: 0.12),
            colors.danger.withValues(alpha: 0.35),
            LucideIcons.circleAlert,
          ),
        };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: fullBleed ? 14 : 10,
        vertical: fullBleed ? 7 : 9,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: fullBleed ? null : BorderRadius.circular(PikoRadii.md),
        border: fullBleed
            ? Border(bottom: BorderSide(color: colors.border))
            : Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: fullBleed
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon ?? defaultIcon, size: 15, color: accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 12.5,
                height: 1.35,
              ),
            ),
          ),
          if (onDismiss != null) ...<Widget>[
            const SizedBox(width: 6),
            PikoIconButton(
              icon: LucideIcons.x,
              tooltip: 'Dismiss',
              size: 24,
              iconSize: 14,
              onPressed: onDismiss,
            ),
          ],
        ],
      ),
    );
  }
}
