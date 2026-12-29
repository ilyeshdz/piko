import 'package:material_ui/material_ui.dart';

import 'piko_tooltip.dart';
import 'tokens.dart';

/// Item descriptor for [PikoPopoverSurface] and [showPikoPopoverMenu].
class PikoMenuEntry {
  const PikoMenuEntry({
    this.label = '',
    this.icon,
    this.leadingWidget,
    this.shortcuts = const <String>[],
    this.hasSubmenu = false,
    this.isDanger = false,
    this.isDivider = false,
    this.onTap,
  });

  const PikoMenuEntry.divider()
      : label = '',
        icon = null,
        leadingWidget = null,
        shortcuts = const <String>[],
        hasSubmenu = false,
        isDanger = false,
        isDivider = true,
        onTap = null;

  final String label;
  final IconData? icon;
  final Widget? leadingWidget;
  final List<String> shortcuts;
  final bool hasSubmenu;
  final bool isDanger;
  final bool isDivider;
  final VoidCallback? onTap;
}

/// Dark floating popover card container.
class PikoPopoverSurface extends StatelessWidget {
  const PikoPopoverSurface({
    super.key,
    required this.child,
    this.width,
    this.padding = const EdgeInsets.all(6),
  });

  final Widget child;
  final double? width;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Material(
      color: Colors.transparent,
      child: Container(
        width: width,
        padding: padding,
        decoration: BoxDecoration(
          color: colors.surfaceElevated,
          borderRadius: BorderRadius.circular(PikoRadii.lg),
          border: Border.all(color: colors.borderStrong),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.56),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: child,
      ),
    );
  }
}

/// Renders a list of [PikoMenuEntry] rows for floating popover and context menus.
class PikoMenuList extends StatelessWidget {
  const PikoMenuList({
    super.key,
    required this.entries,
    this.onItemSelected,
  });

  final List<PikoMenuEntry> entries;
  final VoidCallback? onItemSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final entry in entries)
          if (entry.isDivider)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
              child: Divider(height: 1, color: colors.border),
            )
          else
            _MenuRow(
              entry: entry,
              onPressed: () {
                onItemSelected?.call();
                entry.onTap?.call();
              },
            ),
      ],
    );
  }
}

class _MenuRow extends StatefulWidget {
  const _MenuRow({required this.entry, required this.onPressed});

  final PikoMenuEntry entry;
  final VoidCallback onPressed;

  @override
  State<_MenuRow> createState() => _MenuRowState();
}

class _MenuRowState extends State<_MenuRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final entry = widget.entry;
    final fg = entry.isDanger ? colors.danger : colors.textPrimary;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: _hovered ? colors.hoverBg : Colors.transparent,
            borderRadius: BorderRadius.circular(PikoRadii.sm),
          ),
          child: Row(
            children: <Widget>[
              if (entry.leadingWidget != null) ...<Widget>[
                entry.leadingWidget!,
                const SizedBox(width: 9),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      entry.label,
                      style: TextStyle(
                        color: fg,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (entry.shortcuts.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          for (var i = 0;
                              i < entry.shortcuts.length;
                              i++) ...<Widget>[
                            if (i > 0) const SizedBox(width: 3),
                            PikoKeycap(entry.shortcuts[i]),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (entry.icon != null)
                Icon(
                  entry.icon,
                  size: 16,
                  color: entry.isDanger ? colors.danger : colors.textSecondary,
                ),
              if (entry.hasSubmenu)
                Icon(
                  Icons.chevron_right_rounded,
                  size: 17,
                  color: colors.textMuted,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows a dismissible floating menu anchored to a screen [position].
Future<void> showPikoPopoverMenu({
  required BuildContext context,
  required Offset position,
  required List<PikoMenuEntry> entries,
  double width = 230,
  bool anchorBottom = false,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss menu',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 90),
    pageBuilder: (dialogContext, _, _) {
      final size = MediaQuery.of(dialogContext).size;
      final left = position.dx.clamp(12.0, size.width - width - 12.0);
      return Stack(
        children: <Widget>[
          Positioned(
            left: left,
            top: anchorBottom ? null : position.dy.clamp(38.0, size.height - 220),
            bottom: anchorBottom
                ? (size.height - position.dy).clamp(16.0, size.height - 48)
                : null,
            child: PikoPopoverSurface(
              width: width,
              child: PikoMenuList(
                entries: entries,
                onItemSelected: () => Navigator.of(dialogContext).pop(),
              ),
            ),
          ),
        ],
      );
    },
  );
}
