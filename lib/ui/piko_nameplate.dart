import 'package:material_ui/material_ui.dart';

import '../core/network/yapin_media_url.dart';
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
};

/// A Yapin nameplate surface. Community GIFs stay on their still preview until
/// the pointer enters the surface; built-ins get a distinct decorative motif.
class PikoNameplate extends StatefulWidget {
  const PikoNameplate({
    super.key,
    required this.value,
    required this.child,
    this.minHeight = 24,
    this.padding = const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    this.borderRadius = PikoRadii.xs,
  });

  final String? value;
  final Widget child;
  final double minHeight;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  @override
  State<PikoNameplate> createState() => _PikoNameplateState();
}

class _PikoNameplateState extends State<PikoNameplate> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final raw = widget.value?.trim() ?? '';
    final key = raw.toLowerCase();
    final builtin = _palettes.containsKey(key) ? key : null;
    final path = key.startsWith('c:') ? raw.substring(2) : raw;
    final isGif = path.toLowerCase().endsWith('.gif');
    final stillUrl = path.isEmpty || builtin != null || key == 'none'
        ? null
        : YapinMediaUrlBuilder.resolve(
            'avatars',
            isGif ? '$path.still.webp' : path,
          );
    final animatedUrl = isGif
        ? YapinMediaUrlBuilder.resolve('avatars', path)
        : null;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.borderRadius),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: widget.minHeight),
          child: Stack(
            fit: StackFit.passthrough,
            clipBehavior: Clip.hardEdge,
            children: <Widget>[
              if (builtin != null)
                Positioned.fill(child: _BuiltinPlate(name: builtin)),
              if (stillUrl != null)
                Positioned.fill(
                  child: Image.network(
                    stillUrl,
                    fit: BoxFit.cover,
                    alignment: Alignment.centerRight,
                    cacheWidth: 720,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              if (animatedUrl != null && _hovered)
                Positioned.fill(
                  child: Image.network(
                    animatedUrl,
                    fit: BoxFit.cover,
                    alignment: Alignment.centerRight,
                    cacheWidth: 720,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              Padding(padding: widget.padding, child: widget.child),
            ],
          ),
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
