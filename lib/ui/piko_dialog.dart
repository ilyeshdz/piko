import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'piko_icon_button.dart';
import 'piko_tooltip.dart';
import 'tokens.dart';

/// Shows a centered Piko desktop modal dialog with consistent backdrop,
/// fade, and subtle scale transition.
Future<T?> showPikoDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  String barrierLabel = 'Dismiss dialog',
  Color? barrierColor,
  Duration transitionDuration = const Duration(milliseconds: 140),
}) async {
  final result = await showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: barrierLabel,
    barrierColor: barrierColor ?? Colors.black.withValues(alpha: 0.62),
    transitionDuration: transitionDuration,
    transitionBuilder: (_, animation, _, child) {
      final curved = animation.drive(CurveTween(curve: Curves.easeOutCubic));
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.97, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
    pageBuilder: (dialogContext, _, _) => builder(dialogContext),
  );
  // Keep caller-owned controllers alive until the reverse transition has
  // removed the dialog subtree. Navigator pop futures can resolve earlier.
  await Future<void>.delayed(transitionDuration);
  return result;
}

/// Centered elevated modal chrome that works both inside [showPikoDialog] and
/// when mounted directly in a widget tree (e.g. in widget tests).
class PikoModalFrame extends StatelessWidget {
  const PikoModalFrame({
    super.key,
    required this.child,
    this.maxWidth = 520,
    this.maxHeight,
    this.padding = EdgeInsets.zero,
    this.insetPadding = const EdgeInsets.all(24),
    this.borderRadius = PikoRadii.xl,
    this.backgroundColor,
    this.borderColor,
    this.clipBehavior = Clip.antiAlias,
  });

  final Widget child;
  final double maxWidth;
  final double? maxHeight;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry insetPadding;
  final double borderRadius;
  final Color? backgroundColor;
  final Color? borderColor;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Center(
      child: Padding(
        padding: insetPadding,
        child: Material(
          color: Colors.transparent,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: maxWidth,
              maxHeight: maxHeight ?? double.infinity,
            ),
            child: Container(
              padding: padding,
              clipBehavior: clipBehavior,
              decoration: BoxDecoration(
                color: backgroundColor ?? colors.surfaceElevated,
                borderRadius: BorderRadius.circular(borderRadius),
                border: Border.all(color: borderColor ?? colors.borderStrong),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.65),
                    blurRadius: 36,
                    offset: const Offset(0, 14),
                  ),
                ],
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Standard Piko dialog layout with title, optional subtitle, close button,
/// scrollable content area, and right-aligned action bar.
class PikoDialog extends StatelessWidget {
  const PikoDialog({
    super.key,
    required this.title,
    this.subtitle,
    required this.content,
    this.actions = const <Widget>[],
    this.maxWidth = 460,
    this.maxHeight,
    this.padding = const EdgeInsets.all(20),
    this.showCloseButton = true,
    this.onClose,
    this.scrollable = true,
    this.backgroundColor,
    this.borderColor,
  });

  final String title;
  final String? subtitle;
  final Widget content;
  final List<Widget> actions;
  final double maxWidth;
  final double? maxHeight;
  final EdgeInsetsGeometry padding;
  final bool showCloseButton;
  final VoidCallback? onClose;
  final bool scrollable;
  final Color? backgroundColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final body = scrollable
        ? Flexible(child: SingleChildScrollView(child: content))
        : content;

    return PikoModalFrame(
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      padding: padding,
      backgroundColor: backgroundColor,
      borderColor: borderColor,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!,
                        style: TextStyle(color: colors.textMuted, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
              if (showCloseButton) ...<Widget>[
                const SizedBox(width: 8),
                PikoIconButton(
                  icon: LucideIcons.x,
                  tooltip: 'Close',
                  shortcuts: const <String>['ESC'],
                  tooltipDirection: PikoTooltipDirection.bottom,
                  onPressed: onClose ?? () => Navigator.of(context).maybePop(),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          body,
          if (actions.isNotEmpty) ...<Widget>[
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                for (var i = 0; i < actions.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: 8),
                  actions[i],
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}
