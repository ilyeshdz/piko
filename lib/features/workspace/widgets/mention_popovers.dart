import 'package:material_ui/material_ui.dart';

import '../../../core/models/channel.dart';
import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../ui/piko_ui.dart';
import 'message_formatters.dart';

/// Floating popover shown when clicking a `#channel` mention pill.
Future<void> showChannelInfoPopover({
  required BuildContext context,
  required YapinChannel channel,
  required bool isRules,
  required Offset anchor,
  required VoidCallback onJumpToChannel,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss channel info',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 110),
    pageBuilder: (dialogContext, _, _) {
      final size = MediaQuery.of(dialogContext).size;
      const width = 276.0;
      final left = anchor.dx.clamp(16.0, size.width - width - 16.0);
      final top = anchor.dy.clamp(48.0, (size.height - 230.0).clamp(48.0, size.height));
      final colors = dialogContext.pikoColors;

      return Stack(
        children: <Widget>[
          Positioned(
            left: left,
            top: top,
            child: PikoPopoverSurface(
              width: width,
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      PikoChannelIcon(
                        channel: channel,
                        isRules: isRules,
                        size: 18,
                        color: colors.textSecondary,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          channel.name ?? channel.kind,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      PikoBadgePill(
                        label: channel.kind.toUpperCase(),
                        backgroundColor: colors.composerBg,
                        foregroundColor: colors.textMuted,
                        borderColor: colors.borderStrong,
                        compact: true,
                      ),
                    ],
                  ),
                  if (channel.topic != null && channel.topic!.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 8),
                    Text(
                      channel.topic!,
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 12.5,
                        height: 1.38,
                      ),
                    ),
                  ],
                  if (channel.isPrivate || channel.slowmode > 0 || channel.readOnly) ...<Widget>[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: <Widget>[
                        if (channel.isPrivate)
                          PikoBadgePill(
                            label: 'PRIVATE',
                            icon: Icons.lock_outline_rounded,
                            backgroundColor: colors.composerBg,
                            foregroundColor: colors.textSecondary,
                            borderColor: colors.border,
                            compact: true,
                          ),
                        if (channel.readOnly)
                          PikoBadgePill(
                            label: 'READ-ONLY',
                            backgroundColor: colors.composerBg,
                            foregroundColor: colors.textSecondary,
                            borderColor: colors.border,
                            compact: true,
                          ),
                        if (channel.slowmode > 0)
                          PikoBadgePill(
                            label: 'SLOWMODE ${channel.slowmode}S',
                            backgroundColor: colors.composerBg,
                            foregroundColor: colors.textSecondary,
                            borderColor: colors.border,
                            compact: true,
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  PikoButton(
                    label: 'Jump to channel',
                    icon: Icons.arrow_forward_rounded,
                    size: PikoButtonSize.sm,
                    expand: true,
                    onPressed: () {
                      Navigator.of(dialogContext).pop();
                      onJumpToChannel();
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// Floating popover shown when clicking an `@role` mention pill.
Future<void> showRoleInfoPopover({
  required BuildContext context,
  required YapinRole role,
  required List<({String id, String name, String initials, String? avatarUrl, String? deco})>
      members,
  required Offset anchor,
  void Function(String userId, Offset pos)? onTapMember,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss role info',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 110),
    pageBuilder: (dialogContext, _, _) {
      final size = MediaQuery.of(dialogContext).size;
      const width = 276.0;
      final left = anchor.dx.clamp(16.0, size.width - width - 16.0);
      final top = anchor.dy.clamp(48.0, (size.height - 280.0).clamp(48.0, size.height));
      final colors = dialogContext.pikoColors;
      final roleColor = parseHexColor(role.color) ?? colors.accent;

      return Stack(
        children: <Widget>[
          Positioned(
            left: left,
            top: top,
            child: PikoPopoverSurface(
              width: width,
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      PikoRolePill(name: role.name, color: roleColor),
                      const Spacer(),
                      PikoBadgePill(
                        label: '${members.length} MEMBERS',
                        backgroundColor: colors.composerBg,
                        foregroundColor: colors.textMuted,
                        borderColor: colors.borderStrong,
                        compact: true,
                      ),
                    ],
                  ),
                  if (members.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 10),
                    for (final m in members.take(5))
                      InkWell(
                        borderRadius: BorderRadius.circular(PikoRadii.sm),
                        onTap: onTapMember == null
                            ? null
                            : () {
                                Navigator.of(dialogContext).pop();
                                onTapMember(m.id, anchor);
                              },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: <Widget>[
                              PikoAvatar(
                                initials: m.initials,
                                imageUrl: m.avatarUrl != null
                                    ? YapinMediaUrlBuilder.resolve(
                                        'avatars',
                                        m.avatarUrl,
                                      )
                                    : null,
                                radius: 12,
                                decoration: m.deco,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  m.name,
                                  style: TextStyle(
                                    color: colors.textPrimary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ] else ...<Widget>[
                    const SizedBox(height: 8),
                    Text(
                      'No loaded members have this role.',
                      style: TextStyle(color: colors.textMuted, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}
