import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

class _WindowActiveNotifier extends ValueNotifier<bool>
    with WidgetsBindingObserver {
  _WindowActiveNotifier._()
    : super(_isActive(WidgetsBinding.instance.lifecycleState));

  static final _WindowActiveNotifier instance = _WindowActiveNotifier._();

  bool _observing = false;

  static bool _isActive(AppLifecycleState? state) =>
      state == null || state == AppLifecycleState.resumed;

  @override
  void addListener(VoidCallback listener) {
    final wasEmpty = !hasListeners;
    super.addListener(listener);
    if (wasEmpty && !_observing) {
      value = _isActive(WidgetsBinding.instance.lifecycleState);
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners && _observing) {
      WidgetsBinding.instance.removeObserver(this);
      _observing = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    value = _isActive(state);
  }
}

/// Clean dark bordered text field for settings, dialogs, search, and composer
/// inputs.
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
    this.prefix,
    this.suffix,
    this.obscureText = false,
    this.enabled = true,
    this.monospace = false,
    this.borderless = false,
    this.fillColor,
    this.contentPadding,
    this.fontSize,
    this.textHeight,
    this.textInputAction,
    this.maxLength,
    this.showCounter = false,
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
  final Widget? prefix;
  final Widget? suffix;
  final bool obscureText;
  final bool enabled;
  final bool monospace;
  final bool borderless;
  final Color? fillColor;
  final EdgeInsetsGeometry? contentPadding;
  final double? fontSize;
  final double? textHeight;
  final TextInputAction? textInputAction;
  final int? maxLength;
  final bool showCounter;
  final int maxLines;
  final int? minLines;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final resolvedPadding =
        contentPadding ??
        EdgeInsets.symmetric(
          horizontal: isDense ? 12 : 16,
          vertical: isDense ? 8 : 12,
        );
    final resolvedPrefix =
        prefix ??
        (prefixIcon != null
            ? Icon(prefixIcon, size: isDense ? 15 : 16, color: colors.textMuted)
            : null);

    final field = ValueListenableBuilder<bool>(
      valueListenable: _WindowActiveNotifier.instance,
      builder: (context, windowActive, child) => TickerMode(
        enabled: windowActive && TickerMode.valuesOf(context).enabled,
        child: child!,
      ),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        autofocus: autofocus,
        enabled: enabled,
        obscureText: obscureText,
        maxLength: maxLength,
        textInputAction: textInputAction,
        maxLines: obscureText ? 1 : maxLines,
        minLines: minLines,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        textAlignVertical: TextAlignVertical.center,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: fontSize ?? (monospace ? 12 : (isDense ? 12.5 : 13.5)),
          fontFamily: monospace ? kPikoMonospaceFamily : null,
          fontFamilyFallback: monospace ? kPikoMonospaceFallback : null,
          fontFeatures: monospace
              ? const <FontFeature>[FontFeature.tabularFigures()]
              : null,
          height: textHeight,
        ),
        decoration: InputDecoration(
          isDense: isDense,
          hoverColor: Colors.transparent,
          hintText: hintText,
          filled: !borderless,
          fillColor: borderless ? null : (fillColor ?? colors.searchBg),
          contentPadding: resolvedPadding,
          counterText: maxLength != null && !showCounter ? '' : null,
          counterStyle: showCounter
              ? TextStyle(color: colors.textMuted, fontSize: 11)
              : null,
          prefixIcon: resolvedPrefix,
          prefixIconConstraints: BoxConstraints(
            minWidth: isDense ? 30 : 34,
            minHeight: isDense ? 30 : 34,
          ),
          suffixIcon: suffix,
          suffixIconConstraints: BoxConstraints(
            minWidth: isDense ? 26 : 28,
            minHeight: isDense ? 26 : 28,
          ),
          border: borderless
              ? InputBorder.none
              : OutlineInputBorder(
                  borderRadius: BorderRadius.circular(PikoRadii.md),
                  borderSide: BorderSide(color: colors.borderStrong),
                ),
          enabledBorder: borderless
              ? InputBorder.none
              : OutlineInputBorder(
                  borderRadius: BorderRadius.circular(PikoRadii.md),
                  borderSide: BorderSide(color: colors.border),
                ),
          focusedBorder: borderless
              ? InputBorder.none
              : OutlineInputBorder(
                  borderRadius: BorderRadius.circular(PikoRadii.md),
                  borderSide: BorderSide(color: colors.accent, width: 1.4),
                ),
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
