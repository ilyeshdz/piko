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
    this.allowAlpha = false,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final List<String> swatches;
  final bool allowDefault;
  final bool allowAlpha;

  @override
  Widget build(BuildContext context) => PikoSettingsField(
    label: label,
    stackControl: true,
    alignControlStart: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (swatches.isNotEmpty)
          PikoColorSwatchPicker(
            swatches: swatches,
            selectedHex: value,
            onSelected: onChanged,
            swatchSize: 24,
          ),
        if (swatches.isNotEmpty) const SizedBox(height: 10),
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
                allowAlpha: allowAlpha,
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

Color? _parseRgb(String text, {bool allowAlpha = false}) {
  final clean = text.trim().replaceFirst(RegExp(r'^#'), '');
  if (RegExp(r'^[a-fA-F0-9]{6}$').hasMatch(clean)) {
    return Color(0xFF000000 | int.parse(clean, radix: 16));
  }
  if (allowAlpha && RegExp(r'^[a-fA-F0-9]{8}$').hasMatch(clean)) {
    return Color(int.parse(clean, radix: 16));
  }
  return null;
}

String _rgbHex(Color color, {bool allowAlpha = false}) {
  final argb = color.toARGB32();
  final value = allowAlpha && (argb >> 24) != 0xFF
      ? argb.toRadixString(16).padLeft(8, '0')
      : (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
  return '#${value.toUpperCase()}';
}

class _ColorDialog extends StatefulWidget {
  const _ColorDialog({
    required this.label,
    required this.initial,
    required this.allowDefault,
    required this.allowAlpha,
  });

  final String label;
  final String initial;
  final bool allowDefault;
  final bool allowAlpha;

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
    final value = _parseRgb(_hex.text, allowAlpha: widget.allowAlpha);
    return PikoDialog(
      title: widget.label,
      scrollable: true,
      content: LayoutBuilder(
        builder: (context, constraints) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ColorPicker(
              pickerColor: value ?? colors.accent,
              onColorChanged: (color) => setState(
                () => _hex.text = _rgbHex(color, allowAlpha: widget.allowAlpha),
              ),
              enableAlpha: widget.allowAlpha,
              labelTypes: const [],
              portraitOnly: true,
              colorPickerWidth: constraints.maxWidth.clamp(0, 340).toDouble(),
              pickerAreaHeightPercent: 0.6,
              pickerAreaBorderRadius: BorderRadius.circular(PikoRadii.md),
            ),
            PikoInput(
              label: 'Hex color',
              controller: _hex,
              hintText: widget.allowAlpha
                  ? '#AARRGGBB'
                  : PikoColors.defaultAccentHex,
              onChanged: (_) => setState(() {}),
            ),
            if (value == null && _hex.text.isNotEmpty)
              Text(
                widget.allowAlpha
                    ? 'Enter six or eight hex digits.'
                    : 'Enter six hex digits.',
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
              : () => Navigator.pop(
                  context,
                  _rgbHex(value, allowAlpha: widget.allowAlpha),
                ),
        ),
      ],
    );
  }
}
