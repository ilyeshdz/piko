import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'piko_super_reaction.dart';
import 'piko_tooltip.dart';
import 'tokens.dart';

/// Discord-style reaction pill with a golden shimmer treatment for super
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
  late final AnimationController _shimmerController;
  bool _hovered = false;
  bool _pressed = false;
  bool _animating = false;

  @override
  void initState() {
    super.initState();
    _shimmerController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 680),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() => _animating = false);
          }
        });
    if (widget.isSuper) {
      _playSuperShimmer();
    }
  }

  @override
  void didUpdateWidget(covariant PikoReactionPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    final upgraded = widget.isSuper && !oldWidget.isSuper;
    final grew = widget.isSuper && widget.count > oldWidget.count;
    if (upgraded || grew) {
      _playSuperShimmer();
    }
    if (!widget.isSuper && oldWidget.isSuper) {
      _animating = false;
      _shimmerController.stop();
      _shimmerController.value = 0;
    }
  }

  @override
  void dispose() {
    _shimmerController.dispose();
    super.dispose();
  }

  void _playSuperShimmer() {
    if (!widget.isSuper) return;
    _animating = true;
    _shimmerController.forward(from: 0);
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
    final radius = BorderRadius.circular(8);

    final tooltipLabel =
        widget.tooltipLabel ?? (isSuper ? 'Super reaction' : 'Reaction');
    final tooltipDescription =
        widget.tooltipDescription ??
        (isSuper
            ? 'Super reactions add golden shimmer to this message.'
            : null);

    return SelectionContainer.disabled(
      child: PikoTooltip(
        label: tooltipLabel,
        description: tooltipDescription,
        child: MouseRegion(
          cursor: widget.onTap == null
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
          onEnter: (_) {
            setState(() => _hovered = true);
            // Replay the celebration every time the pointer enters the pill.
            if (isSuper) _playSuperShimmer();
          },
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
                animation: _shimmerController,
                builder: (context, child) {
                  final t = _shimmerController.value;
                  final animating = _animating && isSuper && t > 0 && t < 1;
                  final pulse = animating
                      ? math.sin(math.pi * t).clamp(0.0, 1.0)
                      : 0.0;
                  final lift =
                      math.sin(math.pi * (t / 0.7).clamp(0.0, 1.0)) *
                      (animating ? 1 : 0);
                  final hoverScale = _pressed ? 0.94 : (_hovered ? 1.04 : 1.0);
                  return Transform.scale(
                    scale: hoverScale + 0.15 * lift,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: <Widget>[
                        AnimatedContainer(
                          duration: PikoMotion.snappy,
                          curve: PikoMotion.curve,
                          padding: EdgeInsets.symmetric(
                            horizontal: widget.compact ? 6 : 8,
                            vertical: widget.compact ? 2.5 : 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: isSuper ? null : background,
                            gradient: isSuper
                                ? LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: <Color>[
                                      interacted
                                          ? superColors.backgroundStrong
                                          : superColors.background,
                                      Color.lerp(
                                        superColors.background,
                                        superColors.gold,
                                        interacted ? 0.22 : 0.1,
                                      )!,
                                    ],
                                  )
                                : null,
                            borderRadius: radius,
                            border: Border.all(
                              color: borderColor,
                              width: isSuper ? 1.3 : 1,
                            ),
                            boxShadow: isSuper
                                ? <BoxShadow>[
                                    BoxShadow(
                                      color: superColors.glow.withValues(
                                        alpha: (0.38 + 0.44 * pulse).clamp(
                                          0.0,
                                          1.0,
                                        ),
                                      ),
                                      blurRadius: 7 + 13 * pulse,
                                      spreadRadius: 0.4 + 2.2 * pulse,
                                    ),
                                  ]
                                : null,
                          ),
                          child: child,
                        ),
                        if (isSuper)
                          Positioned.fill(
                            child: PikoSuperShimmer(
                              progress: animating ? t : 0,
                              color: superColors.goldBright,
                              borderRadius: radius,
                            ),
                          ),
                      ],
                    ),
                  );
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    widget.emoji,
                    SizedBox(width: widget.compact ? 3 : 5),
                    Text(
                      '${widget.count}',
                      style: TextStyle(
                        color: countColor,
                        fontSize: widget.compact ? 12 : 13,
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
      ),
    );
  }
}
