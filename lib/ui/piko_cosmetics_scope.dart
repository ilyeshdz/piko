import 'package:material_ui/material_ui.dart';

/// Controls visibility of decorative profile/member features and motion.
class PikoCosmeticsConfig {
  const PikoCosmeticsConfig({
    this.disableAllDecorations = false,
    this.showNameplates = true,
    this.showProfileEffects = true,
    this.showAvatarDecorations = true,
    this.showCustomNameStyles = true,
    this.showNameTextEffects = true,
    this.reduceMotion = false,
  });

  final bool disableAllDecorations;
  final bool showNameplates;
  final bool showProfileEffects;
  final bool showAvatarDecorations;
  final bool showCustomNameStyles;
  final bool showNameTextEffects;
  final bool reduceMotion;

  bool get effectiveNameplates => !disableAllDecorations && showNameplates;
  bool get effectiveProfileEffects =>
      !disableAllDecorations && showProfileEffects;
  bool get effectiveAvatarDecorations =>
      !disableAllDecorations && showAvatarDecorations;
  bool get effectiveCustomNameStyles =>
      !disableAllDecorations && showCustomNameStyles;
  bool get effectiveNameTextEffects =>
      !disableAllDecorations &&
      showCustomNameStyles &&
      showNameTextEffects &&
      !reduceMotion;

  @override
  bool operator ==(Object other) {
    return other is PikoCosmeticsConfig &&
        other.disableAllDecorations == disableAllDecorations &&
        other.showNameplates == showNameplates &&
        other.showProfileEffects == showProfileEffects &&
        other.showAvatarDecorations == showAvatarDecorations &&
        other.showCustomNameStyles == showCustomNameStyles &&
        other.showNameTextEffects == showNameTextEffects &&
        other.reduceMotion == reduceMotion;
  }

  @override
  int get hashCode => Object.hash(
    disableAllDecorations,
    showNameplates,
    showProfileEffects,
    showAvatarDecorations,
    showCustomNameStyles,
    showNameTextEffects,
    reduceMotion,
  );
}

/// Inherited scope exposing [PikoCosmeticsConfig] to all Piko UI primitives,
/// dialogs, popovers, and overlays.
class PikoCosmeticsScope extends InheritedWidget {
  const PikoCosmeticsScope({
    super.key,
    required this.config,
    required super.child,
  });

  final PikoCosmeticsConfig config;

  static PikoCosmeticsConfig of(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<PikoCosmeticsScope>()
            ?.config ??
        const PikoCosmeticsConfig();
  }

  @override
  bool updateShouldNotify(covariant PikoCosmeticsScope oldWidget) =>
      oldWidget.config != config;
}
