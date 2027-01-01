import 'package:flutter/foundation.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'piko_icon_button.dart';
import 'piko_tooltip.dart';
import 'tokens.dart';

/// Integrated desktop titlebar. On macOS, leaves space for the traffic lights.
class PikoWindowTitleBar extends StatelessWidget {
  const PikoWindowTitleBar({
    super.key,
    this.title = 'Piko',
    this.center,
    this.trailing,
    this.onStartDragging,
    this.onDoubleTapZoom,
    this.onMinimize,
    this.onToggleMaximize,
    this.onClose,
    this.maximized = false,
  });

  final String title;
  final Widget? center;
  final Widget? trailing;
  final VoidCallback? onStartDragging;
  final VoidCallback? onDoubleTapZoom;
  final VoidCallback? onMinimize;
  final VoidCallback? onToggleMaximize;
  final VoidCallback? onClose;
  final bool maximized;

  Widget _dragArea(Widget child) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: onStartDragging == null ? null : (_) => onStartDragging!(),
      onDoubleTap: onDoubleTapZoom,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final isMacOS = !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
    final hasControls =
        onMinimize != null || onToggleMaximize != null || onClose != null;

    return Container(
      height: isMacOS || hasControls ? 36 : 32,
      padding: EdgeInsets.only(
        left: isMacOS ? 78 : 14,
        right: hasControls ? 4 : 16,
      ),
      decoration: BoxDecoration(
        color: colors.titlebarBg,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _dragArea(
              SizedBox.expand(child: center ?? const SizedBox.shrink()),
            ),
          ),
          if (trailing != null) ...<Widget>[
            trailing!,
            const SizedBox(width: 8),
          ],
          _dragArea(
            Text(
              title,
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.1,
              ),
            ),
          ),
          if (hasControls) const SizedBox(width: 8),
          if (onMinimize != null)
            PikoIconButton(
              icon: LucideIcons.minus,
              iconSize: 15,
              tooltip: 'Minimize window',
              keyboardFocusable: true,
              tooltipDirection: PikoTooltipDirection.bottom,
              onPressed: onMinimize,
            ),
          if (onToggleMaximize != null)
            PikoIconButton(
              icon: maximized ? LucideIcons.copy : LucideIcons.square,
              iconSize: 13,
              tooltip: maximized ? 'Restore window' : 'Maximize window',
              keyboardFocusable: true,
              tooltipDirection: PikoTooltipDirection.bottom,
              onPressed: onToggleMaximize,
            ),
          if (onClose != null)
            PikoIconButton(
              icon: LucideIcons.x,
              iconSize: 16,
              tooltip: 'Close window',
              keyboardFocusable: true,
              tooltipDirection: PikoTooltipDirection.bottom,
              danger: true,
              onPressed: onClose,
            ),
        ],
      ),
    );
  }
}
