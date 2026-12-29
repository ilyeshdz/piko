import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'piko_button.dart';
import 'tokens.dart';

/// Floating actions shown while a form has edits that have not been saved.
class PikoUnsavedChangesBar extends StatefulWidget {
  const PikoUnsavedChangesBar({
    super.key,
    required this.onReset,
    required this.onSave,
    this.loading = false,
    this.message = 'You have unsaved changes',
    this.saveLabel = 'Save changes',
  });

  final VoidCallback onReset;
  final VoidCallback onSave;
  final bool loading;
  final String message;
  final String saveLabel;

  @override
  State<PikoUnsavedChangesBar> createState() => _PikoUnsavedChangesBarState();
}

class _PikoUnsavedChangesBarState extends State<PikoUnsavedChangesBar> {
  OverlayEntry? _entry;
  bool _insertScheduled = false;
  bool _updateScheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_entry != null || _insertScheduled) return;
    _insertScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _insertScheduled = false;
      if (!mounted || _entry != null) return;
      final entry = OverlayEntry(builder: _buildFloatingBar);
      _entry = entry;
      Overlay.of(context).insert(entry);
    });
  }

  @override
  void didUpdateWidget(covariant PikoUnsavedChangesBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_entry == null || _updateScheduled) return;
    _updateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateScheduled = false;
      if (mounted) _entry?.markNeedsBuild();
    });
  }

  @override
  void deactivate() {
    _removeEntry();
    super.deactivate();
  }

  @override
  void dispose() {
    _removeEntry();
    super.dispose();
  }

  void _removeEntry() {
    final entry = _entry;
    if (entry == null) return;
    entry.remove();
    entry.dispose();
    _entry = null;
  }

  Widget _buildFloatingBar(BuildContext context) {
    final colors = context.pikoColors;
    return Positioned.fill(
      child: SafeArea(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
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
                  label: widget.message,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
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
                            widget.message,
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
                          onPressed: widget.loading ? null : widget.onReset,
                        ),
                        const SizedBox(width: 8),
                        PikoButton(
                          label: widget.saveLabel,
                          icon: LucideIcons.save,
                          size: PikoButtonSize.sm,
                          loading: widget.loading,
                          onPressed: widget.loading ? null : widget.onSave,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
