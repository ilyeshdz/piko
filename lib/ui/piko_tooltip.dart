import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

enum PikoTooltipDirection { top, bottom, left, right }

/// Physical dark keyboard keycap badge (e.g. `⌘`, `⇧`, `M`).
class PikoKeycap extends StatelessWidget {
  const PikoKeycap(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Container(
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.railBg,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: colors.borderStrong),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Text(
        label,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          height: 1.0,
        ),
      ),
    );
  }
}

/// Compact floating tooltip with optional keyboard shortcut
/// keycaps. Uses a [CustomSingleChildLayout] with loose constraints so it
/// always sizes tightly to its content and stays clamped inside the viewport.
class PikoTooltip extends StatefulWidget {
  const PikoTooltip({
    super.key,
    required this.label,
    required this.child,
    this.leading,
    this.artwork,
    this.description,
    this.shortcuts = const <String>[],
    this.direction = PikoTooltipDirection.top,
  });

  final String label;
  final Widget child;
  final Widget? leading;
  final Widget? artwork;
  final String? description;
  final List<String> shortcuts;
  final PikoTooltipDirection direction;

  @override
  State<PikoTooltip> createState() => _PikoTooltipState();
}

class _PikoTooltipState extends State<PikoTooltip> {
  OverlayEntry? _entry;
  bool _hovered = false;

  void _scheduleShow() {
    _hovered = true;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted && _hovered) _show();
      });
      return;
    }
    _show();
  }

  void _show() {
    if (_entry != null || !mounted || !_hovered || widget.label.isEmpty) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    final renderObject = context.findRenderObject();
    if (overlay == null ||
        renderObject is! RenderBox ||
        !renderObject.hasSize) {
      return;
    }

    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    final origin = overlayBox != null
        ? renderObject.localToGlobal(Offset.zero, ancestor: overlayBox)
        : renderObject.localToGlobal(Offset.zero);
    final targetRect = origin & renderObject.size;
    final viewport = overlayBox?.size ?? MediaQuery.of(context).size;
    final effectiveDirection = _pickDirection(targetRect, viewport);
    final colors = context.pikoColors;

    final entry = OverlayEntry(
      builder: (_) => Positioned.fill(
        child: IgnorePointer(
          child: CustomSingleChildLayout(
            delegate: _PikoTooltipLayoutDelegate(
              targetRect: targetRect,
              direction: effectiveDirection,
              gap: 8,
              margin: 8,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: _TooltipBubble(
                label: widget.label,
                leading: widget.leading,
                artwork: widget.artwork,
                description: widget.description,
                shortcuts: widget.shortcuts,
                direction: effectiveDirection,
                colors: colors,
              ),
            ),
          ),
        ),
      ),
    );
    _entry = entry;
    overlay.insert(entry);
  }

  PikoTooltipDirection _pickDirection(Rect target, Size viewport) {
    return switch (widget.direction) {
      PikoTooltipDirection.top =>
        target.top < 72
            ? PikoTooltipDirection.bottom
            : PikoTooltipDirection.top,
      PikoTooltipDirection.bottom =>
        (viewport.height - target.bottom) < 72
            ? PikoTooltipDirection.top
            : PikoTooltipDirection.bottom,
      PikoTooltipDirection.right =>
        (viewport.width - target.right) < 160
            ? PikoTooltipDirection.left
            : PikoTooltipDirection.right,
      PikoTooltipDirection.left =>
        target.left < 160
            ? PikoTooltipDirection.right
            : PikoTooltipDirection.left,
    };
  }

  void _hide() {
    _hovered = false;
    final entry = _entry;
    _entry = null;
    if (entry != null) {
      entry.remove();
      entry.dispose();
    }
  }

  @override
  void deactivate() {
    _hide();
    super.deactivate();
  }

  @override
  void dispose() {
    _hide();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _hide(),
      child: MouseRegion(
        onEnter: (_) => _scheduleShow(),
        onExit: (_) => _hide(),
        child: widget.child,
      ),
    );
  }
}

class _PikoTooltipLayoutDelegate extends SingleChildLayoutDelegate {
  _PikoTooltipLayoutDelegate({
    required this.targetRect,
    required this.direction,
    required this.gap,
    required this.margin,
  });

  final Rect targetRect;
  final PikoTooltipDirection direction;
  final double gap;
  final double margin;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return constraints.loosen();
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    double dx;
    double dy;

    switch (direction) {
      case PikoTooltipDirection.top:
        dx = targetRect.center.dx - childSize.width / 2;
        dy = targetRect.top - childSize.height - gap;
        if (dy < margin) {
          dy = targetRect.bottom + gap;
        }
      case PikoTooltipDirection.bottom:
        dx = targetRect.center.dx - childSize.width / 2;
        dy = targetRect.bottom + gap;
        if (dy + childSize.height > size.height - margin) {
          dy = targetRect.top - childSize.height - gap;
        }
      case PikoTooltipDirection.right:
        dx = targetRect.right + gap;
        dy = targetRect.center.dy - childSize.height / 2;
        if (dx + childSize.width > size.width - margin) {
          dx = targetRect.left - childSize.width - gap;
        }
      case PikoTooltipDirection.left:
        dx = targetRect.left - childSize.width - gap;
        dy = targetRect.center.dy - childSize.height / 2;
        if (dx < margin) {
          dx = targetRect.right + gap;
        }
    }

