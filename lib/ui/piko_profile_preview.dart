import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models/profile.dart';
import '../core/network/yapin_media_url.dart';
import 'piko_avatar.dart';
import 'piko_badge.dart';
import 'piko_icon_button.dart';
import 'piko_image_cache.dart';
import 'piko_media_image.dart';
import 'piko_nameplate.dart';
import 'piko_profile_effect.dart';
import 'piko_profile_theme_frame.dart';
import 'piko_styled_name.dart';
import 'tokens.dart';

Color? _parseHexColor(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  final value = raw.startsWith('#') ? raw.substring(1) : raw;
  if (value.length != 6) return null;
  final parsed = int.tryParse(value, radix: 16);
  return parsed == null ? null : Color(0xFF000000 | parsed);
}

/// A live profile card preview with direct avatar and banner edit targets.
class PikoProfilePreview extends StatelessWidget {
  const PikoProfilePreview({
    super.key,
    required this.profile,
    this.presenceStatus = 'online',
    this.avatarImageProvider,
    this.bannerImageProvider,
    this.onPickAvatar,
    this.onPickBanner,
  });

  final YapinProfile profile;
  final String presenceStatus;
  final ImageProvider? avatarImageProvider;
  final ImageProvider? bannerImageProvider;
  final VoidCallback? onPickAvatar;
  final VoidCallback? onPickBanner;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final accent = _parseHexColor(profile.accentColor) ?? colors.accent;
    final customPrimary = _parseHexColor(profile.accentColor);
    final customSecondary = _parseHexColor(profile.accentColor2);
    final second =
        customSecondary ?? Color.lerp(accent, colors.surfaceElevated, 0.5)!;
    final foreground = colors.textPrimary.computeLuminance() > 0.5
        ? Colors.white
        : colors.textPrimary;
    final bannerAlignment = Alignment(
      (((profile.bannerX ?? 50) - 50) / 50).clamp(-1.0, 1.0),
      (((profile.bannerY ?? 50) - 50) / 50).clamp(-1.0, 1.0),
    );
    final bannerUrl = YapinMediaUrlBuilder.resolve(
      'banners',
      profile.bannerPath,
    );
    return SizedBox(
      width: 300,
      child: PikoProfileThemeFrame(
        primary: customPrimary,
        secondary: customSecondary,
        child: Stack(
          children: <Widget>[
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SizedBox(
                  height: 159,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: 118,
                        child: _EditTarget(
                          label: 'Change profile banner',
                          onTap: onPickBanner,
                          child: bannerImageProvider != null
                              ? Image(
                                  image: PikoImageCache.boundedProvider(
                                    bannerImageProvider!,
                                    maxWidth: 512,
                                    maxHeight: 256,
                                  ),
                                  fit: BoxFit.cover,
                                  filterQuality: FilterQuality.low,
                                  errorBuilder: (_, _, _) =>
                                      const SizedBox.shrink(),
                                )
                              : bannerUrl != null
                              ? PikoMediaImage(
                                  url: bannerUrl,
                                  fit: BoxFit.cover,
                                  alignment: bannerAlignment,
                                  cacheWidth: 512,
                                  cacheHeight: 256,
                                  errorWidget: const SizedBox.shrink(),
                                )
                              : DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: <Color>[accent, second],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                      Positioned(
                        left: 14,
                        bottom: 0,
                        child: _EditTarget(
                          label: 'Change profile picture',
                          onTap: onPickAvatar,
                          child: PikoAvatar(
                            initials: profile.initials,
                            imageUrl: YapinMediaUrlBuilder.resolve(
                              'avatars',
                              profile.avatarPath,
                            ),
                            imageProvider: avatarImageProvider,
                            radius: 34,
                            tint: accent,
                            presenceStatus: presenceStatus,
                            cutoutColor: colors.surfaceElevated,
                            showRing: true,
                            decoration: profile.avatarDeco,
                            ignoreCosmeticsScope: true,
                          ),
                        ),
                      ),
                      if (onPickBanner != null)
                        Positioned(
                          right: 10,
                          top: 10,
                          child: _EditIcon(
                            label: 'Change banner image',
                            onPressed: onPickBanner,
                          ),
                        ),
                      if (onPickAvatar != null)
                        Positioned(
                          left: 68,
                          bottom: 10,
                          child: _EditIcon(
                            label: 'Change avatar image',
                            onPressed: onPickAvatar,
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      PikoNameplate(
                        value: profile.nameBanner,
                        ignoreCosmeticsScope: true,
                        scrimColor: colors.surfaceElevated,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 3,
                        ),
                        child: PikoStyledName(
                          text: profile.effectiveName,
                          nameStyle: profile.nameStyle,
                          fallbackColor: foreground,
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          ignoreCosmeticsScope: true,
                        ),
                      ),
                      Text(
                        profile.handle,
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      if (profile.pronouns?.isNotEmpty == true) ...<Widget>[
                        const SizedBox(height: 3),
                        Text(
                          profile.pronouns!,
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      PikoProfileBadgeStrip(profile: profile, compact: true),
                      if (profile.customStatus?.isNotEmpty == true) ...<Widget>[
                        const SizedBox(height: 9),
                        Text(
                          profile.customStatus!,
                          style: TextStyle(
                            color: colors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                      if (profile.bio.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 9),
                        Text(
                          profile.bio,
                          maxLines: 5,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 12,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (profile.profileEffect?.isNotEmpty == true)
              Positioned.fill(
                child: IgnorePointer(
                  child: Opacity(
                    opacity: 0.7,
                    child: PikoProfileEffect(value: profile.profileEffect),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _EditTarget extends StatelessWidget {
  const _EditTarget({
    required this.label,
    required this.onTap,
    required this.child,
  });

  final String label;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (onTap == null) return child;
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      child: ExcludeSemantics(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            mouseCursor: SystemMouseCursors.click,
            onTap: onTap,
            child: child,
          ),
        ),
      ),
    );
  }
}

class _EditIcon extends StatelessWidget {
  const _EditIcon({required this.label, required this.onPressed});

  final String label;

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return PikoIconButton(
      icon: LucideIcons.camera,
      tooltip: label,
      size: 28,
      iconSize: 14,
      onPressed: onPressed,
    );
  }
}
