import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Compact themed circular loading indicator.
class PikoSpinner extends StatelessWidget {
  const PikoSpinner({
    super.key,
    this.size = 20,
    this.strokeWidth = 2,
    this.color,
  });

  final double size;
  final double strokeWidth;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return SizedBox(
      width: size,
      height: size,
      child: CircularProgressIndicator(
        strokeWidth: strokeWidth,
        color: color ?? colors.accent,
      ),
    );
  }
}

/// Rounded pill linear progress bar for uploads and background tasks.
class PikoProgressBar extends StatelessWidget {
  const PikoProgressBar({
    super.key,
    required this.value,
    this.height = 4,
    this.color,
    this.backgroundColor,
  });

  final double value;
  final double height;
  final Color? color;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: LinearProgressIndicator(
        value: value.clamp(0.0, 1.0),
        minHeight: height,
        backgroundColor: backgroundColor ?? colors.composerBg,
        color: color ?? colors.accent,
      ),
    );
  }
}
