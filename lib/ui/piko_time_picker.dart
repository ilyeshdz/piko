import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'piko_button.dart';
import 'tokens.dart';

/// Branded, 24-hour time selector backed by `material_ui`'s time picker.
class PikoTimePicker extends StatelessWidget {
  const PikoTimePicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.semanticLabel = 'Choose time',
  });

  final TimeOfDay value;
  final ValueChanged<TimeOfDay>? onChanged;
  final bool enabled;
  final String semanticLabel;

  String _format(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

  Future<void> _openPicker(BuildContext context) async {
    if (!enabled || onChanged == null) return;
    final colors = context.pikoColors;
    final picked = await showTimePicker(
      context: context,
      initialTime: value,
      initialEntryMode: TimePickerEntryMode.input,
      helpText: semanticLabel,
      cancelText: 'Cancel',
      confirmText: 'Set time',
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final theme = Theme.of(context);
        return MediaQuery(
          data: media.copyWith(alwaysUse24HourFormat: true),
          child: Theme(
            data: theme.copyWith(
              timePickerTheme: TimePickerThemeData(
                backgroundColor: colors.surfaceElevated,
                dialBackgroundColor: colors.composerBg,
                dialHandColor: colors.accent,
                dialTextColor: colors.textPrimary,
                hourMinuteColor: colors.activeItemBg,
                hourMinuteTextColor: colors.textPrimary,
                dayPeriodTextColor: colors.textSecondary,
                helpTextStyle: TextStyle(
                  color: colors.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                ),
                confirmButtonStyle: ButtonStyle(
                  foregroundColor: WidgetStatePropertyAll<Color>(colors.accent),
                ),
                cancelButtonStyle: ButtonStyle(
                  foregroundColor: WidgetStatePropertyAll<Color>(
                    colors.textSecondary,
                  ),
                ),
                shape: RoundedRectangleBorder(
                  side: BorderSide(color: colors.border),
                  borderRadius: BorderRadius.circular(PikoRadii.xl),
                ),
              ),
            ),
            child: child!,
          ),
        );
      },
    );
    if (picked != null) onChanged?.call(picked);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled && onChanged != null,
      label: '$semanticLabel, ${_format(value)}',
      child: PikoButton(
        label: _format(value),
        icon: LucideIcons.clock3,
        variant: PikoButtonVariant.secondary,
        size: PikoButtonSize.sm,
        onPressed: enabled && onChanged != null
            ? () => _openPicker(context)
            : null,
      ),
    );
  }
}
