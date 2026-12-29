import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// A full-width, left-aligned row for secondary navigation.
class PikoNavigationRow extends StatefulWidget {
  const PikoNavigationRow({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onPressed,
    this.trailing,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onPressed;
  final Widget? trailing;

  @override
  State<PikoNavigationRow> createState() => _PikoNavigationRowState();
}

class _PikoNavigationRowState extends State<PikoNavigationRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final disabled = widget.onPressed == null;
    final foreground = widget.selected || _hovered
        ? colors.textPrimary
        : colors.textSecondary;
    return Semantics(
      button: true,
      enabled: !disabled,
      selected: widget.selected,
      label: widget.label,
      child: MouseRegion(
        cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
        onEnter: disabled ? null : (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: PikoMotion.fast,
            curve: PikoMotion.curve,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: widget.selected
                  ? colors.activeItemBg
                  : _hovered
                  ? colors.hoverBg
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(PikoRadii.sm),
            ),
            child: Row(
              children: <Widget>[
                Icon(widget.icon, size: 18, color: foreground),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 13.5,
                      fontWeight: widget.selected
                          ? FontWeight.w600
                          : FontWeight.w500,
                    ),
                  ),
                ),
                if (widget.trailing != null) ...<Widget>[
                  const SizedBox(width: 8),
                  widget.trailing!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
