import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Physical dark keyboard keycap badge (e.g. `⌘`, `⇧`, `M`).
class PikoKeycap extends StatelessWidget {
  const PikoKeycap(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Container(
      constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.railBg,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: colors.borderStrong),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Text(
        label,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          height: 1.0,
        ),
      ),
    );
  }
}

/// Floating tooltip with optional keyboard shortcut keycaps.
class PikoTooltip extends StatefulWidget {
  const PikoTooltip({
    super.key,
    required this.label,
    required this.child,
    this.shortcuts = const <String>[],
    this.preferAbove = true,
  });

  final String label;
  final Widget child;
  final List<String> shortcuts;
  final bool preferAbove;

  @override
  State<PikoTooltip> createState() => _PikoTooltipState();
}

class _PikoTooltipState extends State<PikoTooltip> {
  final LayerLink _link = LayerLink();
  OverlayEntry? _entry;

  void _show() {
    if (_entry != null || !mounted) return;
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;
    final colors = context.pikoColors;

    final entry = OverlayEntry(
      builder: (_) => Positioned(
        child: CompositedTransformFollower(
          link: _link,
          showWhenUnlinked: false,
          targetAnchor:
              widget.preferAbove ? Alignment.topCenter : Alignment.bottomCenter,
          followerAnchor:
              widget.preferAbove ? Alignment.bottomCenter : Alignment.topCenter,
          offset: Offset(0, widget.preferAbove ? -8 : 8),
          child: IgnorePointer(
            child: Material(
              color: Colors.transparent,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceElevated,
                  borderRadius: BorderRadius.circular(PikoRadii.md),
                  border: Border.all(color: colors.borderStrong),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.48),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      widget.label,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (widget.shortcuts.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 5),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          for (var i = 0;
                              i < widget.shortcuts.length;
                              i++) ...<Widget>[
                            if (i > 0) const SizedBox(width: 4),
                            PikoKeycap(widget.shortcuts[i]),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    _entry = entry;
    overlay.insert(entry);
  }

  void _hide() {
    _entry?.remove();
    _entry = null;
  }

  @override
  void dispose() {
    _hide();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _link,
      child: MouseRegion(
        onEnter: (_) => _show(),
        onExit: (_) => _hide(),
        child: widget.child,
      ),
    );
  }
}
