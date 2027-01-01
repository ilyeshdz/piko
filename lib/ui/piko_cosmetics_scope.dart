import 'package:material_ui/material_ui.dart';

import '../core/network/yapin_media_url.dart';
import 'piko_image_cache.dart';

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
    this.autoplayDecorations = false,
  });

  final bool disableAllDecorations;
  final bool showNameplates;
  final bool showProfileEffects;
  final bool showAvatarDecorations;
  final bool showCustomNameStyles;
  final bool showNameTextEffects;
  final bool reduceMotion;
  final bool autoplayDecorations;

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
        other.autoplayDecorations == autoplayDecorations &&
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
    autoplayDecorations,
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

/// Keep the first frame visible while Flutter detaches the image stream.
/// Scope this to decorative artwork so message media stays independent.
class PikoDecorativeMotion extends StatefulWidget {
  const PikoDecorativeMotion({super.key, required this.child});
  final Widget child;
  @override
  State<PikoDecorativeMotion> createState() => _PikoDecorativeMotionState();
}

class _PikoDecorativeMotionState extends State<PikoDecorativeMotion> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final config = PikoCosmeticsScope.of(context);
    final motion =
        !config.reduceMotion && !MediaQuery.disableAnimationsOf(context);
    final hover = motion && !config.autoplayDecorations;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: TickerMode(
        enabled: motion && (!hover || _hovered),
        child: widget.child,
      ),
    );
  }
}

/// Prefer the CDN still at rest, avoiding a full GIF codec per visible avatar.
/// Missing stills fall back to the original under the same playback policy.
class PikoDecorativeImage extends StatelessWidget {
  const PikoDecorativeImage({
    super.key,
    required this.url,
    required this.size,
    required this.decodePx,
    required this.fallback,
    this.opacity,
  });
  final String url;
  final double size;
  final int decodePx;
  final Widget fallback;
  final Animation<double>? opacity;

  @override
  Widget build(BuildContext context) {
    final paused = !TickerMode.valuesOf(context).enabled;
    final still = !paused ? null : YapinMediaUrlBuilder.decorativeStill(url);
    Widget image(String source, Widget error) => Image(
      key: ValueKey(url),
      gaplessPlayback: true,
      image: PikoImageCache.decorativeProvider(
        source,
        paused: paused,
        maxWidth: decodePx,
        maxHeight: decodePx,
      ),
      width: size,
      height: size,
      fit: BoxFit.cover,
      opacity: opacity,
      filterQuality: FilterQuality.low,
      errorBuilder: (_, _, _) => error,
    );
    final original = image(url, fallback);
    return still == null ? original : image(still, original);
  }
}
