import 'package:material_ui/material_ui.dart';

import '../core/models/profile.dart';
import 'piko_cosmetics_scope.dart';
import 'tokens.dart';

const List<String> _emojiFallback = <String>[
  'Apple Color Emoji',
  'Segoe UI Emoji',
  'Noto Color Emoji',
];

Color? _parseHex6(String? hex) {
  if (hex == null || hex.isEmpty) return null;
  final clean = hex.startsWith('#') ? hex.substring(1) : hex;
  if (clean.length != 6) return null;
  final value = int.tryParse(clean, radix: 16);
  if (value == null) return null;
  return Color(0xFF000000 | value);
}

/// Renders a user's display name honoring their Yapin `name_style` font enum,
/// solid or two-stop linear gradient color, animated text effects (`shimmer`,
/// `flow`, `glow`, `rainbow`, `xmas`), and optional hover underline.
class PikoStyledName extends StatefulWidget {
  const PikoStyledName({
    super.key,
    required this.text,
    this.nameStyle,
    this.fallbackColor,
    this.fontSize = 13.5,
    this.fontWeight = FontWeight.w600,
    this.letterSpacing,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
    this.hoverUnderline = false,
    this.ignoreCosmeticsScope = false,
  });

  final String text;
  final YapinNameStyle? nameStyle;
  final Color? fallbackColor;
  final double fontSize;
  final FontWeight fontWeight;
  final double? letterSpacing;
  final int maxLines;
  final TextOverflow overflow;
  final bool hoverUnderline;
  final bool ignoreCosmeticsScope;

  @override
  State<PikoStyledName> createState() => _PikoStyledNameState();
}

