import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'piko_button.dart';
import 'piko_color_swatch.dart';
import 'piko_dialog.dart';
import 'piko_input.dart';
import 'piko_switch.dart';
import 'tokens.dart';

/// Preset swatches and a full color picker for opaque RGB settings.
class PikoColorField extends StatelessWidget {
  const PikoColorField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.swatches = const [],
    this.allowDefault = false,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final List<String> swatches;
  final bool allowDefault;

  @override
  Widget build(BuildContext context) => PikoSettingsField(
    label: label,
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (swatches.isNotEmpty)
          PikoColorSwatchPicker(
            swatches: swatches,
            selectedHex: value,
            onSelected: onChanged,
            swatchSize: 24,
          ),
        PikoButton(
          label: value.isEmpty ? 'Choose color' : value.toUpperCase(),
          variant: PikoButtonVariant.secondary,
          icon: LucideIcons.pipette,
          size: PikoButtonSize.sm,
          onPressed: () async {
            final chosen = await showPikoDialog<String>(
              context: context,
              barrierLabel: label,
              builder: (_) => _ColorDialog(
                label: label,
                initial: value,
                allowDefault: allowDefault,
              ),
            );
            if (!context.mounted || chosen == null) return;
            onChanged(chosen);
          },
        ),
      ],
    ),
  );
}

Color? _parseRgb(String text) {
  final clean = text.trim().replaceFirst(RegExp(r'^#'), '');
  if (!RegExp(r'^[a-fA-F0-9]{6}$').hasMatch(clean)) return null;
  return Color(0xFF000000 | int.parse(clean, radix: 16));
}

String _rgbHex(Color color) =>
    '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

class _ColorDialog extends StatefulWidget {
  const _ColorDialog({
    required this.label,
    required this.initial,
    required this.allowDefault,
  });

  final String label;
  final String initial;
  final bool allowDefault;

  @override
  State<_ColorDialog> createState() => _ColorDialogState();
}

class _ColorDialogState extends State<_ColorDialog> {
  late final _hex = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final value = _parseRgb(_hex.text);
    return PikoDialog(
      title: widget.label,
      scrollable: true,
      content: LayoutBuilder(
        builder: (context, constraints) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ColorPicker(
              pickerColor: value ?? colors.accent,
              onColorChanged: (color) =>
                  setState(() => _hex.text = _rgbHex(color)),
              enableAlpha: false,
              labelTypes: const [],
              portraitOnly: true,
              colorPickerWidth: constraints.maxWidth.clamp(0, 340).toDouble(),
              pickerAreaHeightPercent: 0.6,
              pickerAreaBorderRadius: BorderRadius.circular(PikoRadii.md),
            ),
            PikoInput(
              label: 'Hex color',
              controller: _hex,
              hintText: PikoColors.defaultAccentHex,
              onChanged: (_) => setState(() {}),
            ),
            if (value == null && _hex.text.isNotEmpty)
              Text(
                'Enter six hex digits.',
                style: TextStyle(color: colors.danger),
              ),
          ],
        ),
      ),
      actions: [
        if (widget.allowDefault)
          PikoButton(
            label: 'Use default',
            variant: PikoButtonVariant.ghost,
            onPressed: () => Navigator.pop(context, ''),
          ),
        PikoButton(
          label: 'Cancel',
          variant: PikoButtonVariant.ghost,
          onPressed: () => Navigator.pop(context),
        ),
        PikoButton(
          label: 'Use color',
          onPressed: value == null
              ? null
              : () => Navigator.pop(context, _rgbHex(value)),
        ),
      ],
    );
  }
}
