import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Clean dark bordered text field for settings and search inputs.
class PikoInput extends StatelessWidget {
  const PikoInput({
    super.key,
    this.controller,
    this.focusNode,
    this.autofocus = false,
    this.isDense = false,
    this.label,
    this.hintText,
    this.prefixIcon,
    this.suffix,
    this.obscureText = false,
    this.enabled = true,
    this.monospace = false,
    this.maxLines = 1,
    this.minLines,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool isDense;
  final String? label;
  final String? hintText;
  final IconData? prefixIcon;
  final Widget? suffix;
  final bool obscureText;
  final bool enabled;
  final bool monospace;
  final int maxLines;
  final int? minLines;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final field = TextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      enabled: enabled,
      obscureText: obscureText,
      maxLines: obscureText ? 1 : maxLines,
      minLines: minLines,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      textAlignVertical: TextAlignVertical.center,
      style: TextStyle(
        color: colors.textPrimary,
        fontSize: monospace ? 12 : (isDense ? 12.5 : 13.5),
        fontFamily: monospace ? 'monospace' : null,
      ),
      decoration: InputDecoration(
        isDense: isDense,
        hintText: hintText,
        fillColor: colors.searchBg,
        contentPadding: EdgeInsets.symmetric(
          horizontal: isDense ? 10 : 12,
          vertical: isDense ? 7 : 10,
        ),
        prefixIcon: prefixIcon != null
            ? Icon(prefixIcon, size: isDense ? 15 : 16, color: colors.textMuted)
            : null,
        prefixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: 34),
        suffixIcon: suffix,
        suffixIconConstraints: const BoxConstraints(minWidth: 28, minHeight: 28),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PikoRadii.md),
          borderSide: BorderSide(color: colors.borderStrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PikoRadii.md),
          borderSide: BorderSide(color: colors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PikoRadii.md),
          borderSide: BorderSide(color: colors.accent, width: 1.4),
        ),
      ),
    );

    if (label == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label!,
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        field,
      ],
    );
  }
}
