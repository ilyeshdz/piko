import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Integrated macOS-aware top titlebar spanning the full window width.
///
/// Reserves leading space on macOS for the native overlay traffic lights and
/// forwards drag / double-click zoom events to `WindowBridge`.
class PikoWindowTitleBar extends StatelessWidget {
  const PikoWindowTitleBar({
    super.key,
    this.title = 'Piko',
    this.center,
    this.trailing,
    this.onStartDragging,
    this.onDoubleTapZoom,
  });

  final String title;
  final Widget? center;
  final Widget? trailing;
  final VoidCallback? onStartDragging;
  final VoidCallback? onDoubleTapZoom;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final isMacOS = !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (_) => onStartDragging?.call(),
      onDoubleTap: () => onDoubleTapZoom?.call(),
      child: Container(
        height: isMacOS ? 36 : 32,
        padding: EdgeInsets.only(
          left: isMacOS ? 78 : 14,
          right: 16,
        ),
        decoration: BoxDecoration(
          color: colors.titlebarBg,
          border: Border(bottom: BorderSide(color: colors.border)),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: center ?? const SizedBox.shrink(),
            ),
            if (trailing != null) ...<Widget>[
              trailing!,
              const SizedBox(width: 8),
            ],
            Text(
              title,
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
