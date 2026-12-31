import 'package:material_ui/material_ui.dart';

import 'piko_progress.dart';
import 'tokens.dart';

enum PikoButtonVariant { primary, secondary, ghost, danger }

enum PikoButtonSize { sm, md }

/// Crisp desktop button primitive with a flat, bordered desktop identity.
class PikoButton extends StatefulWidget {
  const PikoButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = PikoButtonVariant.primary,
    this.size = PikoButtonSize.md,
    this.icon,
    this.iconOnly = false,
    this.loading = false,
    this.expand = false,
    this.pill = false,
    this.elevated = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final PikoButtonVariant variant;
  final PikoButtonSize size;
  final IconData? icon;
  final bool iconOnly;
  final bool loading;
  final bool expand;
  final bool pill;
  final bool elevated;

  @override
  State<PikoButton> createState() => _PikoButtonState();
}

class _PikoButtonState extends State<PikoButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final disabled = widget.onPressed == null || widget.loading;

    final primaryFg = colors.accent.computeLuminance() > 0.55
        ? const Color(0xFF111214)
        : Colors.white;
    final (Color bg, Color fg, Color border) = switch (widget.variant) {
      PikoButtonVariant.primary => (
        _hovered && !disabled ? colors.accentHover : colors.accent,
        primaryFg,
        Colors.transparent,
      ),
      PikoButtonVariant.secondary => (
        _hovered && !disabled ? colors.activeItemBg : colors.surfaceElevated,
        colors.textPrimary,
        colors.borderStrong,
      ),
      PikoButtonVariant.ghost => (
        _hovered && !disabled ? colors.hoverBg : Colors.transparent,
        colors.textSecondary,
        Colors.transparent,
      ),
      PikoButtonVariant.danger => (
        _hovered && !disabled
            ? colors.danger
            : colors.danger.withValues(alpha: 0.14),
        _hovered && !disabled ? Colors.white : colors.danger,
        colors.danger.withValues(alpha: 0.35),
      ),
    };

    final verticalPad = widget.size == PikoButtonSize.sm ? 6.0 : 8.0;
    final horizontalPad = widget.size == PikoButtonSize.sm ? 10.0 : 14.0;
    final fontSize = widget.size == PikoButtonSize.sm ? 12.5 : 13.5;

    final content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (widget.loading) ...<Widget>[
          PikoSpinner(size: 14, strokeWidth: 2, color: fg),
        ] else if (widget.icon != null) ...<Widget>[
          Icon(widget.icon, size: fontSize + 1, color: fg),
          if (!widget.iconOnly) const SizedBox(width: 6),
        ],
        if (!widget.iconOnly)
          Flexible(
            child: Text(
              widget.label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: fontSize,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.1,
              ),
            ),
          ),
      ],
    );

    return Semantics(
      button: true,
      enabled: !disabled,
      label: widget.label,
      child: MouseRegion(
        cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: Listener(
          onPointerDown: disabled
              ? null
              : (_) => setState(() => _pressed = true),
          onPointerUp: (_) => setState(() => _pressed = false),
          onPointerCancel: (_) => setState(() => _pressed = false),
          child: GestureDetector(
            onTap: disabled ? null : widget.onPressed,
            child: AnimatedScale(
              scale: _pressed && !disabled ? 0.975 : 1.0,
              duration: PikoMotion.instant,
              curve: PikoMotion.curve,
              child: AnimatedOpacity(
                duration: PikoMotion.fast,
                curve: PikoMotion.curve,
                opacity: disabled ? 0.52 : 1,
                child: AnimatedContainer(
                  duration: PikoMotion.fast,
                  curve: PikoMotion.curve,
                  width: widget.expand ? double.infinity : null,
                  padding: EdgeInsets.symmetric(
                    horizontal: horizontalPad,
                    vertical: verticalPad,
                  ),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(
                      widget.pill ? 999 : PikoRadii.sm + 1,
                    ),
                    border: Border.all(color: border),
                    boxShadow: widget.elevated
                        ? <BoxShadow>[
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.35),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : null,
                  ),
                  child: content,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
