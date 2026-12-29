import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'piko_cosmetics_scope.dart';
import 'piko_icon_button.dart';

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
    this.commitOnRelease = false,
    this.labelAllMarks = false,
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

  /// Delay pointer changes until release, while showing the pending value.
  final bool commitOnRelease;
  final bool labelAllMarks;

  @override
  State<PikoSlider> createState() => _PikoSliderState();
}

class _PikoSliderState extends State<PikoSlider> {
  bool _focused = false;
  bool _hovered = false;
  bool _dragging = false;
  bool _pointerCancelled = false;
  double? _draft;

  double get _value => (_draft ?? widget.value).clamp(widget.min, widget.max);

  void _commitDraft() {
    final draft = _draft;
    if (draft != null && (draft - widget.value).abs() > 0.000001) {
      widget.onChanged?.call(draft);
    }
    if (mounted) {
      setState(() {
        _draft = null;
        _dragging = false;
      });
    }
  }

  void _cancelDraft() {
    if (_draft != null || _dragging) {
      setState(() {
        _draft = null;
        _dragging = false;
      });
    }
  }

  void _setValue(double value, {bool preview = false}) {
    if (widget.onChanged == null) return;
    final clamped = value.clamp(widget.min, widget.max);
    final steps = ((clamped - widget.min) / widget.step).round();
    final next = (widget.min + steps * widget.step).clamp(
      widget.min,
      widget.max,
    );
    if (preview && widget.commitOnRelease) {
      if (next != _draft) setState(() => _draft = next);
    } else if ((next - _value).abs() > 0.000001) {
      widget.onChanged!(next);
    }
  }

  void _setFromPosition(double x, double width, bool rtl) {
    final usable = math.max(1.0, width - 18);
    var fraction = ((x - 9) / usable).clamp(0.0, 1.0);
    if (rtl) fraction = 1 - fraction;
    _setValue(widget.min + fraction * (widget.max - widget.min), preview: true);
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
    final reduceMotion =
        PikoCosmeticsScope.of(context).reduceMotion ||
        MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion ? Duration.zero : PikoMotion.fast;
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
              LayoutBuilder(
                builder: (context, constraints) {
                  final label = Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          widget.label,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (widget.defaultValue != null) ...[
                        const SizedBox(width: 4),
                        PikoIconButton(
                          icon: LucideIcons.rotateCcw,
                          size: 28,
                          iconSize: 14,
                          tooltip: 'Reset ${widget.label}',
                          onPressed: enabled && _value != widget.defaultValue
                              ? () {
                                  _cancelDraft();
                                  _setValue(widget.defaultValue!);
                                }
                              : null,
                        ),
                      ],
                    ],
                  );
                  final value = Text(
                    widget.formatValue(_value),
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  );
                  if (constraints.maxWidth < 260 &&
                      MediaQuery.textScalerOf(context).scale(13) > 18) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        label,
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: value,
                        ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: label),
                      const SizedBox(width: 8),
                      value,
                    ],
                  );
                },
              ),
              if (widget.description != null) ...[
                const SizedBox(height: 4),
                Text(
                  widget.description!,
                  style: TextStyle(color: colors.textMuted, fontSize: 12),
                ),
              ],
              const SizedBox(height: 5),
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
                  final visibleMarks = width < 220 && marks.length > 2
                      ? <double>{marks.first, marks.last}
                      : marks.toSet();
                  final labeledMarks = widget.labelAllMarks && width >= 440
                      ? visibleMarks
                      : <double>{
                          if (marks.isNotEmpty) marks.first,
                          if (widget.defaultValue != null &&
                              marks.contains(widget.defaultValue) &&
                              (markPosition(widget.defaultValue!) -
                                          markPosition(marks.first))
                                      .abs() >=
                                  56 &&
                              (markPosition(widget.defaultValue!) -
                                          markPosition(marks.last))
                                      .abs() >=
                                  56)
                            widget.defaultValue!,
                          if (marks.isNotEmpty) marks.last,
                        };
                  return Column(
                    children: [
                      MouseRegion(
                        cursor: enabled
                            ? SystemMouseCursors.click
                            : SystemMouseCursors.basic,
                        onEnter: (_) => setState(() => _hovered = true),
                        onExit: (_) => setState(() => _hovered = false),
                        child: Builder(
                          builder: (context) => Listener(
                            onPointerDown: (_) => _pointerCancelled = false,
                            onPointerCancel: (_) {
                              _pointerCancelled = true;
                              _cancelDraft();
                            },
                            child: GestureDetector(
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
                              onTapUp: enabled && widget.commitOnRelease
                                  ? (_) => _commitDraft()
                                  : null,
                              onTapCancel: enabled && widget.commitOnRelease
                                  ? _cancelDraft
                                  : null,
                              onHorizontalDragStart: enabled
                                  ? (details) {
                                      Focus.of(context).requestFocus();
                                      setState(() => _dragging = true);
                                      _setFromPosition(
                                        details.localPosition.dx,
                                        width,
                                        rtl,
                                      );
                                    }
                                  : null,
                              onHorizontalDragEnd: enabled
                                  ? (_) {
                                      if (widget.commitOnRelease &&
                                          !_pointerCancelled) {
                                        _commitDraft();
                                      } else {
                                        setState(() => _dragging = false);
                                      }
                                    }
                                  : null,
                              onHorizontalDragCancel: enabled
                                  ? _cancelDraft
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
                                          color: Color.lerp(
                                            colors.borderStrong,
                                            colors.textMuted,
                                            0.25,
                                          ),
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
                                          gradient: LinearGradient(
                                            begin: rtl
                                                ? Alignment.centerRight
                                                : Alignment.centerLeft,
                                            end: rtl
                                                ? Alignment.centerLeft
                                                : Alignment.centerRight,
                                            colors: [
                                              colors.accent,
                                              Color.lerp(
                                                colors.accent,
                                                colors.textPrimary,
                                                0.55,
                                              )!,
                                            ],
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            PikoRadii.xs,
                                          ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      left: thumbX - 9,
                                      child: AnimatedScale(
                                        scale: _dragging
                                            ? 1.08
                                            : (_hovered ? 1.04 : 1),
                                        duration: duration,
                                        curve: PikoMotion.curve,
                                        child: Container(
                                          width: 18,
                                          height: 18,
                                          decoration: BoxDecoration(
                                            color: colors.textPrimary,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: _focused
                                                  ? colors.accent
                                                  : colors.chatBg,
                                              width: _focused ? 3 : 2,
                                            ),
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
                                        ? colors.online
                                        : colors.textMuted,
                                  ),
                                ),
                                if (labeledMarks.contains(mark))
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
                                            ? colors.online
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
