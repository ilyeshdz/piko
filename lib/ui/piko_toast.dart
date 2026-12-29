import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'piko_icon_button.dart';
import 'piko_popover_menu.dart';
import 'tokens.dart';

enum PikoToastVariant { info, success, danger }

VoidCallback? _activeToastDismiss;

/// Displays a transient bottom-center toast notification on the root overlay.
/// Replaces any currently visible toast cleanly.
void showPikoToast({
  required BuildContext context,
  required String message,
  PikoToastVariant variant = PikoToastVariant.info,
  Duration duration = const Duration(seconds: 3),
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;

  final previousDismiss = _activeToastDismiss;
  _activeToastDismiss = null;
  previousDismiss?.call();

  late final OverlayEntry entry;
  var disposed = false;
  void dismiss() {
    if (disposed) return;
    disposed = true;
    if (identical(_activeToastDismiss, dismiss)) {
      _activeToastDismiss = null;
    }
    if (entry.mounted) {
      entry.remove();
    }
    entry.dispose();
  }

  entry = OverlayEntry(
    builder: (_) => _PikoToastOverlay(
      message: message,
      variant: variant,
      duration: duration,
      onDismiss: dismiss,
    ),
  );
  _activeToastDismiss = dismiss;
  overlay.insert(entry);
}

class _PikoToastOverlay extends StatefulWidget {
  const _PikoToastOverlay({
    required this.message,
    required this.variant,
    required this.duration,
    required this.onDismiss,
  });

  final String message;
  final PikoToastVariant variant;
  final Duration duration;
  final VoidCallback onDismiss;

  @override
  State<_PikoToastOverlay> createState() => _PikoToastOverlayState();
}

class _PikoToastOverlayState extends State<_PikoToastOverlay> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.duration, widget.onDismiss);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final (IconData icon, Color iconColor) = switch (widget.variant) {
      PikoToastVariant.info => (LucideIcons.info, colors.accent),
      PikoToastVariant.success => (LucideIcons.circleCheck, colors.online),
      PikoToastVariant.danger => (LucideIcons.circleAlert, colors.danger),
    };

    return Positioned(
      left: 24,
      right: 24,
      bottom: 24,
      child: Center(
        child: PikoPopoverSurface(
          borderRadius: 999,
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
          constraints: const BoxConstraints(maxWidth: 480),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 16, color: iconColor),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  widget.message,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              PikoIconButton(
                icon: LucideIcons.x,
                tooltip: 'Dismiss',
                size: 22,
                iconSize: 13,
                onPressed: widget.onDismiss,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
