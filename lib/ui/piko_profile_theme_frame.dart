import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Keeps profile colors prominent around the edge with a quieter text surface.
class PikoProfileThemeFrame extends StatelessWidget {
  const PikoProfileThemeFrame({
    super.key,
    required this.child,
    this.primary,
    this.secondary,
    this.surface,
    this.radius = PikoRadii.lg,
  });

  final Widget child;
  final Color? primary;
  final Color? secondary;
  final Color? surface;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final base = surface ?? colors.surfaceElevated;
    final start = primary ?? secondary;
    final end = secondary ?? primary;
    final width = start == null ? 1.0 : 3.0;
    final outline = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: outline,
        color: start == null ? colors.borderStrong : null,
        gradient: start == null
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [start, end!],
              ),
      ),
      child: Padding(
        padding: EdgeInsets.all(width),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(
            (radius - width).clamp(0, radius),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: start == null ? base : null,
              gradient: start == null
                  ? null
                  : LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color.alphaBlend(start.withValues(alpha: 0.12), base),
                        Color.alphaBlend(end!.withValues(alpha: 0.08), base),
                      ],
                    ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