    final maxDx = (size.width - childSize.width - margin).clamp(
      margin,
      double.infinity,
    );
    final maxDy = (size.height - childSize.height - margin).clamp(
      margin,
      double.infinity,
    );
    return Offset(dx.clamp(margin, maxDx), dy.clamp(margin, maxDy));
  }

  @override
  bool shouldRelayout(covariant _PikoTooltipLayoutDelegate oldDelegate) {
    return targetRect != oldDelegate.targetRect ||
        direction != oldDelegate.direction ||
        gap != oldDelegate.gap ||
        margin != oldDelegate.margin;
  }
}

class _TooltipBubble extends StatelessWidget {
  const _TooltipBubble({
    required this.label,
    required this.shortcuts,
    required this.direction,
    required this.colors,
    this.leading,
    this.artwork,
    this.description,
  });

  final String label;
  final Widget? leading;
  final Widget? artwork;
  final String? description;
  final List<String> shortcuts;
  final PikoTooltipDirection direction;
  final PikoColors colors;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      constraints: const BoxConstraints(maxWidth: 280),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(PikoRadii.md),
        border: Border.all(color: colors.borderStrong),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.48),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (artwork != null) ...[
            Padding(padding: const EdgeInsets.all(8), child: artwork!),
            const SizedBox(height: 4),
          ],
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (leading != null) ...<Widget>[
                leading!,
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
          if (description != null)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                description!,
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.textSecondary, fontSize: 12),
              ),
            ),
          if (shortcuts.isNotEmpty) ...<Widget>[
            const SizedBox(height: 5),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (var i = 0; i < shortcuts.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: 4),
                  PikoKeycap(shortcuts[i]),
                ],
              ],
            ),
          ],
        ],
      ),
    );

    final caret = CustomPaint(
      size:
          direction == PikoTooltipDirection.top ||
              direction == PikoTooltipDirection.bottom
          ? const Size(10, 5)
          : const Size(5, 10),
      painter: _CaretPainter(
        direction: direction,
        fillColor: colors.surfaceElevated,
        borderColor: colors.borderStrong,
      ),
    );

    return switch (direction) {
      PikoTooltipDirection.top => Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[card, caret],
      ),
      PikoTooltipDirection.bottom => Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[caret, card],
      ),
      PikoTooltipDirection.right => Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[caret, card],
      ),
      PikoTooltipDirection.left => Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[card, caret],
      ),
    };
  }
}

class _CaretPainter extends CustomPainter {
  _CaretPainter({
    required this.direction,
    required this.fillColor,
    required this.borderColor,
  });

  final PikoTooltipDirection direction;
  final Color fillColor;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    switch (direction) {
      case PikoTooltipDirection.top:
        path
          ..moveTo(0, 0)
          ..lineTo(size.width / 2, size.height)
          ..lineTo(size.width, 0)
          ..close();
      case PikoTooltipDirection.bottom:
        path
          ..moveTo(0, size.height)
          ..lineTo(size.width / 2, 0)
          ..lineTo(size.width, size.height)
          ..close();
      case PikoTooltipDirection.right:
        path
          ..moveTo(size.width, 0)
          ..lineTo(0, size.height / 2)
          ..lineTo(size.width, size.height)
          ..close();
      case PikoTooltipDirection.left:
        path
          ..moveTo(0, 0)
          ..lineTo(size.width, size.height / 2)
          ..lineTo(0, size.height)
          ..close();
    }

    canvas.drawPath(path, Paint()..color = fillColor);

    final edge = Path();
    switch (direction) {
      case PikoTooltipDirection.top:
        edge
          ..moveTo(0, 0)
          ..lineTo(size.width / 2, size.height)
          ..lineTo(size.width, 0);
      case PikoTooltipDirection.bottom:
        edge
          ..moveTo(0, size.height)
          ..lineTo(size.width / 2, 0)
          ..lineTo(size.width, size.height);
      case PikoTooltipDirection.right:
        edge
          ..moveTo(size.width, 0)
          ..lineTo(0, size.height / 2)
          ..lineTo(size.width, size.height);
      case PikoTooltipDirection.left:
        edge
          ..moveTo(0, 0)
          ..lineTo(size.width, size.height / 2)
          ..lineTo(0, size.height);
    }

    canvas.drawPath(
      edge,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _CaretPainter oldDelegate) {
    return direction != oldDelegate.direction ||
        fillColor != oldDelegate.fillColor ||
        borderColor != oldDelegate.borderColor;
  }
}
