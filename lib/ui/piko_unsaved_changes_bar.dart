import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'piko_button.dart';
import 'tokens.dart';

/// Floating actions shown inside the bounds of a form with unsaved edits.
class PikoUnsavedChangesBar extends StatelessWidget {
  const PikoUnsavedChangesBar({
    super.key,
    required this.onReset,
    required this.onSave,
    this.loading = false,
    this.message = 'You have unsaved changes',
    this.saveLabel = 'Save changes',
    this.alignment = Alignment.center,
    this.canSave = true,
  });

  final VoidCallback onReset;
  final VoidCallback onSave;
  final bool loading;
  final String message;
  final String saveLabel;
  final AlignmentGeometry alignment;
  final bool canSave;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Align(
      alignment: alignment,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 1, end: 0),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 190),
            curve: Curves.easeOutCubic,
            builder: (context, progress, child) => Transform.translate(
              offset: Offset(0, progress * 12),
              child: Opacity(opacity: 1 - progress, child: child),
            ),
            child: Semantics(
              liveRegion: true,
              label: message,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceElevated,
                  borderRadius: BorderRadius.circular(PikoRadii.lg),
                  border: Border.all(color: colors.borderStrong),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Row(
                  children: <Widget>[
                    Icon(
                      LucideIcons.circleAlert,
                      size: 17,
                      color: colors.textSecondary,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        message,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    PikoButton(
                      label: 'Reset',
                      variant: PikoButtonVariant.ghost,
                      size: PikoButtonSize.sm,
                      onPressed: loading ? null : onReset,
                    ),
                    const SizedBox(width: 8),
                    PikoButton(
                      label: saveLabel,
                      icon: LucideIcons.save,
                      size: PikoButtonSize.sm,
                      loading: loading,
                      onPressed: loading || !canSave ? null : onSave,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
