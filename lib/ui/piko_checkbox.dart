import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Crisp desktop checkbox primitive matching Piko's bordered surface system.
class PikoCheckbox extends StatefulWidget {
  const PikoCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.size = 20,
    this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final double size;
  final String? semanticLabel;

  @override
  State<PikoCheckbox> createState() => _PikoCheckboxState();
}

class _PikoCheckboxState extends State<PikoCheckbox> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final disabled = widget.onChanged == null;
    final hovered = _hovered && !disabled;
    final pressed = _pressed && !disabled;

    final bg = widget.value ? colors.accent : Colors.transparent;
    final borderColor = widget.value
        ? colors.accent
        : (hovered ? colors.textSecondary : colors.borderStrong);

    return Semantics(
      checked: widget.value,
      enabled: !disabled,
      button: true,
      label: widget.semanticLabel,
      child: MouseRegion(
        cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
        onEnter: disabled ? null : (_) => setState(() => _hovered = true),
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
            behavior: HitTestBehavior.opaque,
            onTap: disabled ? null : () => widget.onChanged!(!widget.value),
            child: AnimatedOpacity(
              opacity: disabled ? 0.45 : 1.0,
              duration: PikoMotion.fast,
              curve: PikoMotion.curve,
              child: AnimatedScale(
                scale: pressed ? 0.92 : 1.0,
                duration: PikoMotion.instant,
                curve: PikoMotion.curve,
                child: AnimatedContainer(
                  duration: PikoMotion.fast,
                  curve: PikoMotion.curve,
                  width: widget.size,
                  height: widget.size,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(PikoRadii.xs + 1),
                    border: Border.all(color: borderColor, width: 1.5),
                  ),
                  child: AnimatedOpacity(
                    opacity: widget.value ? 1.0 : 0.0,
                    duration: PikoMotion.instant,
                    curve: PikoMotion.curve,
                    child: AnimatedScale(
                      scale: widget.value ? 1.0 : 0.6,
                      duration: PikoMotion.instant,
                      curve: PikoMotion.curve,
                      child: Icon(
                        LucideIcons.check,
                        size: widget.size * 0.65,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
