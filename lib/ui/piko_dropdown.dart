import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'piko_popover_menu.dart';
import 'tokens.dart';

/// Desktop dropdown select backed by [showPikoPopoverMenu].
class PikoDropdown<T> extends StatefulWidget {
  const PikoDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.labelBuilder,
    required this.onChanged,
    this.width,
    this.enabled = true,
    this.leadingBuilder,
  });

  final T value;
  final List<T> items;
  final String Function(T value) labelBuilder;
  final ValueChanged<T>? onChanged;
  final double? width;
  final bool enabled;
  final Widget? Function(T value)? leadingBuilder;

  @override
  State<PikoDropdown<T>> createState() => _PikoDropdownState<T>();
}

class _PikoDropdownState<T> extends State<PikoDropdown<T>> {
  bool _hovered = false;
  bool _focused = false;
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _openMenu() {
    final onChanged = widget.onChanged;
    if (!widget.enabled || onChanged == null) return;
    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null
        ? box.localToGlobal(Offset(0, box.size.height + 6))
        : Offset.zero;
    final menuWidth = widget.width ?? math.max(box?.size.width ?? 180, 180.0);

    showPikoPopoverMenu(
      context: context,
      position: origin,
      width: menuWidth,
      entries: widget.items
          .map(
            (item) => PikoMenuEntry(
              label: widget.labelBuilder(item),
              icon: item == widget.value ? LucideIcons.check : null,
              leadingWidget: widget.leadingBuilder?.call(item),
              onTap: () => onChanged(item),
            ),
          )
          .toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final interactive = widget.enabled && widget.onChanged != null;

    return Semantics(
      button: true,
      enabled: interactive,
      label: 'Choose ${widget.labelBuilder(widget.value)}',
      child: Focus(
        focusNode: _focusNode,
        canRequestFocus: interactive,
        onFocusChange: (focused) => setState(() => _focused = focused),
        onKeyEvent: (_, event) {
          if (interactive &&
              event is KeyDownEvent &&
              (event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.space ||
                  event.logicalKey == LogicalKeyboardKey.arrowDown)) {
            _openMenu();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: MouseRegion(
          cursor: interactive
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onEnter: interactive ? (_) => setState(() => _hovered = true) : null,
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: interactive
                ? () {
                    _focusNode.requestFocus();
                    _openMenu();
                  }
                : null,
            child: AnimatedOpacity(
              opacity: interactive ? 1 : 0.5,
              duration: PikoMotion.fast,
              curve: PikoMotion.curve,
              child: AnimatedContainer(
                duration: PikoMotion.fast,
                curve: PikoMotion.curve,
                width: widget.width,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: _hovered && interactive
                      ? colors.hoverBg
                      : colors.composerBg,
                  borderRadius: BorderRadius.circular(PikoRadii.md),
                  border: Border.all(
                    color: (_hovered || _focused) && interactive
                        ? colors.accent
                        : colors.borderStrong,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (widget.leadingBuilder?.call(widget.value)
                        case final leading?) ...[
                      leading,
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        widget.labelBuilder(widget.value),
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 13,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      LucideIcons.chevronDown,
                      size: 16,
                      color: colors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
