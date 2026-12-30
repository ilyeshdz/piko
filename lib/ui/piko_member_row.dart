import 'package:material_ui/material_ui.dart';

import '../core/models/profile.dart';
import 'piko_avatar.dart';
import 'piko_badge.dart';
import 'piko_cosmetics_scope.dart';
import 'piko_nameplate.dart';
import 'piko_styled_name.dart';
import 'tokens.dart';

/// Member list content shared with the profile editor's nameplate previews.
class PikoMemberRow extends StatelessWidget {
  const PikoMemberRow({
    super.key,
    required this.name,
    required this.initials,
    this.avatarUrl,
    this.avatarImage,
    this.status,
    this.decoration,
    this.nameStyle,
    this.nameBanner,
    this.roleColor,
    this.avatarColor,
    this.isBot = false,
    this.hovered = false,
    this.dimmed = false,
    this.ignoreCosmeticsScope = false,
    this.subtitle,
  });

  final String name;
  final String initials;
  final String? avatarUrl;
  final ImageProvider? avatarImage;
  final String? status;
  final String? decoration;
  final YapinNameStyle? nameStyle;
  final String? nameBanner;
  final Color? roleColor;
  final Color? avatarColor;
  final bool isBot;
  final bool hovered;

  /// Dims the foreground content (avatar, name, subtitle) without an
  /// intermediate `Opacity` render layer over the whole row.
  final bool dimmed;
  final bool ignoreCosmeticsScope;
  final Widget? subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final contentOpacity = dimmed ? 0.52 : 1.0;
    final value = nameBanner?.trim().toLowerCase() ?? '';
    final hasPlate =
        (ignoreCosmeticsScope ||
            PikoCosmeticsScope.of(context).effectiveNameplates) &&
        value.isNotEmpty &&
        value != 'none';
    final rowBg = hovered && !hasPlate ? colors.hoverBg : colors.sidebarBg;
    return PikoNameplate(
      value: nameBanner,
      minHeight: 42,
      padding: EdgeInsets.zero,
      borderRadius: PikoRadii.md,
      scrimColor: colors.sidebarBg,
      ignoreCosmeticsScope: ignoreCosmeticsScope,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        decoration: BoxDecoration(
          color: hovered && !hasPlate ? rowBg : Colors.transparent,
          borderRadius: BorderRadius.circular(PikoRadii.md),
        ),
        child: Row(
          children: [
            PikoAvatar(
              initials: initials,
              imageUrl: avatarUrl,
              imageProvider: avatarImage,
              radius: 15,
              tint: avatarColor,
              decoration: decoration,
              presenceStatus: status ?? 'off',
              cutoutColor: rowBg,
              ignoreCosmeticsScope: ignoreCosmeticsScope,
              opacity: contentOpacity,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: PikoStyledName(
                            text: name,
                            nameStyle: nameStyle,
                            fallbackColor: roleColor ?? colors.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            ignoreCosmeticsScope: ignoreCosmeticsScope,
                            opacity: contentOpacity,
                          ),
                        ),
                      ),
                      if (isBot) ...[
                        const SizedBox(width: 5),
                        const PikoBotBadge(),
                      ],
                    ],
                  ),
                  ?subtitle,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