class _PikoStyledNameState extends State<PikoStyledName>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  AnimationController? _animController;
  String? _activeAnim;

  String? _resolveEffectiveAnimation(BuildContext context) {
    final cosmetics = widget.ignoreCosmeticsScope
        ? const PikoCosmeticsConfig()
        : PikoCosmeticsScope.of(context);
    if (!cosmetics.effectiveNameTextEffects ||
        MediaQuery.disableAnimationsOf(context)) {
      return null;
    }
    return widget.nameStyle?.effectiveAnimation;
  }

  void _syncAnimation(String? anim) {
    if (_activeAnim == anim) return;
    _activeAnim = anim;
    _animController?.dispose();
    _animController = null;
    if (anim == null) return;

    final (Duration duration, bool reverse) = switch (anim) {
      'flow' => (const Duration(milliseconds: 6000), false),
      'glow' => (const Duration(milliseconds: 2800), true),
      'rainbow' => (const Duration(milliseconds: 8000), false),
      'xmas' => (const Duration(milliseconds: 3600), false),
      _ => (const Duration(milliseconds: 3600), false),
    };
    _animController = AnimationController(vsync: this, duration: duration)
      ..repeat(reverse: reverse);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation(_resolveEffectiveAnimation(context));
  }

  @override
  void didUpdateWidget(covariant PikoStyledName oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.nameStyle != widget.nameStyle ||
        oldWidget.ignoreCosmeticsScope != widget.ignoreCosmeticsScope) {
      _syncAnimation(_resolveEffectiveAnimation(context));
    }
  }

  @override
  void dispose() {
    _animController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final cosmetics = widget.ignoreCosmeticsScope
        ? const PikoCosmeticsConfig()
        : PikoCosmeticsScope.of(context);
    final underline = widget.hoverUnderline && _hovered;

    Widget child;
    if (!cosmetics.effectiveCustomNameStyles) {
      final plainColor = widget.fallbackColor ?? colors.textPrimary;
      child = Text(
        widget.text,
        maxLines: widget.maxLines,
        overflow: widget.overflow,
        style: TextStyle(
          fontFamilyFallback: _emojiFallback,
          fontSize: widget.fontSize,
          fontWeight: widget.fontWeight,
          letterSpacing: widget.letterSpacing,
          color: plainColor,
          decoration: underline ? TextDecoration.underline : null,
          decorationColor: plainColor,
        ),
      );
    } else {
      final style = _buildTextStyle(colors);
      final background = colors.surfaceElevated;
      final isLightBg = background.computeLuminance() > 0.5;
      final minimumContrast =
          widget.fontSize >= 18 &&
              widget.fontWeight.value >= FontWeight.w700.value
          ? 3.0
          : 4.5;
      final c1 = _readableColor(
        _parseHex6(widget.nameStyle?.color),
        background,
        minimumContrast,
      );
      final c2 = _readableColor(
        _parseHex6(widget.nameStyle?.color2),
        background,
        minimumContrast,
      );
      final anim = _activeAnim;
      final controller = _animController;

      if (anim != null && controller != null) {
        child = AnimatedBuilder(
          animation: controller,
          builder: (context, _) => _buildAnimatedText(
            anim: anim,
            t: controller.value,
            style: style,
            colors: colors,
            isLightBg: isLightBg,
            c1: c1,
            c2: c2,
            underline: underline,
          ),
        );
      } else {
        child = _buildStaticText(
          style: style,
          colors: colors,
          c1: c1,
          c2: c2,
          underline: underline,
        );
      }
    }

    if (!widget.hoverUnderline) return child;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: child,
    );
  }

  Widget _buildStaticText({
    required TextStyle style,
    required PikoColors colors,
    required Color? c1,
    required Color? c2,
    required bool underline,
  }) {
    if (c1 != null && c2 != null) {
      return ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (bounds) => LinearGradient(
          colors: <Color>[c1, c2],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ).createShader(Rect.fromLTWH(0, 0, bounds.width, bounds.height)),
        child: Text(
          widget.text,
          maxLines: widget.maxLines,
          overflow: widget.overflow,
          style: style.copyWith(
            color: Colors.white,
            decoration: underline ? TextDecoration.underline : null,
            decorationColor: Colors.white,
          ),
        ),
      );
    }

    final resolvedColor = c1 ?? widget.fallbackColor ?? colors.textPrimary;
    return Text(
      widget.text,
      maxLines: widget.maxLines,
      overflow: widget.overflow,
      style: style.copyWith(
        color: resolvedColor,
        decoration: underline ? TextDecoration.underline : null,
        decorationColor: resolvedColor,
      ),
    );
  }

  Widget _buildAnimatedText({
    required String anim,
    required double t,
    required TextStyle style,
    required PikoColors colors,
    required bool isLightBg,
    required Color? c1,
    required Color? c2,
    required bool underline,
  }) {
    final whiteTextStyle = style.copyWith(
      color: Colors.white,
      decoration: underline ? TextDecoration.underline : null,
      decorationColor: Colors.white,
    );

    switch (anim) {
      case 'shimmer':
        final base = _buildStaticText(
          style: style,
          colors: colors,
          c1: c1,
          c2: c2,
          underline: underline,
        );
        return _withSheenOverlay(base, t, whiteTextStyle);
      case 'xmas':
        final icyColors = isLightBg
            ? const <Color>[
                Color(0xFF0E7490),
                Color(0xFF0284C7),
                Color(0xFF38BDF8),
              ]
            : const <Color>[
                Color(0xFFFFFFFF),
                Color(0xFFDFF4FF),
                Color(0xFF8FD3FF),
              ];
        final base = ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => LinearGradient(
            colors: icyColors,
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ).createShader(Rect.fromLTWH(0, 0, bounds.width, bounds.height)),
          child: Text(
            widget.text,
            maxLines: widget.maxLines,
            overflow: widget.overflow,
            style: whiteTextStyle,
          ),
        );
        return _withSheenOverlay(base, t, whiteTextStyle);
      case 'flow':
        final c1Flow = c1 ?? widget.fallbackColor ?? colors.accent;
        final c2Flow = c2 ?? Color.lerp(c1Flow, colors.accent, 0.55)!;
        return ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) {
            final width = bounds.width <= 0 ? 1.0 : bounds.width;
            return LinearGradient(
              colors: <Color>[c1Flow, c2Flow, c1Flow, c2Flow, c1Flow],
              tileMode: TileMode.repeated,
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ).createShader(
              Rect.fromLTWH(-width * t * 2, 0, width * 2, bounds.height),
            );
          },
          child: Text(
            widget.text,
            maxLines: widget.maxLines,
            overflow: widget.overflow,
            style: whiteTextStyle,
          ),
        );
      case 'glow':
        final pulse = Curves.easeInOut.transform(t);
        final glowColor = c1 ?? widget.fallbackColor ?? colors.accent;
        final shadows = <Shadow>[
          Shadow(
            color: glowColor.withValues(alpha: 0.42 + 0.42 * pulse),
            blurRadius: 2.0 + 5.0 * pulse,
          ),
        ];
        if (c1 != null && c2 != null) {
          return Stack(
            fit: StackFit.passthrough,
            children: <Widget>[
              Text(
                widget.text,
                maxLines: widget.maxLines,
                overflow: widget.overflow,
                style: style.copyWith(
                  color: Colors.transparent,
                  shadows: shadows,
                ),
              ),
              _buildStaticText(
                style: style,
                colors: colors,
                c1: c1,
                c2: c2,
                underline: underline,
              ),
            ],
          );
        }
        final resolvedColor = c1 ?? widget.fallbackColor ?? colors.textPrimary;
        return Text(
          widget.text,
          maxLines: widget.maxLines,
          overflow: widget.overflow,
          style: style.copyWith(
            color: resolvedColor,
            shadows: shadows,
            decoration: underline ? TextDecoration.underline : null,
            decorationColor: resolvedColor,
          ),
        );
      case 'rainbow':
        final lightness = isLightBg ? 0.40 : 0.70;
        final rainbowColors = List<Color>.generate(
          6,
          (i) => HSLColor.fromAHSL(
            1.0,
            (t * 360 + i * 60) % 360,
            0.88,
            lightness,
          ).toColor(),
        );
        return ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => LinearGradient(
            colors: rainbowColors,
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ).createShader(Rect.fromLTWH(0, 0, bounds.width, bounds.height)),
          child: Text(
            widget.text,
            maxLines: widget.maxLines,
            overflow: widget.overflow,
            style: whiteTextStyle,
          ),
        );
      default:
        return _buildStaticText(
          style: style,
          colors: colors,
          c1: c1,
          c2: c2,
          underline: underline,
        );
    }
  }

  Widget _withSheenOverlay(Widget base, double t, TextStyle whiteTextStyle) {
    final pos = -0.35 + Curves.easeInOut.transform(t) * 1.7;
    return Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        base,
        Positioned.fill(
          child: IgnorePointer(
            child: ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (bounds) => LinearGradient(
                begin: const Alignment(-1.0, -0.18),
                end: const Alignment(1.0, 0.18),
                stops: <double>[
                  (pos - 0.14).clamp(0.0, 1.0),
                  pos.clamp(0.0, 1.0),
                  (pos + 0.14).clamp(0.0, 1.0),
                ],
                colors: <Color>[
                  Colors.white.withValues(alpha: 0.0),
                  Colors.white.withValues(alpha: 0.72),
                  Colors.white.withValues(alpha: 0.0),
                ],
              ).createShader(Rect.fromLTWH(0, 0, bounds.width, bounds.height)),
              child: Text(
                widget.text,
                maxLines: widget.maxLines,
                overflow: widget.overflow,
                style: whiteTextStyle,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Color? _readableColor(Color? color, Color background, double minimum) {
    if (color == null || _contrastRatio(color, background) >= minimum) {
      return color;
    }

    // Find the smallest lightness change that preserves the requested color
    // hue while making it readable on the elevated profile surface.
    final toward = background.computeLuminance() > 0.5
        ? const Color(0xFF000000)
        : const Color(0xFFFFFFFF);
    var low = 0.0;
    var high = 1.0;
    for (var i = 0; i < 16; i++) {
      final amount = (low + high) / 2;
      final candidate = Color.lerp(color, toward, amount)!;
      if (_contrastRatio(candidate, background) >= minimum) {
        high = amount;
      } else {
        low = amount;
      }
    }
    return Color.lerp(color, toward, high);
  }

  double _contrastRatio(Color foreground, Color background) {
    final first = foreground.computeLuminance();
    final second = background.computeLuminance();
    final lighter = first > second ? first : second;
    final darker = first > second ? second : first;
    return (lighter + 0.05) / (darker + 0.05);
  }

  TextStyle _buildTextStyle(PikoColors colors) {
    final fontKey = widget.nameStyle?.font;
    String? family;
    List<String> fallback = _emojiFallback;
    var resolvedWeight = widget.fontWeight;
    var resolvedSpacing = widget.letterSpacing;

    switch (fontKey) {
      case 'serif':
        family = 'Georgia';
        fallback = const <String>[
          'Times New Roman',
          'Noto Serif',
          ..._emojiFallback,
        ];
      case 'mono':
        family = 'Menlo';
        fallback = const <String>[
          'Cascadia Mono',
          'Consolas',
          'DejaVu Sans Mono',
          'monospace',
          ..._emojiFallback,
        ];
      case 'hand':
        family = 'Bradley Hand';
        fallback = const <String>[
          'Segoe Print',
          'Caveat',
          'cursive',
          ..._emojiFallback,
        ];
      case 'pixel':
        family = 'Menlo';
        fallback = const <String>[
          'Consolas',
          'DejaVu Sans Mono',
          'monospace',
          ..._emojiFallback,
        ];
        resolvedSpacing = (widget.letterSpacing ?? 0) + 0.6;
      case 'display':
        family = 'Avenir Next';
        fallback = const <String>[
          'Segoe UI',
          'Inter',
          'Noto Sans',
          'sans-serif',
          ..._emojiFallback,
        ];
        resolvedWeight = FontWeight.w800;
      case 'comic':
        family = 'Chalkboard SE';
        fallback = const <String>[
          'Comic Sans MS',
          'Noto Sans',
          'cursive',
          ..._emojiFallback,
        ];
      case 'rounded':
        family = 'SF Pro Rounded';
        fallback = const <String>[
          'Segoe UI',
          'Nunito',
          'Noto Sans',
          'sans-serif',
          ..._emojiFallback,
        ];
        resolvedWeight = FontWeight.w700;
      default:
        break;
    }

    return TextStyle(
      fontFamily: family,
      fontFamilyFallback: fallback,
      fontSize: widget.fontSize,
      fontWeight: resolvedWeight,
      letterSpacing: resolvedSpacing,
      color: widget.fallbackColor ?? colors.textPrimary,
    );
  }
}
