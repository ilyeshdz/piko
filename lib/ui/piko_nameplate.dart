import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../core/network/yapin_media_url.dart';
import 'piko_cosmetics_scope.dart';
import 'piko_image_cache.dart';
import 'tokens.dart';

const Map<String, List<Color>> _palettes = <String, List<Color>>{
  'advent': [Color(0xFF071710), Color(0xFF153D27), Color(0xFF721821)],
  'advent_lights': [Color(0xFF090D22), Color(0xFF182A60), Color(0xFF6D1D48)],
  'ember': [Color(0xFF210D13), Color(0xFF76201D), Color(0xFFD04B20)],
  'candy': [Color(0xFF29123D), Color(0xFF8C347E), Color(0xFFD9579C)],
  'ocean': [Color(0xFF062239), Color(0xFF075C7B), Color(0xFF18A3AE)],
  'neon': [Color(0xFF081321), Color(0xFF075762), Color(0xFF8B267E)],
  'sakura': [Color(0xFF35162C), Color(0xFF9C426B), Color(0xFFE78DAE)],
  'storm': [Color(0xFF0D1730), Color(0xFF334977), Color(0xFF7788A8)],
  'frost': [Color(0xFF102638), Color(0xFF286187), Color(0xFF91D7EA)],
  'void': [Color(0xFF100B24), Color(0xFF38205F), Color(0xFF733C91)],
  'toxic': [Color(0xFF102115), Color(0xFF315D28), Color(0xFF86B63C)],
  'synth': [Color(0xFF1E1034), Color(0xFF713077), Color(0xFFDA469A)],
  'matrix': [Color(0xFF07170E), Color(0xFF10532D), Color(0xFF2EAA5A)],
  'lava': [Color(0xFF29100D), Color(0xFF8A2817), Color(0xFFE56B22)],
  'cosmos': [Color(0xFF0B1028), Color(0xFF292B66), Color(0xFF7654B8)],
  'royal': [Color(0xFF1C1236), Color(0xFF52327E), Color(0xFFC17A4D)],
  'midnight': [Color(0xFF0A0D1E), Color(0xFF1A2248), Color(0xFF3E4B8A)],
};

/// A Yapin-style nameplate row surface for member-list and DM-list rows.
///
/// Only the background art, automatic left-to-right readability scrim, subtle
/// hover sheen, and inner rim border are clipped so avatar decorations on
/// [child] can overflow naturally.
class PikoNameplate extends StatefulWidget {
  const PikoNameplate({
    super.key,
    required this.value,
    required this.child,
    this.minHeight = 42,
    this.padding = const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    this.borderRadius = PikoRadii.md,
    this.selected = false,
    this.scrimColor,
    this.ignoreCosmeticsScope = false,
  });

  final String? value;
  final Widget child;
  final double minHeight;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final bool selected;
  final Color? scrimColor;
  final bool ignoreCosmeticsScope;

  @override
  State<PikoNameplate> createState() => _PikoNameplateState();
}

class _PikoNameplateState extends State<PikoNameplate> {
  bool _hovered = false;
  bool _stillFailed = false;

  @override
  void didUpdateWidget(covariant PikoNameplate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _stillFailed = false;
    }
  }

  void _markStillFailed() {
    if (_stillFailed || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_stillFailed) {
        setState(() => _stillFailed = true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final cosmetics = widget.ignoreCosmeticsScope
        ? const PikoCosmeticsConfig()
        : PikoCosmeticsScope.of(context);
    final raw = widget.value?.trim() ?? '';
    final key = raw.toLowerCase();
    final isNone = raw.isEmpty || key == 'none';
    if (!cosmetics.effectiveNameplates || isNone) {
      return ConstrainedBox(
        constraints: BoxConstraints(minHeight: widget.minHeight),
        child: Padding(padding: widget.padding, child: widget.child),
      );
    }

    final colors = context.pikoColors;
    final builtin = _palettes.containsKey(key) ? key : null;
    final path = key.startsWith('c:') ? raw.substring(2).trim() : raw;
    final cleanPath = path.toLowerCase().split('?').first.split('#').first;
    final isGif = cleanPath.endsWith('.gif');
    final isSvg = cleanPath.endsWith('.svg');
    final stillUrl = builtin != null || path.isEmpty
        ? null
        : YapinMediaUrlBuilder.resolve(
            'avatars',
            isGif ? '$path.still.webp' : path,
          );
    final animatedUrl = isGif && path.isNotEmpty
        ? YapinMediaUrlBuilder.resolve('avatars', path)
        : null;

    final base =
        widget.scrimColor ??
        (widget.selected ? colors.activeItemBg : colors.sidebarBg);
    final isLight = base.computeLuminance() > 0.5;
    final scrimColors = isLight
        ? <Color>[
            base.withValues(alpha: 0.94),
            base.withValues(alpha: 0.86),
            base.withValues(alpha: 0.52),
            base.withValues(alpha: 0.14),
          ]
        : <Color>[
            base.withValues(alpha: 0.92),
            base.withValues(alpha: 0.84),
            base.withValues(alpha: 0.48),
            base.withValues(alpha: 0.12),
          ];
    final borderColor = widget.selected
        ? colors.accent.withValues(alpha: 0.65)
        : (isLight
              ? colors.borderStrong
              : Colors.white.withValues(alpha: _hovered ? 0.22 : 0.12));

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: widget.minHeight),
        child: Stack(
          fit: StackFit.passthrough,
          clipBehavior: Clip.none,
          children: <Widget>[
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(widget.borderRadius),
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    if (builtin != null) _BuiltinPlate(name: builtin),
                    if (stillUrl != null && !_stillFailed)
                      isSvg
                          ? SvgPicture.network(
                              stillUrl,
                              fit: BoxFit.cover,
                              alignment: Alignment.centerRight,
                              errorBuilder: (_, _, _) =>
                                  const SizedBox.shrink(),
                            )
                          : Image(
                              image: PikoImageCache.boundedNetworkProvider(
                                stillUrl,
                                maxWidth: 384,
                                maxHeight: 128,
                              ),
                              fit: BoxFit.cover,
                              alignment: Alignment.centerRight,
                              filterQuality: FilterQuality.low,
                              errorBuilder: (_, _, _) {
                                if (animatedUrl != null) {
                                  _markStillFailed();
                                }
                                return const SizedBox.shrink();
                              },
                            ),
                    if (animatedUrl != null &&
                        ((_hovered && !cosmetics.reduceMotion) || _stillFailed))
                      TickerMode(
                        enabled: _hovered && !cosmetics.reduceMotion,
                        child: Image(
                          key: ValueKey(animatedUrl),
                          gaplessPlayback: true,
                          image: PikoImageCache.decorativeProvider(
                            animatedUrl,
                            paused: !_hovered || cosmetics.reduceMotion,
                            maxWidth: 384,
                            maxHeight: 128,
                          ),
                          fit: BoxFit.cover,
                          alignment: Alignment.centerRight,
                          filterQuality: FilterQuality.low,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          stops: const <double>[0.0, 0.48, 0.74, 1.0],
                          colors: scrimColors,
                        ),
                      ),
                    ),
                    AnimatedOpacity(
                      opacity: _hovered ? 1.0 : 0.0,
                      duration: PikoMotion.fast,
                      curve: PikoMotion.curve,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            stops: const <double>[0.25, 0.5, 0.75],
                            colors: <Color>[
                              Colors.white.withValues(alpha: 0.0),
                              Colors.white.withValues(alpha: 0.06),
                              Colors.white.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                    IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(
                            widget.borderRadius,
                          ),
                          border: Border.all(color: borderColor, width: 1),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(padding: widget.padding, child: widget.child),
          ],
        ),
      ),
    );
  }
}

