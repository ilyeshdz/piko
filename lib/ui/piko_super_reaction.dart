import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'piko_tooltip.dart';
import 'tokens.dart';

/// Theme-aware golden accent palette shared by super reaction controls.
class PikoSuperReactionColors {
  const PikoSuperReactionColors({
    required this.gold,
    required this.goldBright,
    required this.border,
    required this.background,
    required this.backgroundStrong,
    required this.text,
    required this.glow,
  });

  final Color gold;
  final Color goldBright;
  final Color border;
  final Color background;
  final Color backgroundStrong;
  final Color text;
  final Color glow;

  factory PikoSuperReactionColors.of(BuildContext context) {
    final colors = context.pikoColors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (dark) {
      final gold = Color.lerp(colors.idle, const Color(0xFFFFD86B), 0.42)!;
      return PikoSuperReactionColors(
        gold: gold,
        goldBright: const Color(0xFFFFE39A),
        border: Color.lerp(gold, Colors.white, 0.08)!,
        background: gold.withValues(alpha: 0.17),
        backgroundStrong: gold.withValues(alpha: 0.27),
        text: const Color(0xFFFFE6AD),
        glow: gold.withValues(alpha: 0.42),
      );
    }
    const gold = Color(0xFFB47700);
    return PikoSuperReactionColors(
      gold: gold,
      goldBright: const Color(0xFF8C5B00),
      border: const Color(0xFFD49A17),
      background: const Color(0xFFFFF2CC),
      backgroundStrong: const Color(0xFFFFE49A),
      text: const Color(0xFF684600),
      glow: const Color(0xFFD49A17).withValues(alpha: 0.28),
    );
  }
}

/// Compact circular sparkle toggle used inside Piko reaction pickers.
class PikoSuperReactionToggle extends StatefulWidget {
  const PikoSuperReactionToggle({
    super.key,
    required this.selected,
    required this.onChanged,
    this.size = 28,
    this.tooltipLabel = 'Super reaction',
  });

  final bool selected;
  final ValueChanged<bool> onChanged;
  final double size;
  final String tooltipLabel;

  @override
  State<PikoSuperReactionToggle> createState() =>
      _PikoSuperReactionToggleState();
}

class _PikoSuperReactionToggleState extends State<PikoSuperReactionToggle> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final superColors = PikoSuperReactionColors.of(context);
    final selected = widget.selected;
    final iconColor = selected
        ? superColors.goldBright
        : (_hovered ? colors.textPrimary : colors.textSecondary);
    final background = selected
        ? superColors.backgroundStrong
        : (_hovered ? colors.hoverBg : Colors.transparent);
    final borderColor = selected
        ? superColors.border
        : (_hovered ? colors.borderStrong : colors.border);

    final button = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: Listener(
        onPointerDown: (_) => setState(() => _pressed = true),
        onPointerUp: (_) => setState(() => _pressed = false),
        onPointerCancel: (_) => setState(() => _pressed = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.onChanged(!selected),
          child: Semantics(
            button: true,
            toggled: selected,
            label: widget.tooltipLabel,
            child: AnimatedScale(
              scale: _pressed ? 0.9 : (_hovered ? 1.07 : 1.0),
              duration: PikoMotion.instant,
              curve: PikoMotion.curve,
              child: AnimatedRotation(
                turns: selected ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeOutCubic,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: PikoMotion.curve,
                  width: widget.size,
                  height: widget.size,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: background,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: borderColor,
                      width: selected ? 1.3 : 1,
                    ),
                    boxShadow: selected
                        ? <BoxShadow>[
                            BoxShadow(
                              color: superColors.glow,
                              blurRadius: 10,
                              spreadRadius: 0.5,
                            ),
                          ]
                        : null,
                  ),
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey<bool>(selected),
                    tween: Tween<double>(
                      begin: selected ? 0.72 : 1.0,
                      end: 1.0,
                    ),
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOutBack,
                    builder: (context, scale, child) =>
                        Transform.scale(scale: scale, child: child),
                    child: Icon(
                      LucideIcons.sparkles,
                      size: (widget.size * 0.52).clamp(13, 18),
                      color: iconColor,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return PikoTooltip(
      label: widget.tooltipLabel,
      description: selected
          ? 'On · pick an emoji to send a super reaction'
          : 'Off · click to send a super reaction',
      child: button,
    );
  }
}
