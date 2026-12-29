import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models/profile.dart';
import '../core/network/yapin_media_url.dart';
import 'piko_avatar.dart';
import 'piko_icon_button.dart';
import 'piko_media_image.dart';
import 'piko_nameplate.dart';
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

  String? _profileEffectUrl() {
    final effect = profile.profileEffect?.trim();
    if (effect == null || effect.isEmpty) return null;
    if (effect.startsWith('p:') && effect.length > 2) {
      return YapinMediaUrlBuilder.resolve('avatars', effect.substring(2));
    }
    if (const <String>{
      'staff',
      'advent',
      'starry-night',
      'embers',
    }.contains(effect)) {
      final file = effect == 'starry-night' || effect == 'embers'
          ? '$effect-tile.svg'
          : '$effect.svg';
      return YapinMediaUrlBuilder.resolve('avatars', '/premade/effects/$file');
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final accent = _parseHexColor(profile.accentColor) ?? colors.accent;
    final second =
        _parseHexColor(profile.accentColor2) ??
        Color.lerp(accent, Colors.black, 0.42)!;
    final bannerUrl = YapinMediaUrlBuilder.resolve(
      'banners',
      profile.bannerPath,
    );
    final effectUrl = _profileEffectUrl();

    return Container(
      width: 276,
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(PikoRadii.lg),
        border: Border.all(color: colors.borderStrong),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: <Widget>[
          if (effectUrl != null)
            Positioned.fill(
              child: IgnorePointer(
                child: PikoMediaImage(
                  url: effectUrl,
                  fit: BoxFit.cover,
                  cacheWidth: 552,
                  errorWidget: const SizedBox.shrink(),
                ),
              ),
            ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                height: 118,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    Positioned.fill(
                      child: _EditTarget(
                        label: 'Change profile banner',
                        onTap: onPickBanner,
                        child: bannerImageProvider != null
                            ? Image(
                                image: ResizeImage.resizeIfNeeded(
                                  552,
                                  null,
                                  bannerImageProvider!,
                                ),
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    const SizedBox.shrink(),
                              )
                            : bannerUrl != null
                            ? PikoMediaImage(
                                url: bannerUrl,
                                fit: BoxFit.cover,
                                cacheWidth: 552,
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
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: _EditIcon(onPressed: onPickBanner),
                    ),
                    Positioned(
                      left: 88,
                      bottom: 10,
                      child: _EditIcon(onPressed: onPickAvatar),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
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
                        fallbackColor: colors.textPrimary,
                        fontSize: 17,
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
        ],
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
    return Semantics(
      button: onTap != null,
      label: label,
      onTap: onTap,
      child: MouseRegion(
        cursor: onTap == null
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        child: ExcludeSemantics(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: child,
          ),
        ),
      ),
    );
  }
}

class _EditIcon extends StatelessWidget {
  const _EditIcon({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return PikoIconButton(
      icon: LucideIcons.camera,
      tooltip: 'Edit image',
      size: 28,
      iconSize: 14,
      onPressed: onPressed,
    );
  }
}
