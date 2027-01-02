import 'dart:async';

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

/// Shared, throttled clock driving every animated [PikoStyledName] in the app.
///
/// Instead of one repeating `AnimationController` per visible name (which
/// keeps the rasterizer busy at the display refresh rate forever), all names
/// subscribe to a single ~30 FPS timer that starts only while at least one
/// name listens and pauses when the app is not resumed.
class _NameAnimationClock extends ValueNotifier<Duration>
    with WidgetsBindingObserver {
  _NameAnimationClock._() : super(Duration.zero);

  static final _NameAnimationClock instance = _NameAnimationClock._();

  static const Duration _tick = Duration(milliseconds: 33);

  Timer? _timer;
  Duration _elapsed = Duration.zero;
  bool _observingLifecycle = false;

  bool get _lifecycleAllowsTicking {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  @override
  void addListener(VoidCallback listener) {
    final wasEmpty = !hasListeners;
    super.addListener(listener);
    if (wasEmpty) _start();
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) _stop();
  }

  void _start() {
    if (_timer != null) return;
    if (!_observingLifecycle) {
      WidgetsBinding.instance.addObserver(this);
      _observingLifecycle = true;
    }
    if (!_lifecycleAllowsTicking) return;
    _timer = Timer.periodic(_tick, (_) {
      _elapsed += _tick;
      value = _elapsed;
    });
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
    if (_observingLifecycle) {
      WidgetsBinding.instance.removeObserver(this);
      _observingLifecycle = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (hasListeners) _start();
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }
}

/// Renders a user's display name honoring their Yapin `name_style` font enum,
/// solid or two-stop linear gradient color, animated text effects (`shimmer`,
/// `flow`, `glow`, `rainbow`, `xmas`), and optional hover underline.
///
/// Gradient fills use `TextStyle.foreground` paints instead of `ShaderMask`,
/// avoiding an offscreen GPU render target per gradient name.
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
    this.opacity = 1.0,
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

  /// Multiplies the alpha of every painted color so callers can dim a name
  /// without wrapping the row in an `Opacity` render layer.
  final double opacity;

  @override
  State<PikoStyledName> createState() => _PikoStyledNameState();
}

class _PikoStyledNameState extends State<PikoStyledName> {
  bool _hovered = false;
  String? _activeAnim;
  bool _clockAttached = false;

  Object? _measureKey;
  Size _measureSize = Size.zero;

  static const Map<String, int> _durationMs = <String, int>{
    'flow': 6000,
    'glow': 2800,
    'rainbow': 8000,
    'xmas': 3600,
  };

  static const Set<String> _reversing = <String>{'glow'};

  double get _opacity => widget.opacity.clamp(0.0, 1.0);

  Color _withOpacity(Color color) {
    final alpha = _opacity;
    if (alpha >= 1.0) return color;
    return color.withValues(alpha: color.a * alpha);
  }

  Color? _opacityOf(Color? color) {
    if (color == null) return null;
    return _withOpacity(color);
  }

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

  bool _canAttachClock(BuildContext context) {
    if (!mounted) return false;
    return TickerMode.valuesOf(context).enabled &&
        (widget.ignoreCosmeticsScope ||
            PikoCosmeticsScope.of(context).autoplayDecorations ||
            _hovered);
  }

  void _syncAnimation(String? anim, {required bool canTick}) {
    _activeAnim = anim;
    final shouldAttach = anim != null && canTick;
    if (shouldAttach == _clockAttached) return;
    _clockAttached = shouldAttach;
    if (shouldAttach) {
      _NameAnimationClock.instance.addListener(_onClockTick);
    } else {
      _NameAnimationClock.instance.removeListener(_onClockTick);
    }
  }

  void _onClockTick() {
    if (!mounted) return;
    if (_activeAnim == null) return;
    setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final anim = _resolveEffectiveAnimation(context);
    _syncAnimation(anim, canTick: _canAttachClock(context));
  }

