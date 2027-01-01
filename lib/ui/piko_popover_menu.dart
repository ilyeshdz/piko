import 'dart:math' as math;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'piko_tooltip.dart';
import 'tokens.dart';

/// Item descriptor for [PikoPopoverSurface] and [showPikoPopoverMenu].
class PikoMenuEntry {
  const PikoMenuEntry({
    this.label = '',
    this.description,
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
      description = null,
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
  final String? description;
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
    this.margin,
    this.borderRadius = PikoRadii.lg,
    this.borderColor,
    this.backgroundColor,
    this.clipBehavior = Clip.none,
    this.constraints,
  });

  final Widget child;
  final double? width;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final Color? borderColor;
  final Color? backgroundColor;
  final Clip clipBehavior;
  final BoxConstraints? constraints;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Material(
      color: Colors.transparent,
      child: Container(
        width: width,
        margin: margin,
        padding: padding,
        constraints: constraints,
        clipBehavior: clipBehavior,
        decoration: BoxDecoration(
          color: backgroundColor ?? colors.surfaceElevated,
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(color: borderColor ?? colors.borderStrong),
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
  const PikoMenuList({super.key, required this.entries, this.onItemSelected});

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
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                child: Row(
                  children: <Widget>[
                    Icon(
                      LucideIcons.chevronLeft,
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
      child: Semantics(
        button: true,
        checked: entry.checked,
        label: entry.description == null
            ? entry.label
            : '${entry.label}. ${entry.description}',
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
                      if (entry.description != null) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(
                          entry.description!,
                          style: TextStyle(
                            color: colors.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                      if (entry.shortcuts.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 4),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            for (
                              var i = 0;
                              i < entry.shortcuts.length;
                              i++
                            ) ...<Widget>[
                              if (i > 0) const SizedBox(width: 3),
                              PikoKeycap(entry.shortcuts[i]),
                            ],
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (entry.checked != null) ...<Widget>[
                  const SizedBox(width: 12),
                  Container(
                    width: 17,
                    height: 17,
                    decoration: BoxDecoration(
                      color: entry.checked!
                          ? colors.accent
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: entry.checked!
                            ? colors.accent
                            : colors.borderStrong,
                      ),
                    ),
                    child: entry.checked!
                        ? const Icon(
                            LucideIcons.check,
                            size: 13,
                            color: Colors.white,
                          )
                        : null,
                  ),
                ] else if (entry.icon != null) ...<Widget>[
                  const SizedBox(width: 12),
                  Icon(
                    entry.icon,
                    size: 16,
                    color: entry.isDanger
                        ? colors.danger
                        : colors.textSecondary,
                  ),
                ],
                if (entry.hasSubmenu ||
                    (entry.submenuEntries != null &&
                        entry.submenuEntries!.isNotEmpty))
                  Icon(
                    LucideIcons.chevronRight,
                    size: 17,
                    color: colors.textMuted,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows a dismissible transparent-barrier popover overlay.
Future<T?> showPikoPopover<T>({
  required BuildContext context,
  required Widget Function(BuildContext dialogContext) builder,
  String barrierLabel = 'Dismiss popover',
  Duration transitionDuration = const Duration(milliseconds: 110),
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: barrierLabel,
    barrierColor: Colors.transparent,
    transitionDuration: transitionDuration,
    transitionBuilder: (_, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
    pageBuilder: (dialogContext, _, _) => builder(dialogContext),
  );
}

/// Converts a global pointer or render-box position to the root overlay's
/// coordinate space. The overlay may be inside the app zoom transform.
Offset pikoPopoverLocalPosition(BuildContext context, Offset globalPosition) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  final box = overlay?.context.findRenderObject();
  if (box is RenderBox && box.hasSize) return box.globalToLocal(globalPosition);
  return globalPosition;
}

/// Converts a global rectangle to the root overlay's coordinate space.
Rect pikoPopoverLocalRect(BuildContext context, Rect globalRect) {
  final topLeft = pikoPopoverLocalPosition(context, globalRect.topLeft);
  final bottomRight = pikoPopoverLocalPosition(context, globalRect.bottomRight);
  return Rect.fromPoints(topLeft, bottomRight);
}

/// Computes a viewport-safe rectangle for a floating panel anchored to
/// [anchor] in overlay coordinates.
///
/// The panel opens below the anchor when there is enough room, otherwise it
/// flips above. If neither side fits the desired height it uses the side with
/// more room. Horizontally it centers on the anchor and clamps to [margin].
Rect pikoPopoverRect({
  required Rect anchor,
  required Size viewport,
  required Size desired,
  double margin = 12,
  double gap = 8,
}) {
  final safeWidth = math.max(0.0, viewport.width - margin * 2);
  final safeHeight = math.max(0.0, viewport.height - margin * 2);
  final width = math.min(desired.width, safeWidth);
  final height = math.min(desired.height, safeHeight);

  final belowSpace = viewport.height - margin - (anchor.bottom + gap);
  final aboveSpace = anchor.top - gap - margin;
  final belowFits = belowSpace >= height;
  final aboveFits = aboveSpace >= height;
  double top;
  if (belowFits || (!aboveFits && belowSpace >= aboveSpace)) {
    top = anchor.bottom + gap;
    top = math.min(top, viewport.height - margin - height);
  } else {
    top = anchor.top - gap - height;
    top = math.max(top, margin);
  }
  top = top.clamp(margin, viewport.height - margin - height).toDouble();

  final maxLeft = math.max(margin, viewport.width - margin - width);
  final left = (anchor.center.dx - width / 2)
      .clamp(math.min(margin, maxLeft), maxLeft)
      .toDouble();

  return Rect.fromLTWH(left, top, width, height);
}

/// Shows a dismissible floating menu anchored to a screen [position].
Future<void> showPikoPopoverMenu({
  required BuildContext context,
  required Offset position,
  required List<PikoMenuEntry> entries,
  double width = 230,
  bool anchorBottom = false,
  int? maxVisibleItems,
  bool openBelow = false,
}) {
  final localPosition = pikoPopoverLocalPosition(context, position);
  return showPikoPopover<void>(
    context: context,
    barrierLabel: 'Dismiss menu',
    transitionDuration: const Duration(milliseconds: 90),
    builder: (dialogContext) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final menuWidth = math.min(width, math.max(0.0, size.width - 24));
          final maxLeft = math.max(12.0, size.width - menuWidth - 12.0);
          final left = localPosition.dx.clamp(12.0, maxLeft);
          final viewportMaxHeight = math.max(0.0, size.height - 24);
          final visibleCount = maxVisibleItems == null
              ? entries.length
              : math.min(entries.length, math.max(1, maxVisibleItems));
          final preferredHeight = math.min(
            viewportMaxHeight,
            visibleCount * 38.0 + 12.0,
          );
          final belowTop = localPosition.dy.clamp(12.0, size.height - 12);
          final belowHeight = math.max(0.0, size.height - belowTop - 12);
          final estimatedHeight = openBelow
              ? math.min(preferredHeight, belowHeight)
              : preferredHeight;
          final useBottomAnchor = anchorBottom && !openBelow;
          final anchorBottomOffset = (size.height - localPosition.dy)
              .clamp(12.0, math.max(12.0, size.height - 12.0))
              .toDouble();
          final maxMenuHeight = useBottomAnchor
              ? math.min(
                  preferredHeight,
                  math.max(0.0, size.height - anchorBottomOffset - 12.0),
                )
              : math.min(
                  estimatedHeight,
                  math.max(0.0, size.height - (openBelow ? belowTop : localPosition.dy.clamp(12.0, math.max(12.0, size.height - estimatedHeight - 12)).toDouble()) - 12.0),
                );
          final top = openBelow
              ? belowTop
              : localPosition.dy
                    .clamp(
                      12.0,
                      math.max(12.0, size.height - estimatedHeight - 12),
                    )
                    .toDouble();
          return Stack(
            children: <Widget>[
              Positioned(
                left: left,
                top: useBottomAnchor ? null : top,
                bottom: useBottomAnchor ? anchorBottomOffset : null,
                child: PikoPopoverSurface(
                  width: menuWidth,
                  constraints: BoxConstraints(maxHeight: maxMenuHeight),
                  child: SingleChildScrollView(
                    child: PikoMenuList(
                      entries: entries,
                      onItemSelected: () => Navigator.of(dialogContext).pop(),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
    },
  );
}
