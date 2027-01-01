import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/models/server.dart';
import '../../../ui/piko_ui.dart';

/// Shared server actions for the channel header and the server rail.
List<PikoMenuEntry> serverMenuActions({
  required YapinServer server,
  required bool isOwner,
  required bool isMuted,
  required String notificationLevel,
  required bool quietEveryone,
  required bool quietRoles,
  required DateTime? mutedUntil,
  required bool canSuppressMentions,
  required bool canInvite,
  required bool canOpenSettings,
  required bool eventsEnabled,
  required bool canChangeNickname,
  required VoidCallback onInvite,
  required VoidCallback onMarkRead,
  required VoidCallback onToggleMute,
  required ValueChanged<String?> onSetNotificationLevel,
  required ValueChanged<bool> onSetQuietEveryone,
  required ValueChanged<bool> onSetQuietRoles,
  required ValueChanged<int?> onSetMuteDuration,
  required VoidCallback onOpenSettings,
  required VoidCallback onEditProfile,
  required VoidCallback onEvents,
  required VoidCallback onChangeNickname,
  required VoidCallback onLeave,
}) {
  return <PikoMenuEntry>[
    if (canInvite)
      PikoMenuEntry(
        label: 'Invite people',
        icon: LucideIcons.userPlus,
        onTap: onInvite,
      ),
    if (canOpenSettings)
      PikoMenuEntry(
        label: 'Server settings',
        icon: LucideIcons.settings,
        onTap: onOpenSettings,
      ),
    PikoMenuEntry(
      label: 'Edit server profile',
      icon: LucideIcons.userRoundPen,
      onTap: onEditProfile,
    ),
    if (eventsEnabled)
      PikoMenuEntry(
        label: 'Events',
        icon: LucideIcons.calendarDays,
        onTap: onEvents,
      ),
    if (canChangeNickname)
      PikoMenuEntry(
        label: 'Change nickname',
        icon: LucideIcons.pencil,
        onTap: onChangeNickname,
      ),
    PikoMenuEntry(
      label: 'Mark as read',
      icon: LucideIcons.listChecks,
      onTap: onMarkRead,
    ),
    PikoMenuEntry(
      label: 'Notifications',
      icon: LucideIcons.bell,
      hasSubmenu: true,
      submenuEntries: <PikoMenuEntry>[
        PikoMenuEntry(label: 'Notifications for ${server.name}'),
        const PikoMenuEntry.divider(),
        PikoMenuEntry(
          label: 'All messages',
          description: 'Ping me for every message',
          checked: notificationLevel == 'all',
          onTap: () => onSetNotificationLevel('all'),
        ),
        PikoMenuEntry(
          label: 'Only @mentions',
          description: 'Pings for @you, your roles and replies',
          checked: notificationLevel == 'mentions',
          onTap: () => onSetNotificationLevel('mentions'),
        ),
        PikoMenuEntry(
          label: 'Nothing',
          description: 'No pings. A direct @you still shows a badge',
          checked: notificationLevel == 'none',
          onTap: () => onSetNotificationLevel('none'),
        ),
        if (canSuppressMentions) ...<PikoMenuEntry>[
          const PikoMenuEntry.divider(),
          PikoMenuEntry(
            label: 'Suppress @everyone and @here',
            description: 'No badge or ping for them here',
            checked: quietEveryone,
            onTap: () => onSetQuietEveryone(!quietEveryone),
          ),
          PikoMenuEntry(
            label: 'Suppress role @mentions',
            description: 'Pings for your roles stay quiet here',
            checked: quietRoles,
            onTap: () => onSetQuietRoles(!quietRoles),
          ),
        ],
        const PikoMenuEntry.divider(),
        PikoMenuEntry(
          label: isMuted ? 'Muted server' : 'Mute server',
          description: isMuted
              ? (mutedUntil == null
                    ? 'Until you turn it back on'
                    : 'Until ${mutedUntil.toLocal()}')
              : null,
        ),
        if (isMuted)
          PikoMenuEntry(
            label: 'Unmute server',
            icon: LucideIcons.bellRing,
            onTap: () => onSetMuteDuration(0),
          )
        else ...<PikoMenuEntry>[
          PikoMenuEntry(
            label: 'For 15 minutes',
            onTap: () => onSetMuteDuration(15),
          ),
          PikoMenuEntry(
            label: 'For 1 hour',
            onTap: () => onSetMuteDuration(60),
          ),
          PikoMenuEntry(
            label: 'For 3 hours',
            onTap: () => onSetMuteDuration(180),
          ),
          PikoMenuEntry(
            label: 'For 8 hours',
            onTap: () => onSetMuteDuration(480),
          ),
          PikoMenuEntry(
            label: 'For 24 hours',
            onTap: () => onSetMuteDuration(1440),
          ),
          PikoMenuEntry(
            label: 'Until I turn it back on',
            onTap: () => onSetMuteDuration(null),
          ),
        ],
      ],
    ),
    PikoMenuEntry(
      label: 'Copy server ID',
      icon: LucideIcons.badge,
      onTap: () => Clipboard.setData(ClipboardData(text: server.id)),
    ),
    if (!isOwner) ...<PikoMenuEntry>[
      const PikoMenuEntry.divider(),
      PikoMenuEntry(
        label: 'Leave server',
        icon: LucideIcons.logOut,
        isDanger: true,
        onTap: onLeave,
      ),
    ],
  ];
}
