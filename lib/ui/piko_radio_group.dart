import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

class PikoRadioOption<T> {
  const PikoRadioOption({
    required this.value,
    required this.title,
    this.description,
    this.icon,
  });

  final T value;
  final String title;
  final String? description;
  final IconData? icon;
}

/// A theme-aware, accessible set of mutually exclusive descriptive choices.
class PikoRadioGroup<T> extends StatelessWidget {
  const PikoRadioGroup({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.label,
    this.heading,
    this.spacing = 4,
  });

  final List<PikoRadioOption<T>> options;
  final T value;
  final ValueChanged<T>? onChanged;
  final String? label;
  final String? heading;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (heading != null) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                heading!,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
          for (var index = 0; index < options.length; index++) ...[
            if (index > 0) SizedBox(height: spacing),
            _PikoRadioOptionTile<T>(
              option: options[index],
              selected: options[index].value == value,
              enabled: onChanged != null,
              onTap: onChanged == null
                  ? null
                  : () => onChanged!(options[index].value),
              selectedColor: colors.accent,
              titleColor: colors.textPrimary,
              descriptionColor: colors.textMuted,
              borderColor: colors.border,
            ),
          ],
        ],
      ),
    );
  }
}

class _PikoRadioOptionTile<T> extends StatelessWidget {
  const _PikoRadioOptionTile({
    required this.option,
    required this.selected,
    required this.enabled,
    required this.onTap,
    required this.selectedColor,
    required this.titleColor,
    required this.descriptionColor,
    required this.borderColor,
  });

  final PikoRadioOption<T> option;
  final bool selected;
  final bool enabled;
  final VoidCallback? onTap;
  final Color selectedColor;
  final Color titleColor;
  final Color descriptionColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final radioColor = enabled ? selectedColor : colors.textMuted;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: enabled,
      button: true,
      label: option.title,
      value: option.description,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected ? radioColor : borderColor,
                        width: selected ? 2 : 1,
                      ),
                    ),
                    child: selected
                        ? Center(
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: radioColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                          )
                        : null,
                  ),
                ),
                const SizedBox(width: 10),
                if (option.icon case final icon?) ...[
                  Container(
                    width: 32,
                    height: 32,
                    margin: const EdgeInsets.only(right: 10),
                    decoration: BoxDecoration(
                      color: colors.surfaceElevated,
                      borderRadius: BorderRadius.circular(PikoRadii.sm),
                    ),
                    child: Icon(icon, size: 17, color: colors.textMuted),
                  ),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        option.title,
                        style: TextStyle(
                          color: enabled ? titleColor : descriptionColor,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (option.description case final description?) ...[
                        const SizedBox(height: 3),
                        Text(
                          description,
                          style: TextStyle(
                            color: descriptionColor,
                            fontSize: 13.5,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
