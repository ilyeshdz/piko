import 'dart:math' as math;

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

/// Piko's custom four-point golden star, used for super reaction controls.
class PikoSuperStar extends StatelessWidget {
  const PikoSuperStar({super.key, required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _SuperStarPainter(color)),
    );
  }
}

class _SuperStarPainter extends CustomPainter {
  const _SuperStarPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    _drawStar4(canvas, size.center(Offset.zero), size.shortestSide / 2, color);
  }

  @override
  bool shouldRepaint(covariant _SuperStarPainter oldDelegate) =>
      oldDelegate.color != color;
}

void _drawStar4(Canvas canvas, Offset center, double radius, Color color) {
  if (radius <= 0) return;
  final inner = radius * 0.32;
  final path = Path();
  for (var i = 0; i < 8; i++) {
    final angle = -math.pi / 2 + i * math.pi / 4;
    final r = i.isEven ? radius : inner;
    final point = center + Offset(math.cos(angle), math.sin(angle)) * r;
    if (i == 0) {
      path.moveTo(point.dx, point.dy);
    } else {
      path.lineTo(point.dx, point.dy);
    }
  }
  path.close();
  canvas.drawPath(path, Paint()..color = color);
}

/// Golden light sweep and drifting glints shared by super reaction controls.
class PikoSuperShimmer extends StatelessWidget {
  const PikoSuperShimmer({
    super.key,
    required this.progress,
    required this.color,
    this.borderRadius = BorderRadius.zero,
  });

  /// Runs from 0 to 1 while the shimmer plays.
  final double progress;
  final Color color;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ClipRRect(
        borderRadius: borderRadius,
        child: CustomPaint(
          painter: _SuperShimmerPainter(progress: progress, color: color),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _SuperShimmerPainter extends CustomPainter {
  const _SuperShimmerPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1 || size.isEmpty) return;
    final envelope = math.sin(math.pi * progress).clamp(0.0, 1.0);
    final eased = Curves.easeOutCubic.transform(progress);

    // Diagonal sheen travelling across the pill.
    final bandWidth = math.max(16.0, size.width * 0.34);
    final travel = size.width + bandWidth;
    final bandCenter = -bandWidth / 2 + travel * eased;
    final bandRect = Rect.fromLTWH(
      bandCenter - bandWidth / 2,
      -size.height * 2,
      bandWidth,
      size.height * 5,
    );
    final sheenPaint = Paint()
      ..shader = LinearGradient(
        colors: <Color>[
          color.withValues(alpha: 0),
          color.withValues(alpha: 0.55 * envelope),
          Colors.white.withValues(alpha: 0.55 * envelope),
          color.withValues(alpha: 0.55 * envelope),
          color.withValues(alpha: 0),
        ],
        stops: const <double>[0, 0.32, 0.5, 0.68, 1],
      ).createShader(bandRect);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-0.34);
    canvas.translate(-size.width / 2, -size.height / 2);
    canvas.drawRect(bandRect, sheenPaint);
    canvas.restore();

    // Small golden glints floating upward and twinkling.
    for (var i = 0; i < 6; i++) {
      final spread = ((i + 1) * 47) % 89 / 89.0;
      final x = size.width * (0.1 + spread * 0.8);
      final rise = easeOut(progress) * size.height * (0.45 + 0.3 * (i % 3));
      final y = size.height * 0.78 - rise;
      final phase = (progress * (1.15 + i * 0.13) + i * 0.21) % 1.0;
      final twinkle = math.sin(math.pi * phase) * envelope;
      if (twinkle <= 0.04) continue;
      final radius = (1.0 + (i % 3) * 0.55) * twinkle;
      _drawStar4(
        canvas,
        Offset(x, y),
        radius,
        color.withValues(alpha: (0.35 + 0.55 * twinkle) * envelope),
      );
    }
  }

  double easeOut(double t) => Curves.easeOutCubic.transform(t);

  @override
  bool shouldRepaint(covariant _SuperShimmerPainter oldDelegate) =>
      progress != oldDelegate.progress || color != oldDelegate.color;
}

/// Animated pill switch that turns the next picked emoji into a super reaction.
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

class _PikoSuperReactionToggleState extends State<PikoSuperReactionToggle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmerController;
  bool _hovered = false;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 560),
    );
    if (widget.selected) {
      _shimmerController.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(covariant PikoSuperReactionToggle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected && !oldWidget.selected) {
      _shimmerController.forward(from: 0);
    } else if (!widget.selected && oldWidget.selected) {
      _shimmerController.stop();
      _shimmerController.value = 0;
    }
  }

  @override
  void dispose() {
    _shimmerController.dispose();
    super.dispose();
  }

  void _replayShimmer() {
    if (!widget.selected) return;
    _shimmerController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final superColors = PikoSuperReactionColors.of(context);
    final selected = widget.selected;
    final width = widget.size * 1.92;
    final height = widget.size;
    final thumbSize = height - 6;
    final trackRadius = BorderRadius.circular(height / 2);
    final thumbColor = selected
        ? superColors.goldBright
        : (_hovered ? colors.hoverBg : colors.composerBg);
    final starColor = selected
        ? const Color(0xFF3D2900)
        : (_hovered ? colors.textPrimary : colors.textSecondary);

    final button = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        setState(() => _hovered = true);
        _replayShimmer();
      },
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
            child: AnimatedBuilder(
              animation: _shimmerController,
              builder: (context, child) {
                final t = _shimmerController.value;
                final pulse = t > 0 && t < 1
                    ? math.sin(math.pi * t).clamp(0.0, 1.0)
                    : 0.0;
                return Transform.scale(
                  scale: _pressed
                      ? 0.94
                      : (_hovered ? 1.04 : 1.0) + 0.06 * pulse,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        curve: PikoMotion.curve,
                        width: width,
                        height: height,
                        decoration: BoxDecoration(
                          color: selected ? null : colors.searchBg,
                          gradient: selected
                              ? LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: <Color>[
                                    superColors.backgroundStrong,
                                    superColors.background,
                                  ],
                                )
                              : null,
                          borderRadius: trackRadius,
                          border: Border.all(
                            color: selected
                                ? superColors.border
                                : (_hovered
                                      ? colors.borderStrong
                                      : colors.border),
                            width: selected ? 1.2 : 1,
                          ),
                          boxShadow: selected
                              ? <BoxShadow>[
                                  BoxShadow(
                                    color: superColors.glow.withValues(
                                      alpha: (0.5 + 0.4 * pulse).clamp(
                                        0.0,
                                        1.0,
                                      ),
                                    ),
                                    blurRadius: 9 + 7 * pulse,
                                    spreadRadius: 0.4 + 1.4 * pulse,
                                  ),
                                ]
                              : null,
                        ),
                      ),
                      Positioned.fill(
                        child: PikoSuperShimmer(
                          progress: selected ? t : 0,
                          color: superColors.goldBright,
                          borderRadius: trackRadius,
                        ),
                      ),
                      AnimatedAlign(
                        duration: const Duration(milliseconds: 240),
                        curve: Curves.easeOutCubic,
                        alignment: selected
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            curve: PikoMotion.curve,
                            width: thumbSize,
                            height: thumbSize,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: thumbColor,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: selected
                                    ? Colors.white.withValues(alpha: 0.38)
                                    : colors.border,
                              ),
                              boxShadow: selected
                                  ? <BoxShadow>[
                                      BoxShadow(
                                        color: superColors.gold.withValues(
                                          alpha: 0.45,
                                        ),
                                        blurRadius: 6,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: child,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
              child: PikoSuperStar(size: thumbSize * 0.58, color: starColor),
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
