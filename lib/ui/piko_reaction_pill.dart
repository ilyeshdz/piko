import 'dart:math' as math;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'piko_super_reaction.dart';
import 'piko_tooltip.dart';
import 'tokens.dart';

/// Discord-style reaction pill with a golden burst treatment for super
/// reactions.
class PikoReactionPill extends StatefulWidget {
  const PikoReactionPill({
    super.key,
    required this.emoji,
    required this.count,
    this.reacted = false,
    this.isSuper = false,
    this.onTap,
    this.tooltipLabel,
    this.tooltipDescription,
    this.compact = false,
  });

  final Widget emoji;
  final int count;
  final bool reacted;
  final bool isSuper;
  final VoidCallback? onTap;
  final String? tooltipLabel;
  final String? tooltipDescription;
  final bool compact;

  @override
  State<PikoReactionPill> createState() => _PikoReactionPillState();
}

class _PikoReactionPillState extends State<PikoReactionPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _burstController;
  bool _hovered = false;
  bool _pressed = false;
  bool _bursting = false;

  @override
  void initState() {
    super.initState();
    _burstController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 520),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() => _bursting = false);
          }
        });
    if (widget.isSuper) {
      _bursting = true;
      _burstController.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(covariant PikoReactionPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    final upgraded = widget.isSuper && !oldWidget.isSuper;
    final grew = widget.isSuper && widget.count > oldWidget.count;
    if (upgraded || grew) {
      _bursting = true;
      _burstController.forward(from: 0);
    }
    if (!widget.isSuper && oldWidget.isSuper) {
      _bursting = false;
      _burstController.stop();
      _burstController.value = 0;
    }
  }

  @override
  void dispose() {
    _burstController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final superColors = PikoSuperReactionColors.of(context);
    final isSuper = widget.isSuper;
    final interacted = widget.reacted || _hovered;

    final background = isSuper
        ? (interacted ? superColors.backgroundStrong : superColors.background)
        : (widget.reacted
              ? colors.accentSoft
              : (_hovered ? colors.hoverBg : colors.composerBg));
    final borderColor = isSuper
        ? superColors.border
        : (widget.reacted ? colors.accent : colors.border);
    final countColor = isSuper
        ? superColors.text
        : (widget.reacted ? colors.textPrimary : colors.textSecondary);

    final tooltipLabel =
        widget.tooltipLabel ?? (isSuper ? 'Super reaction' : 'Reaction');
    final tooltipDescription =
        widget.tooltipDescription ??
        (isSuper
            ? 'Super reactions add a golden burst to this message.'
            : null);

    return PikoTooltip(
      label: tooltipLabel,
      description: tooltipDescription,
      child: MouseRegion(
        cursor: widget.onTap == null
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onTapDown: widget.onTap == null
              ? null
              : (_) => setState(() => _pressed = true),
          onTapUp: widget.onTap == null
              ? null
              : (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          child: Semantics(
            button: widget.onTap != null,
            selected: widget.reacted,
            label: tooltipLabel,
            value: '${widget.count}',
            child: AnimatedBuilder(
              animation: _burstController,
              builder: (context, child) {
                final t = _burstController.value;
                final burst = _bursting && isSuper;
                final burstScale = burst
                    ? 1.0 + 0.24 * math.sin(math.pi * (t / 0.62).clamp(0, 1))
                    : 1.0;
                final hoverScale = _pressed ? 0.94 : (_hovered ? 1.045 : 1.0);
                final glow = burst ? (1 - t).clamp(0.0, 1.0) : 0.0;
                return Transform.scale(
                  scale: burstScale * hoverScale,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      AnimatedContainer(
                        duration: PikoMotion.snappy,
                        curve: PikoMotion.curve,
                        padding: EdgeInsets.symmetric(
                          horizontal: widget.compact ? 6 : 7,
                          vertical: widget.compact ? 2 : 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: background,
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(
                            color: borderColor,
                            width: isSuper ? 1.25 : 1,
                          ),
                          boxShadow: isSuper
                              ? <BoxShadow>[
                                  BoxShadow(
                                    color: superColors.glow.withValues(
                                      alpha:
                                          (isSuper ? 0.55 : 0) + (0.45 * glow),
                                    ),
                                    blurRadius: 8 + 12 * glow,
                                    spreadRadius: 0.5 + 2.5 * glow,
                                  ),
                                ]
                              : null,
                        ),
                        child: child,
                      ),
                      if (burst)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: _SuperBurstPainter(
                                progress: t,
                                color: superColors.goldBright,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (isSuper)
                    Padding(
                      padding: const EdgeInsets.only(right: 3),
                      child: AnimatedScale(
                        scale: _hovered ? 1.16 : 1.0,
                        duration: PikoMotion.fast,
                        curve: PikoMotion.curve,
                        child: AnimatedRotation(
                          turns: _hovered ? 1.0 : 0.0,
                          duration: const Duration(milliseconds: 520),
                          curve: Curves.easeOutCubic,
                          child: Icon(
                            LucideIcons.sparkles,
                            size: 13,
                            color: superColors.gold,
                          ),
                        ),
                      ),
                    ),
                  widget.emoji,
                  SizedBox(width: widget.compact ? 3 : 4),
                  Text(
                    '${widget.count}',
                    style: TextStyle(
                      color: countColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SuperBurstPainter extends CustomPainter {
  const _SuperBurstPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final center = Offset(size.width / 2, size.height / 2);
    final eased = Curves.easeOutCubic.transform(progress);
    final fade = (1 - progress).clamp(0.0, 1.0);
    final ring = 7 + eased * 23;
    final stroke = Paint()
      ..color = color.withValues(alpha: fade * 0.9)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final dot = Paint()..color = color.withValues(alpha: fade * 0.85);

    for (var i = 0; i < 10; i++) {
      final angle = (math.pi * 2 / 10) * i - math.pi / 2;
      final direction = Offset(math.cos(angle), math.sin(angle));
      final inner = center + direction * (ring * 0.62);
      final outer = center + direction * ring;
      canvas.drawLine(inner, outer, stroke);
      if (i.isEven) {
        final star = center + direction * (ring * 1.18);
        canvas.drawCircle(star, 1.4 + 1.8 * (1 - eased), dot);
      }
    }

    final sparklePaint = Paint()
      ..color = color.withValues(alpha: fade * 0.95)
      ..style = PaintingStyle.fill;
    for (final offset in <Offset>[
      Offset(center.dx - size.width * 0.4, center.dy - size.height * 0.32),
      Offset(center.dx + size.width * 0.4, center.dy - size.height * 0.26),
      Offset(center.dx - size.width * 0.34, center.dy + size.height * 0.38),
      Offset(center.dx + size.width * 0.36, center.dy + size.height * 0.34),
    ]) {
      final radius = 2.5 * (1 - eased) + 0.8;
      final path = Path()
        ..moveTo(offset.dx, offset.dy - radius)
        ..quadraticBezierTo(
          offset.dx + radius * 0.28,
          offset.dy - radius * 0.28,
          offset.dx + radius,
          offset.dy,
        )
        ..quadraticBezierTo(
          offset.dx + radius * 0.28,
          offset.dy + radius * 0.28,
          offset.dx,
          offset.dy + radius,
        )
        ..quadraticBezierTo(
          offset.dx - radius * 0.28,
          offset.dy + radius * 0.28,
          offset.dx - radius,
          offset.dy,
        )
        ..quadraticBezierTo(
          offset.dx - radius * 0.28,
          offset.dy - radius * 0.28,
          offset.dx,
          offset.dy - radius,
        )
        ..close();
      canvas.drawPath(path, sparklePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SuperBurstPainter oldDelegate) {
    return progress != oldDelegate.progress || color != oldDelegate.color;
  }
}
