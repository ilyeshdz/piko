import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/models/server.dart';
import '../../../ui/piko_ui.dart';

/// Shared server actions for the channel header and the server rail.
List<PikoMenuEntry> serverMenuActions({
  required YapinServer server,
  required bool isOwner,
  required bool isMuted,
  required bool canInvite,
  required bool canOpenSettings,
  required bool eventsEnabled,
  required bool canChangeNickname,
  required VoidCallback onInvite,
  required VoidCallback onMarkRead,
  required VoidCallback onToggleMute,
  required VoidCallback onOpenSettings,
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
      label: isMuted ? 'Unmute server' : 'Mute server',
      icon: isMuted ? LucideIcons.bellRing : LucideIcons.bellOff,
      onTap: onToggleMute,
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
