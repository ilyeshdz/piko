import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// A labeled, discrete slider for settings, with optional reference marks.
class PikoSlider extends StatefulWidget {
  const PikoSlider({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.onChanged,
    required this.formatValue,
    this.marks = const <double>[],
    this.defaultValue,
    this.description,
  }) : assert(max > min),
       assert(step > 0);

  final String label;
  final double value;
  final double min;
  final double max;
  final double step;
  final ValueChanged<double>? onChanged;
  final String Function(double) formatValue;
  final List<double> marks;
  final double? defaultValue;
  final String? description;

  @override
  State<PikoSlider> createState() => _PikoSliderState();
}

class _PikoSliderState extends State<PikoSlider> {
  bool _focused = false;
  bool _hovered = false;

  double get _value => widget.value.clamp(widget.min, widget.max);

  void _setValue(double value) {
    if (widget.onChanged == null) return;
    final clamped = value.clamp(widget.min, widget.max);
    final steps = ((clamped - widget.min) / widget.step).round();
    final next = (widget.min + steps * widget.step).clamp(
      widget.min,
      widget.max,
    );
    if ((next - _value).abs() > 0.000001) widget.onChanged!(next);
  }

  void _setFromPosition(double x, double width, bool rtl) {
    final usable = math.max(1.0, width - 18);
    var fraction = ((x - 9) / usable).clamp(0.0, 1.0);
    if (rtl) fraction = 1 - fraction;
    _setValue(widget.min + fraction * (widget.max - widget.min));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (widget.onChanged == null ||
        (event is! KeyDownEvent && event is! KeyRepeatEvent)) {
      return KeyEventResult.ignored;
    }
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp) {
      _setValue(
        _value +
            (key == LogicalKeyboardKey.arrowRight && rtl
                ? -widget.step
                : widget.step),
      );
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowDown) {
      _setValue(
        _value +
            (key == LogicalKeyboardKey.arrowLeft && rtl
                ? widget.step
                : -widget.step),
      );
    } else if (key == LogicalKeyboardKey.home) {
      _setValue(widget.min);
    } else if (key == LogicalKeyboardKey.end) {
      _setValue(widget.max);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final enabled = widget.onChanged != null;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final fraction = ((_value - widget.min) / (widget.max - widget.min)).clamp(
      0.0,
      1.0,
    );
    final next = math.min(widget.max, _value + widget.step);
    final previous = math.max(widget.min, _value - widget.step);
    return Semantics(
      container: true,
      slider: true,
      enabled: enabled,
      label: widget.label,
      value: widget.formatValue(_value),
      increasedValue: widget.formatValue(next),
      decreasedValue: widget.formatValue(previous),
      onIncrease: enabled ? () => _setValue(next) : null,
      onDecrease: enabled ? () => _setValue(previous) : null,
      child: Focus(
        onKeyEvent: _onKey,
        onFocusChange: (focused) => setState(() => _focused = focused),
        canRequestFocus: enabled,
        child: Opacity(
          opacity: enabled ? 1 : 0.5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.label,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    widget.formatValue(_value),
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              if (widget.description != null) ...[
                const SizedBox(height: 4),
                Text(
                  widget.description!,
                  style: TextStyle(color: colors.textMuted, fontSize: 12),
                ),
              ],
              const SizedBox(height: 8),
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final usable = math.max(0.0, width - 18);
                  final thumbX = 9 + usable * (rtl ? 1 - fraction : fraction);
                  double markPosition(double mark) {
                    final position =
                        (mark - widget.min) / (widget.max - widget.min);
                    return 9 + usable * (rtl ? 1 - position : position);
                  }

                  final marks =
                      widget.marks
                          .where(
                            (mark) => mark >= widget.min && mark <= widget.max,
                          )
                          .toList()
                        ..sort();
                  final visibleMarks = width < 440 && marks.length > 3
                      ? (<double>{
                          marks.first,
                          if (widget.defaultValue != null &&
                              marks.contains(widget.defaultValue))
                            widget.defaultValue!,
                          marks.last,
                        }.toList()..sort())
                      : marks;
                  return Column(
                    children: [
                      MouseRegion(
                        cursor: enabled
                            ? SystemMouseCursors.click
                            : SystemMouseCursors.basic,
                        onEnter: (_) => setState(() => _hovered = true),
                        onExit: (_) => setState(() => _hovered = false),
                        child: Builder(
                          builder: (context) => GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapDown: enabled
                                ? (details) {
                                    Focus.of(context).requestFocus();
                                    _setFromPosition(
                                      details.localPosition.dx,
                                      width,
                                      rtl,
                                    );
                                  }
                                : null,
                            onHorizontalDragStart: enabled
                                ? (details) {
                                    Focus.of(context).requestFocus();
                                    _setFromPosition(
                                      details.localPosition.dx,
                                      width,
                                      rtl,
                                    );
                                  }
                                : null,
                            onHorizontalDragUpdate: enabled
                                ? (details) => _setFromPosition(
                                    details.localPosition.dx,
                                    width,
                                    rtl,
                                  )
                                : null,
                            child: SizedBox(
                              height: 30,
                              child: Stack(
                                alignment: Alignment.centerLeft,
                                children: [
                                  Positioned(
                                    left: 9,
                                    right: 9,
                                    child: Container(
                                      height: 5,
                                      decoration: BoxDecoration(
                                        color: colors.borderStrong,
                                        borderRadius: BorderRadius.circular(
                                          PikoRadii.xs,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: rtl ? thumbX : 9,
                                    width: usable * fraction,
                                    child: Container(
                                      height: 5,
                                      decoration: BoxDecoration(
                                        color: colors.accent,
                                        borderRadius: BorderRadius.circular(
                                          PikoRadii.xs,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: thumbX - 9,
                                    child: Container(
                                      width: 18,
                                      height: 18,
                                      decoration: BoxDecoration(
                                        color: colors.textPrimary,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: _focused || _hovered
                                              ? colors.accent
                                              : colors.chatBg,
                                          width: _focused ? 3 : 2,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (visibleMarks.isNotEmpty)
                        SizedBox(
                          height: math.max(
                            25,
                            9 +
                                MediaQuery.textScalerOf(context).scale(11) *
                                    1.4,
                          ),
                          child: Stack(
                            children: [
                              for (final mark in visibleMarks) ...[
                                Positioned(
                                  left: markPosition(mark),
                                  top: 0,
                                  child: Container(
                                    width: 1,
                                    height: 5,
                                    color: mark == widget.defaultValue
                                        ? colors.accent
                                        : colors.textMuted,
                                  ),
                                ),
                                Positioned(
                                  top: 9,
                                  left: (markPosition(mark) - 28).clamp(
                                    0.0,
                                    math.max(0.0, width - 56),
                                  ),
                                  width: math.min(56, width),
                                  child: Text(
                                    widget.formatValue(mark),
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: mark == widget.defaultValue
                                          ? colors.accent
                                          : colors.textMuted,
                                      fontSize: 11,
                                      fontWeight: mark == widget.defaultValue
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
