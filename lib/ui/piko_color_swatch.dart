import 'package:material_ui/material_ui.dart';

import 'piko_tooltip.dart';
import 'tokens.dart';

Color? _parseSwatchHex(String raw) {
  var cleaned = raw.trim().replaceFirst('#', '');
  if (cleaned.length == 6) cleaned = 'FF$cleaned';
  if (cleaned.length != 8) return null;
  final value = int.tryParse(cleaned, radix: 16);
  return value == null ? null : Color(value);
}

/// Circular color swatch selector with theme-aware selection ring and tooltip.
class PikoColorSwatchPicker extends StatelessWidget {
  const PikoColorSwatchPicker({
    super.key,
    required this.swatches,
    required this.selectedHex,
    required this.onSelected,
    this.swatchSize = 26,
    this.spacing = 8,
  });

  final List<String> swatches;
  final String selectedHex;
  final ValueChanged<String> onSelected;
  final double swatchSize;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final normalized = selectedHex.trim().toUpperCase();

    return Wrap(
      spacing: spacing,
      runSpacing: spacing,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        for (final hex in swatches)
          PikoTooltip(
            label: hex,
            child: Semantics(
              button: true,
              selected: normalized == hex.toUpperCase(),
              label: 'Color $hex',
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => onSelected(hex),
                  child: Container(
                    width: swatchSize,
                    height: swatchSize,
                    decoration: BoxDecoration(
                      color: _parseSwatchHex(hex),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: normalized == hex.toUpperCase()
                            ? colors.textPrimary
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
