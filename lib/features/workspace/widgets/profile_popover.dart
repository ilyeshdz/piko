import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/profile.dart';
import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../ui/piko_ui.dart';
import 'message_formatters.dart';

const List<String> _monthsShort = <String>[
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String formatMemberSince(DateTime? date) {
  if (date == null) return 'Unknown';
  final local = date.toLocal();
  return '${_monthsShort[local.month - 1]} ${local.day}, ${local.year}';
}

/// Shows the bottom-left self profile card (Screenshot 3).
Future<void> showSelfProfilePopover({
  required BuildContext context,
  required YapinProfile profile,
  required String presenceStatus,
  required ValueChanged<String> onChangePresence,
  required VoidCallback onEditProfile,
  required VoidCallback onSignOut,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss profile',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 110),
    pageBuilder: (dialogContext, _, _) {
      return Stack(
        children: <Widget>[
          Positioned(
            left: 12,
            bottom: 62,
            child: SelfProfilePopover(
              profile: profile,
              presenceStatus: presenceStatus,
              onChangePresence: onChangePresence,
              onEditProfile: () {
                Navigator.of(dialogContext).pop();
                onEditProfile();
              },
              onSignOut: () {
                Navigator.of(dialogContext).pop();
                onSignOut();
              },
              onCopyId: () async {
                await Clipboard.setData(ClipboardData(text: profile.id));
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
              },
            ),
          ),
        ],
      );
    },
  );
}

class SelfProfilePopover extends StatefulWidget {
  const SelfProfilePopover({
    super.key,
    required this.profile,
    required this.presenceStatus,
    required this.onChangePresence,
    required this.onEditProfile,
    required this.onSignOut,
    required this.onCopyId,
  });

  final YapinProfile profile;
  final String presenceStatus;
  final ValueChanged<String> onChangePresence;
  final VoidCallback onEditProfile;
  final VoidCallback onSignOut;
  final VoidCallback onCopyId;

  @override
  State<SelfProfilePopover> createState() => _SelfProfilePopoverState();
}

class _SelfProfilePopoverState extends State<SelfProfilePopover> {
  bool _pickingStatus = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final profile = widget.profile;
    final bannerTint = parseHexColor(profile.accentColor) ?? colors.accent;
    final avatarUrl =
        YapinMediaUrlBuilder.resolve('avatars', profile.avatarPath);

    return PikoPopoverSurface(
      width: 300,
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(PikoRadii.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Banner + overlapping avatar
            SizedBox(
              height: 112,
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  Container(
                    height: 82,
                    width: double.infinity,
                    color: bannerTint,
                  ),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: PikoIconButton(
                      icon: Icons.edit_outlined,
                      tooltip: 'Edit profile',
                      color: Colors.white,
                      size: 28,
                      iconSize: 15,
                      onPressed: widget.onEditProfile,
                    ),
                  ),
                  Positioned(
                    left: 14,
                    bottom: 0,
                    child: PikoAvatar(
                      initials: profile.initials,
                      imageUrl: avatarUrl,
                      radius: 32,
                      tint: bannerTint,
                      presenceStatus: widget.presenceStatus,
                      cutoutColor: colors.surfaceElevated,
                      showRing: true,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    profile.effectiveName,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    profile.handle,
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                  if (profile.pronouns != null &&
                      profile.pronouns!.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      profile.pronouns!,
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  if (profile.customStatus != null &&
                      profile.customStatus!.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 8),
                    Text(
                      profile.customStatus!,
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                  if (profile.bio.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 8),
                    Text(
                      profile.bio,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 12.5,
                        height: 1.38,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      color: colors.chatBg,
                      borderRadius: BorderRadius.circular(PikoRadii.md),
                      border: Border.all(color: colors.border),
                    ),
                    padding: const EdgeInsets.all(4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        PikoMenuList(
                          entries: <PikoMenuEntry>[
                            PikoMenuEntry(
                              label: colors.presenceLabel(widget.presenceStatus),
                              hasSubmenu: true,
                              leadingWidget: Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: colors
                                      .presenceColor(widget.presenceStatus),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              onTap: () => setState(
                                () => _pickingStatus = !_pickingStatus,
                              ),
                            ),
                            if (_pickingStatus) ...<PikoMenuEntry>[
                              for (final st in const <String>[
                                'online',
                                'idle',
                                'dnd',
                                'invisible',
                              ])
                                PikoMenuEntry(
                                  label: colors.presenceLabel(st),
                                  leadingWidget: Container(
                                    width: 8,
                                    height: 8,
                                    margin: const EdgeInsets.only(left: 8),
                                    decoration: BoxDecoration(
                                      color: colors.presenceColor(st),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  onTap: () {
                                    widget.onChangePresence(st);
                                    setState(() => _pickingStatus = false);
                                  },
                                ),
                            ],
                            const PikoMenuEntry.divider(),
                            PikoMenuEntry(
                              label: 'Switch account / Sign out',
                              leadingWidget: Icon(
                                Icons.switch_account_outlined,
                                size: 16,
                                color: colors.textSecondary,
                              ),
                              onTap: widget.onSignOut,
                            ),
                            PikoMenuEntry(
                              label: 'Copy user ID',
                              leadingWidget: Icon(
                                Icons.badge_outlined,
                                size: 16,
                                color: colors.textSecondary,
                              ),
                              onTap: widget.onCopyId,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  PikoButton(
                    label: 'Edit profile',
                    icon: Icons.edit_outlined,
                    expand: true,
                    onPressed: widget.onEditProfile,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows a member profile card popover when clicking a user in chat or the
/// member list (Screenshot 5).
Future<void> showMemberProfilePopover({
  required BuildContext context,
  required YapinProfile profile,
  required String? presenceStatus,
  required List<YapinRole> roles,
  required bool isSelf,
  required VoidCallback onMessage,
  Offset? anchor,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss member profile',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 110),
    pageBuilder: (dialogContext, _, _) {
      final size = MediaQuery.of(dialogContext).size;
      const width = 312.0;
      final left = anchor != null
          ? (anchor.dx - width - 16).clamp(16.0, size.width - width - 16.0)
          : (size.width - width - 252.0).clamp(16.0, size.width - width - 16.0);
      final top = anchor != null
          ? anchor.dy.clamp(44.0, size.height - 420.0)
          : 72.0;

      return Stack(
        children: <Widget>[
          Positioned(
            left: left,
            top: top,
            child: MemberProfilePopover(
              profile: profile,
              presenceStatus: presenceStatus,
              roles: roles,
              isSelf: isSelf,
              onMessage: () {
                Navigator.of(dialogContext).pop();
                onMessage();
              },
            ),
          ),
        ],
      );
    },
  );
}

class MemberProfilePopover extends StatelessWidget {
  const MemberProfilePopover({
    super.key,
    required this.profile,
    required this.presenceStatus,
    required this.roles,
    required this.isSelf,
    required this.onMessage,
  });

  final YapinProfile profile;
  final String? presenceStatus;
  final List<YapinRole> roles;
  final bool isSelf;
  final VoidCallback onMessage;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final bannerTint = parseHexColor(profile.accentColor) ?? colors.accent;
    final avatarUrl =
        YapinMediaUrlBuilder.resolve('avatars', profile.avatarPath);
    final isBot = profile.badges.contains('bot');

    return PikoPopoverSurface(
      width: 312,
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(PikoRadii.lg),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(PikoRadii.lg),
            border: Border.all(color: bannerTint.withValues(alpha: 0.45)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                height: 112,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    Container(
                      height: 82,
                      width: double.infinity,
                      color: bannerTint,
                    ),
                    Positioned(
                      left: 14,
                      bottom: 0,
                      child: PikoAvatar(
                        initials: profile.initials,
                        imageUrl: avatarUrl,
                        radius: 32,
                        tint: bannerTint,
                        presenceStatus: presenceStatus ?? 'off',
                        cutoutColor: colors.surfaceElevated,
                        showRing: true,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            profile.effectiveName,
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isBot) ...<Widget>[
                          const SizedBox(width: 7),
                          const PikoBotBadge(),
                        ],
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      profile.handle,
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                    if (profile.customStatus != null &&
                        profile.customStatus!.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 8),
                      Text(
                        profile.customStatus!,
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                    if (profile.bio.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 10),
                      Text(
                        profile.bio,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 12.5,
                          height: 1.4,
                        ),
                      ),
                    ],
                    if (profile.createdAt != null) ...<Widget>[
                      const SizedBox(height: 12),
                      Text(
                        'Member since',
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        formatMemberSince(profile.createdAt),
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                    if (roles.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 12),
                      Text(
                        'Roles',
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: <Widget>[
                          for (final role in roles)
                            PikoRolePill(
                              name: role.name,
                              color: parseHexColor(role.color),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),
                    PikoButton(
                      label: isSelf ? 'Edit profile' : 'Message',
                      icon: isSelf
                          ? Icons.edit_outlined
                          : Icons.chat_bubble_rounded,
                      expand: true,
                      onPressed: onMessage,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
