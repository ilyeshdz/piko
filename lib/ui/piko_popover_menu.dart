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
    this.submenuEntries,
    this.checked,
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
        submenuEntries = null,
        checked = null,
        isDanger = false,
        isDivider = true,
        onTap = null;

  final String label;
  final IconData? icon;
  final Widget? leadingWidget;
  final List<String> shortcuts;
  final bool hasSubmenu;
  final List<PikoMenuEntry>? submenuEntries;
  final bool? checked;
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

/// Renders a list of [PikoMenuEntry] rows with optional nested submenu view
/// (`< More`) and checkbox indicators for floating popover and context menus.
class PikoMenuList extends StatefulWidget {
  const PikoMenuList({
    super.key,
    required this.entries,
    this.onItemSelected,
  });

  final List<PikoMenuEntry> entries;
  final VoidCallback? onItemSelected;

  @override
  State<PikoMenuList> createState() => _PikoMenuListState();
}

class _PikoMenuListState extends State<PikoMenuList> {
  final List<(String, List<PikoMenuEntry>)> _stack =
      <(String, List<PikoMenuEntry>)>[];

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final activeTitle = _stack.isEmpty ? null : _stack.last.$1;
    final activeEntries = _stack.isEmpty ? widget.entries : _stack.last.$2;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (activeTitle != null) ...<Widget>[
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _stack.removeLast()),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.chevron_left_rounded,
                      size: 18,
                      color: colors.textSecondary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      activeTitle,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 6),
            child: Divider(height: 1, color: colors.border),
          ),
        ],
        for (final entry in activeEntries)
          if (entry.isDivider)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
              child: Divider(height: 1, color: colors.border),
            )
          else
            _MenuRow(
              entry: entry,
              onPressed: () {
                if (entry.submenuEntries != null &&
                    entry.submenuEntries!.isNotEmpty) {
                  setState(
                    () => _stack.add((entry.label, entry.submenuEntries!)),
                  );
                  return;
                }
                widget.onItemSelected?.call();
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
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: _hovered
                ? (entry.isDanger
                    ? colors.danger.withValues(alpha: 0.14)
                    : colors.hoverBg)
                : Colors.transparent,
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
              if (entry.checked != null)
                Container(
                  width: 17,
                  height: 17,
                  decoration: BoxDecoration(
                    color: entry.checked! ? colors.accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color:
                          entry.checked! ? colors.accent : colors.borderStrong,
                    ),
                  ),
                  child: entry.checked!
                      ? const Icon(
                          Icons.check_rounded,
                          size: 13,
                          color: Colors.white,
                        )
                      : null,
                )
              else if (entry.icon != null)
                Icon(
                  entry.icon,
                  size: 16,
                  color: entry.isDanger ? colors.danger : colors.textSecondary,
                ),
              if (entry.hasSubmenu ||
                  (entry.submenuEntries != null &&
                      entry.submenuEntries!.isNotEmpty))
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
            top: anchorBottom ? null : position.dy.clamp(38.0, size.height - 290),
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
