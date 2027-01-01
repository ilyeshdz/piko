import 'package:material_ui/material_ui.dart';

import 'piko_tooltip.dart';
import 'tokens.dart';

/// Compact square desktop icon button with optional shortcut tooltip.
class PikoIconButton extends StatefulWidget {
  const PikoIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.shortcuts = const <String>[],
    this.active = false,
    this.danger = false,
    this.size = 28,
    this.iconSize = 17,
    this.color,
    this.tooltipDirection = PikoTooltipDirection.top,
    this.keyboardFocusable = false,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final List<String> shortcuts;
  final bool active;
  final bool danger;
  final double size;
  final double iconSize;
  final Color? color;
  final PikoTooltipDirection tooltipDirection;
  final bool keyboardFocusable;

  @override
  State<PikoIconButton> createState() => _PikoIconButtonState();
}

class _PikoIconButtonState extends State<PikoIconButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focusHighlighted = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final disabled = widget.onPressed == null;
    final hovered = _hovered && !disabled;
    final pressed = _pressed && !disabled;
    final fg = widget.danger
        ? colors.danger
        : (widget.color ??
              (widget.active || hovered
                  ? colors.textPrimary
                  : colors.textSecondary));
    final bg = hovered || _focusHighlighted || widget.active
        ? (widget.danger
              ? colors.danger.withValues(alpha: 0.14)
              : colors.activeItemBg)
        : Colors.transparent;

    Widget button = MouseRegion(
      cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
      onEnter: disabled ? null : (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: Listener(
        onPointerDown: disabled ? null : (_) => setState(() => _pressed = true),
        onPointerUp: (_) => setState(() => _pressed = false),
        onPointerCancel: (_) => setState(() => _pressed = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: Semantics(
            button: true,
            enabled: !disabled,
            label: widget.tooltip,
            child: AnimatedScale(
              scale: pressed ? 0.92 : 1.0,
              duration: PikoMotion.instant,
              curve: PikoMotion.curve,
              child: AnimatedOpacity(
                opacity: disabled ? 0.45 : 1.0,
                duration: PikoMotion.fast,
                curve: PikoMotion.curve,
                child: AnimatedContainer(
                  duration: PikoMotion.fast,
                  curve: PikoMotion.curve,
                  width: widget.size,
                  height: widget.size,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(PikoRadii.sm),
                  ),
                  child: Icon(widget.icon, size: widget.iconSize, color: fg),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.keyboardFocusable) {
      button = FocusableActionDetector(
        enabled: !disabled,
        onShowFocusHighlight: (value) =>
            setState(() => _focusHighlighted = value),
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => widget.onPressed?.call(),
          ),
        },
        child: button,
      );
    }

    if (widget.tooltip == null) return button;
    return PikoTooltip(
      label: widget.tooltip!,
      shortcuts: widget.shortcuts,
      direction: widget.tooltipDirection,
      child: button,
    );
  }
}