  @override
  void didUpdateWidget(covariant PikoStyledName oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.nameStyle != widget.nameStyle ||
        oldWidget.ignoreCosmeticsScope != widget.ignoreCosmeticsScope ||
        oldWidget.text != widget.text ||
        oldWidget.opacity != widget.opacity) {
      final anim = _resolveEffectiveAnimation(context);
      _syncAnimation(anim, canTick: _canAttachClock(context));
    }
  }

  @override
  void dispose() {
    if (_clockAttached) {
      _NameAnimationClock.instance.removeListener(_onClockTick);
      _clockAttached = false;
    }
    super.dispose();
  }

  double _tFor(String anim) {
    final duration = _durationMs[anim] ?? 3600;
    final elapsed = _clockAttached
        ? _NameAnimationClock.instance.value.inMilliseconds
        : 0;
    final offset = widget.text.hashCode.abs() % duration;
    final phase = ((elapsed + offset) % duration) / duration;
    if (_reversing.contains(anim)) {
      return phase <= 0.5 ? phase * 2 : 2 - phase * 2;
    }
    return phase;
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
      final plainColor = _withOpacity(
        widget.fallbackColor ?? colors.textPrimary,
      );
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
      final c1 = _opacityOf(
        _readableColor(
          _parseHex6(widget.nameStyle?.color),
          background,
          minimumContrast,
        ),
      );
      final c2 = _opacityOf(
        _readableColor(
          _parseHex6(widget.nameStyle?.color2),
          background,
          minimumContrast,
        ),
      );
      final anim = _activeAnim;

      if (anim != null) {
        final paint = _buildAnimatedText(
          context: context,
          anim: anim,
          t: _tFor(anim),
          style: style,
          colors: colors,
          isLightBg: isLightBg,
          c1: c1,
          c2: c2,
          underline: underline,
        );
        child = paint;
      } else {
        child = _buildStaticText(
          context: context,
          style: style,
          colors: colors,
          c1: c1,
          c2: c2,
          underline: underline,
        );
      }
    }

    if (!widget.hoverUnderline &&
        (_activeAnim == null || cosmetics.autoplayDecorations)) {
      return child;
    }
    void hover(bool value) {
      setState(() {
        _hovered = value;
        _syncAnimation(_activeAnim, canTick: _canAttachClock(context));
      });
    }

    return MouseRegion(
      cursor: widget.hoverUnderline
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      onEnter: (_) => hover(true),
      onExit: (_) => hover(false),
      child: child,
    );
  }

  Size _measureBounds(BuildContext context, TextStyle style) {
    final key = (
      widget.text,
      style.fontFamily,
      style.fontSize,
      style.fontWeight,
      style.letterSpacing,
      widget.maxLines,
      widget.overflow,
      MediaQuery.textScalerOf(context),
      Directionality.of(context),
    );
    if (_measureKey == key) return _measureSize;
    final painter = TextPainter(
      text: TextSpan(
        text: widget.text.isEmpty ? ' ' : widget.text,
        style: style,
      ),
      maxLines: widget.maxLines,
      ellipsis: widget.overflow == TextOverflow.ellipsis ? '\u2026' : null,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final size = Size(
      painter.width <= 0 ? 1.0 : painter.width,
      painter.height <= 0 ? style.fontSize ?? 14.0 : painter.height,
    );
    painter.dispose();
    _measureKey = key;
    _measureSize = size;
    return size;
  }

  TextStyle _foregroundStyle(
    TextStyle base, {
    required Paint paint,
    required bool underline,
    Color? decorationColor,
  }) {
    return TextStyle(
      inherit: base.inherit,
      fontFamily: base.fontFamily,
      fontFamilyFallback: base.fontFamilyFallback,
      fontSize: base.fontSize,
      fontWeight: base.fontWeight,
      letterSpacing: base.letterSpacing,
      wordSpacing: base.wordSpacing,
      fontStyle: base.fontStyle,
      decoration: underline ? TextDecoration.underline : null,
      decorationColor: decorationColor,
      foreground: paint,
    );
  }

  Widget _textWithForeground({
    required TextStyle style,
    required Paint paint,
    required bool underline,
    Color? decorationColor,
  }) {
    return Text(
      widget.text,
      maxLines: widget.maxLines,
      overflow: widget.overflow,
      style: _foregroundStyle(
        style,
        paint: paint,
        underline: underline,
        decorationColor: decorationColor,
      ),
    );
  }

  Widget _gradientText({
    required BuildContext context,
    required TextStyle style,
    required Gradient gradient,
    required bool underline,
    Color? decorationColor,
    Rect? shaderRect,
  }) {
    final bounds = _measureBounds(context, style);
    final paint = Paint()
      ..shader = gradient.createShader(shaderRect ?? (Offset.zero & bounds));
    return _textWithForeground(
      style: style,
      paint: paint,
      underline: underline,
      decorationColor: decorationColor,
    );
  }

  Widget _buildStaticText({
    required BuildContext context,
    required TextStyle style,
    required PikoColors colors,
    required Color? c1,
    required Color? c2,
    required bool underline,
  }) {
    if (c1 != null && c2 != null) {
      return _gradientText(
        context: context,
        style: style.copyWith(color: Colors.white),
        gradient: LinearGradient(
          colors: <Color>[c1, c2],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        underline: underline,
        decorationColor: c1,
      );
    }

    final resolvedColor =
        c1 ?? _withOpacity(widget.fallbackColor ?? colors.textPrimary);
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
    required BuildContext context,
    required String anim,
    required double t,
    required TextStyle style,
    required PikoColors colors,
    required bool isLightBg,
    required Color? c1,
    required Color? c2,
    required bool underline,
  }) {
    final plainStyle = style.copyWith(color: Colors.white);

    switch (anim) {
      case 'shimmer':
        final base = _buildStaticText(
          context: context,
          style: style,
          colors: colors,
          c1: c1,
          c2: c2,
          underline: underline,
        );
        return _withSheenOverlay(context, base, t, plainStyle, underline);
      case 'xmas':
        final icyColors =
            (isLightBg
                    ? const <Color>[
                        Color(0xFF0E7490),
                        Color(0xFF0284C7),
                        Color(0xFF38BDF8),
                      ]
                    : const <Color>[
                        Color(0xFFFFFFFF),
                        Color(0xFFDFF4FF),
                        Color(0xFF8FD3FF),
                      ])
                .map(_withOpacity)
                .toList();
        final base = _gradientText(
          context: context,
          style: plainStyle,
          gradient: LinearGradient(
            colors: icyColors,
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          underline: underline,
          decorationColor: icyColors.first,
        );
        return _withSheenOverlay(context, base, t, plainStyle, underline);
      case 'flow':
        final c1Flow =
            c1 ?? _withOpacity(widget.fallbackColor ?? colors.accent);
        final c2Flow =
            c2 ?? _withOpacity(Color.lerp(c1Flow, colors.accent, 0.55)!);
        final bounds = _measureBounds(context, style);
        final width = bounds.width <= 0 ? 1.0 : bounds.width;
        return _gradientText(
          context: context,
          style: plainStyle,
          gradient: LinearGradient(
            colors: <Color>[c1Flow, c2Flow, c1Flow, c2Flow, c1Flow],
            tileMode: TileMode.repeated,
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          shaderRect: Rect.fromLTWH(
            -width * t * 2,
            0,
            width * 2,
            bounds.height,
          ),
          underline: underline,
          decorationColor: c1Flow,
        );
      case 'glow':
        final pulse = Curves.easeInOut.transform(t);
        final glowColor =
            c1 ?? _withOpacity(widget.fallbackColor ?? colors.accent);
        // Fixed blur radius keeps the shadow rasterization cache stable; only
        // the glow alpha animates.
        final shadows = <Shadow>[
          Shadow(
            color: glowColor.withValues(
              alpha: glowColor.a * (0.42 + 0.42 * pulse),
            ),
            blurRadius: 4.5,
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
                context: context,
                style: style,
                colors: colors,
                c1: c1,
                c2: c2,
                underline: underline,
              ),
            ],
          );
        }
        final resolvedColor =
            c1 ?? _withOpacity(widget.fallbackColor ?? colors.textPrimary);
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
          (i) => _withOpacity(
            HSLColor.fromAHSL(
              1.0,
              (t * 360 + i * 60) % 360,
              0.88,
              lightness,
            ).toColor(),
          ),
        );
        return _gradientText(
          context: context,
          style: plainStyle,
          gradient: LinearGradient(
            colors: rainbowColors,
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          underline: underline,
          decorationColor: rainbowColors.first,
        );
      default:
        return _buildStaticText(
          context: context,
          style: style,
          colors: colors,
          c1: c1,
          c2: c2,
          underline: underline,
        );
    }
  }

  Widget _withSheenOverlay(
    BuildContext context,
    Widget base,
    double t,
    TextStyle whiteTextStyle,
    bool underline,
  ) {
    final pos = -0.35 + Curves.easeInOut.transform(t) * 1.7;
    final bounds = _measureBounds(context, whiteTextStyle);
    final alpha = _opacity;
    final sheenGradient = LinearGradient(
      begin: const Alignment(-1.0, -0.18),
      end: const Alignment(1.0, 0.18),
      stops: <double>[
        (pos - 0.14).clamp(0.0, 1.0),
        pos.clamp(0.0, 1.0),
        (pos + 0.14).clamp(0.0, 1.0),
      ],
      colors: <Color>[
        Colors.white.withValues(alpha: 0.0),
        Colors.white.withValues(alpha: 0.72 * alpha),
        Colors.white.withValues(alpha: 0.0),
      ],
    );
    return Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        base,
        Positioned.fill(
          child: IgnorePointer(
            child: _textWithForeground(
              style: whiteTextStyle,
              paint: Paint()
                ..shader = sheenGradient.createShader(Offset.zero & bounds),
              underline: underline,
              decorationColor: Colors.white.withValues(alpha: alpha),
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

    // Quantize font size to reduce duplicate CoreGraphics/Skia scaler contexts.
    final quantizedFontSize = widget.fontSize >= 12
        ? widget.fontSize.roundToDouble()
        : (widget.fontSize * 2).round() / 2;

    return TextStyle(
      fontFamily: family,
      fontFamilyFallback: fallback,
      fontSize: quantizedFontSize,
      fontWeight: resolvedWeight,
      letterSpacing: resolvedSpacing,
      color: _withOpacity(widget.fallbackColor ?? colors.textPrimary),
    );
  }
}
