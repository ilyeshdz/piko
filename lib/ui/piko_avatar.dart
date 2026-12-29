import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Circular desktop avatar with initials fallback, optional network image,
/// thick card cutout ring, and presence dot.
class PikoAvatar extends StatelessWidget {
  const PikoAvatar({
    super.key,
    required this.initials,
    this.imageUrl,
    this.radius = 16,
    this.tint,
    this.presenceStatus,
    this.cutoutColor,
    this.showRing = false,
  });

  final String initials;
  final String? imageUrl;
  final double radius;
  final Color? tint;
  final String? presenceStatus;
  final Color? cutoutColor;
  final bool showRing;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final accent = tint ?? colors.accent;
    final ring = cutoutColor ?? colors.sidebarBg;
    final outerSize = radius * 2 + (showRing ? 8 : 0);
    final dotSize = (radius * 0.62).clamp(8.0, 18.0);

    final avatar = CircleAvatar(
      radius: radius,
      backgroundColor: accent.withValues(alpha: 0.24),
      backgroundImage: imageUrl != null ? NetworkImage(imageUrl!) : null,
      child: imageUrl == null
          ? Text(
              initials,
              style: TextStyle(
                color: accent,
                fontSize: radius * 0.72,
                fontWeight: FontWeight.w700,
              ),
            )
          : null,
    );

    return SizedBox(
      width: outerSize,
      height: outerSize,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: <Widget>[
          if (showRing)
            Container(
              width: outerSize,
              height: outerSize,
              decoration: BoxDecoration(
                color: ring,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: avatar,
            )
          else
            avatar,
          if (presenceStatus != null)
            Positioned(
              right: showRing ? 1 : -1,
              bottom: showRing ? 1 : -1,
              child: Container(
                width: dotSize,
                height: dotSize,
                decoration: BoxDecoration(
                  color: colors.presenceColor(presenceStatus),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: ring,
                    width: dotSize >= 14 ? 3 : 2,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