class _BuiltinPlate extends StatelessWidget {
  const _BuiltinPlate({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final colors = _palettes[name]!;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: colors,
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
          ),
        ),
        CustomPaint(painter: _MotifPainter(name, colors.last)),
      ],
    );
  }
}

class _MotifPainter extends CustomPainter {
  const _MotifPainter(this.name, this.accent);
  final String name;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = accent.withValues(alpha: 0.34)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final glow = Paint()..color = accent.withValues(alpha: 0.34);
    final randomSeed = name.codeUnits.fold<int>(17, (a, b) => a * 31 + b);
    var seed = randomSeed;
    double next() {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      return seed / 0x7fffffff;
    }

    if (name == 'neon' || name == 'matrix' || name == 'synth') {
      for (var i = 0; i < 9; i++) {
        final x = size.width * (i / 8);
        canvas.drawLine(Offset(x, 0), Offset(x - 12, size.height), line);
      }
      if (name == 'matrix') {
        for (var i = 0; i < 6; i++) {
          final x = size.width * (0.25 + next() * 0.7);
          canvas.drawLine(
            Offset(x, 0),
            Offset(x - 4, size.height),
            glow..strokeWidth = 2,
          );
        }
      }
    } else if (name == 'ocean' || name == 'frost') {
      for (var i = 0; i < 7; i++) {
        final x = size.width * (0.38 + next() * 0.62);
        final y = size.height * next();
        canvas.drawCircle(Offset(x, y), 2 + next() * 5, line);
      }
      for (var i = 0; i < 2; i++) {
        final y = size.height * (0.55 + i * 0.3);
        canvas.drawArc(
          Rect.fromLTWH(size.width * .45, y, size.width, 16),
          0,
          3.14,
          false,
          line,
        );
      }
    } else if (name == 'advent' || name == 'advent_lights') {
      final wire = Path()..moveTo(0, 5);
      wire.quadraticBezierTo(size.width / 2, 13, size.width, 5);
      canvas.drawPath(wire, line);
      const bulbs = <Color>[
        Color(0xFFFF4E55),
        Color(0xFFFFD75E),
        Color(0xFF4FE6A0),
        Color(0xFF67C9FF),
      ];
      for (var i = 0; i < 7; i++) {
        final x = size.width * (i / 6);
        final y = 5 + (1 - (2 * x / size.width - 1).abs()) * 4;
        canvas.drawCircle(
          Offset(x, y + 4),
          2.2,
          Paint()..color = bulbs[i % bulbs.length],
        );
      }
    } else {
      for (var i = 0; i < 18; i++) {
        final x = size.width * next();
        final y = size.height * next();
        canvas.drawCircle(Offset(x, y), .7 + next() * 1.5, glow);
      }
      if (name == 'storm' || name == 'lava') {
        final path = Path()
          ..moveTo(size.width * .72, 0)
          ..lineTo(size.width * .64, size.height * .38)
          ..lineTo(size.width * .71, size.height * .38)
          ..lineTo(size.width * .58, size.height);
        canvas.drawPath(path, line);
      }
      if (name == 'sakura' || name == 'candy' || name == 'royal') {
        for (var i = 0; i < 5; i++) {
          final x = size.width * (.55 + next() * .45);
          final y = size.height * next();
          canvas.drawCircle(Offset(x, y), 2.3, glow);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MotifPainter oldDelegate) =>
      oldDelegate.name != name || oldDelegate.accent != accent;
}
