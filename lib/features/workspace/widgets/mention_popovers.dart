import 'dart:math' as math;

import 'package:lucide_icons_flutter/lucide_icons.dart';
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
  return showPikoPopover<void>(
    context: context,
    barrierLabel: 'Dismiss channel info',
    builder: (dialogContext) {
      final localAnchor = pikoPopoverLocalPosition(dialogContext, anchor);
      final size = MediaQuery.of(dialogContext).size;
      const width = 276.0;
      final maxLeft = math.max(16.0, size.width - width - 16.0);
      final left = localAnchor.dx.clamp(16.0, maxLeft);
      final maxTop = math.max(48.0, size.height - 230.0);
      final top = localAnchor.dy.clamp(48.0, maxTop);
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
                  if (channel.topic != null &&
                      channel.topic!.isNotEmpty) ...<Widget>[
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
                  if (channel.isPrivate ||
                      channel.slowmode > 0 ||
                      channel.readOnly) ...<Widget>[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: <Widget>[
                        if (channel.isPrivate)
                          PikoBadgePill(
                            label: 'PRIVATE',
                            icon: LucideIcons.lock,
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
                    icon: LucideIcons.arrowRight,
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
  required List<
    ({String id, String name, String initials, String? avatarUrl, String? deco})
  >
  members,
  required Offset anchor,
  void Function(String userId, Offset pos)? onTapMember,
}) {
  return showPikoPopover<void>(
    context: context,
    barrierLabel: 'Dismiss role info',
    builder: (dialogContext) {
      final localAnchor = pikoPopoverLocalPosition(dialogContext, anchor);
      final size = MediaQuery.of(dialogContext).size;
      const width = 276.0;
      final maxLeft = math.max(16.0, size.width - width - 16.0);
      final left = localAnchor.dx.clamp(16.0, maxLeft);
      final maxTop = math.max(48.0, size.height - 280.0);
      final top = localAnchor.dy.clamp(48.0, maxTop);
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
                        mouseCursor: onTapMember == null
                            ? SystemMouseCursors.basic
                            : SystemMouseCursors.click,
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

/// Floating server preview opened by clicking a server tag in chat.
Future<void> showServerInfoPopover({
  required BuildContext context,
  required YapinServer? server,
  required String fallbackTag,
  required Offset anchor,
  required bool isJoined,
  required int onlineCount,
  required VoidCallback? onOpenServer,
  required VoidCallback? onJoinServer,
}) {
  return showPikoPopover<void>(
    context: context,
    barrierLabel: 'Dismiss server preview',
    builder: (dialogContext) {
      final localAnchor = pikoPopoverLocalPosition(dialogContext, anchor);
      final size = MediaQuery.of(dialogContext).size;
      final width = math.min(430.0, math.max(0.0, size.width - 32.0));
      const margin = 16.0;
      const gap = 10.0;
      final desiredHeight = math.min(240.0, math.max(0.0, size.height - 32));
      final sideTop = (localAnchor.dy - desiredHeight / 2)
          .clamp(margin, math.max(margin, size.height - desiredHeight - margin))
          .toDouble();
      final hasRoomOnRight =
          localAnchor.dx + gap + width <= size.width - margin;
      final hasRoomOnLeft = localAnchor.dx - gap - width >= margin;
      final fallback = pikoPopoverRect(
        anchor: Rect.fromLTWH(localAnchor.dx, localAnchor.dy, 1, 1),
        viewport: size,
        desired: Size(width, math.min(360.0, math.max(0.0, size.height - 32))),
        margin: margin,
        gap: gap,
      );
      final left = hasRoomOnRight
          ? localAnchor.dx + gap
          : hasRoomOnLeft
          ? localAnchor.dx - gap - width
          : fallback.left;
      final top = hasRoomOnRight || hasRoomOnLeft ? sideTop : fallback.top;
      final height = hasRoomOnRight || hasRoomOnLeft
          ? desiredHeight
          : fallback.height;
      final colors = dialogContext.pikoColors;
      final current = server;
      final iconUrl = current == null
          ? null
          : YapinMediaUrlBuilder.resolve('icons', current.iconPath);
      final created = current?.createdAt;
      final createdLabel = created == null
          ? null
          : 'Est. ${created.toLocal().year}';

      return Stack(
        children: <Widget>[
          Positioned(
            left: left,
            top: top,
            child: PikoPopoverSurface(
              width: width,
              padding: const EdgeInsets.all(18),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: math.max(0.0, height - 36),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      PikoServerIcon(
                        initials:
                            current?.initials ?? fallbackTag.toUpperCase(),
                        imageUrl: iconUrl,
                        size: 82,
                        borderRadius: 20,
                        fontSize: 24,
                        backgroundColor: colors.composerBg,
                        borderColor: colors.borderStrong,
                        borderWidth: 2,
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 7,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          Text(
                            current?.name ?? fallbackTag,
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (current?.isPartner == true)
                            PikoBadgePill(
                              label: 'PARTNER',
                              icon: LucideIcons.house,
                              backgroundColor: colors.composerBg,
                              foregroundColor: colors.textSecondary,
                              borderColor: colors.borderStrong,
                              compact: true,
                            ),
                          PikoServerTagBadge(tag: current?.tag ?? fallbackTag),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (current != null)
                        Text(
                          '● $onlineCount Online  ·  ${current.memberCount} Members${createdLabel == null ? '' : '\n$createdLabel'}',
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 14,
                            height: 1.5,
                          ),
                        ),
                      if (current != null &&
                          current.description.trim().isNotEmpty) ...<Widget>[
                        const SizedBox(height: 14),
                        Text(
                          current.description.trim(),
                          style: TextStyle(
                            color: colors.textSecondary,
                            fontSize: 14,
                            height: 1.45,
                          ),
                        ),
                      ],
                      if (current == null) ...<Widget>[
                        const SizedBox(height: 8),
                        Text(
                          'This server is invite only or no longer available.',
                          style: TextStyle(
                            color: colors.textSecondary,
                            fontSize: 14,
                          ),
                        ),
                      ],
                      if (current != null &&
                          ((isJoined && onOpenServer != null) ||
                              (!isJoined &&
                                  current.discoverable &&
                                  onJoinServer != null))) ...<Widget>[
                        const SizedBox(height: 16),
                        PikoButton(
                          label: isJoined ? 'Open server' : 'Join server',
                          icon: isJoined
                              ? LucideIcons.arrowRight
                              : LucideIcons.userRoundPlus,
                          expand: true,
                          onPressed: () {
                            Navigator.of(dialogContext).pop();
                            (isJoined ? onOpenServer : onJoinServer)?.call();
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}
