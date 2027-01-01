import 'package:flutter/foundation.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/channel.dart';
import '../../../core/models/profile.dart';
import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../core/utils/text_initials.dart';
import '../../../ui/piko_ui.dart';
import '../widgets/message_formatters.dart';
import '../workspace_state.dart';
import 'server_menu_actions.dart';
import 'server_nickname_dialog.dart';
import 'server_events_dialog.dart';
import 'server_settings_dialog.dart';
import 'server_member_profile_dialog.dart';
import 'server_folder_dialog.dart';

class ServerRail extends StatelessWidget {
  const ServerRail({
    super.key,
    required this.servers,
    required this.folders,
    required this.openFolderIds,
    required this.mutedServerIds,
    required this.currentUserId,
    required this.navSection,
    required this.activeServerId,
    required this.unreadForServer,
    required this.unreadForDms,
    required this.favoriteCount,
    required this.isDemo,
    required this.onSelectDms,
    required this.onSelectFavorites,
    required this.onSelectDiscover,
    required this.onCreateServer,
    required this.onSelectServer,
    required this.onToggleFolder,
    required this.onUpdateFolder,
    required this.onMarkServerRead,
    required this.onJumpToUnread,
    required this.onInvitePeople,
    required this.onToggleMuteServer,
    required this.onAddToFolder,
    required this.onRemoveFromFolder,
    required this.onMoveServer,
    required this.onResetServerOrder,
    required this.onLeaveServer,
    required this.onMoveFolder,
    this.dmChannels = const <YapinChannel>[],
    this.profiles = const <String, YapinProfile>{},
    this.unreadByChannel = const <String, int>{},
    this.notificationCountForServer,
    this.mutedChannelIds = const <String>{},
    this.activeChannelId,
    this.onSelectDmChannel,
    this.developerMode = false,
    this.canInviteServer,
    this.canOpenServerSettings,
    this.eventsEnabledForServer,
    this.canChangeServerNickname,
    this.serverNotificationLevels = const <String, String>{},
    this.serverQuietEveryoneIds = const <String>{},
    this.serverQuietRoleIds = const <String>{},
    this.serverMuteUntil = const <String, DateTime>{},
    this.onSetServerNotificationLevel,
    this.onSetServerNotificationSuppression,
    this.onSetServerMuteDuration,
    this.canSuppressMentionsForServer,
  });

  final List<YapinServer> servers;
  final List<YapinServerFolder> folders;
  final Set<String> openFolderIds;
  final Set<String> mutedServerIds;
  final String currentUserId;
  final WorkspaceNavSection navSection;
  final String? activeServerId;
  final int Function(String serverId) unreadForServer;
  final int Function(String serverId)? notificationCountForServer;
  final int unreadForDms;
  final int favoriteCount;
  final bool isDemo;
  final List<YapinChannel> dmChannels;
  final Map<String, YapinProfile> profiles;
  final Map<String, int> unreadByChannel;
  final Set<String> mutedChannelIds;
  final String? activeChannelId;
  final ValueChanged<String>? onSelectDmChannel;
  final bool developerMode;
  final bool Function(String serverId)? canInviteServer;
  final bool Function(String serverId)? canOpenServerSettings;
  final bool Function(String serverId)? eventsEnabledForServer;
  final bool Function(String serverId)? canChangeServerNickname;
  final Map<String, String> serverNotificationLevels;
  final Set<String> serverQuietEveryoneIds;
  final Set<String> serverQuietRoleIds;
  final Map<String, DateTime> serverMuteUntil;
  final void Function(String serverId, String? level)?
  onSetServerNotificationLevel;
  final void Function(
    String serverId, {
    required bool everyone,
    required bool roles,
  })?
  onSetServerNotificationSuppression;
  final void Function(String serverId, int? minutes)? onSetServerMuteDuration;
  final bool Function(String serverId)? canSuppressMentionsForServer;
  final VoidCallback onSelectDms;
  final VoidCallback onSelectFavorites;
  final VoidCallback onSelectDiscover;
  final VoidCallback onCreateServer;
  final ValueChanged<String> onSelectServer;
  final ValueChanged<String> onToggleFolder;
  final Future<String?> Function(YapinServerFolder) onUpdateFolder;
  final ValueChanged<String> onMarkServerRead;
  final ValueChanged<String> onJumpToUnread;
  final ValueChanged<String> onInvitePeople;
  final ValueChanged<String> onToggleMuteServer;
  final void Function(
    String serverId, {
    String? folderId,
    String? newFolderName,
  })
  onAddToFolder;
  final ValueChanged<String> onRemoveFromFolder;
  final void Function(
    String serverId, {
    String? targetServerId,
    String? targetFolderId,
    required bool insertAfter,
    required bool createGroup,
  })
  onMoveServer;
  final VoidCallback onResetServerOrder;
  final Future<void> Function(String serverId) onLeaveServer;
  final void Function(
    String folderId, {
    String? targetServerId,
    String? targetFolderId,
    required bool insertAfter,
  })
  onMoveFolder;

  int _notificationsForServer(String serverId) =>
      notificationCountForServer?.call(serverId) ?? unreadForServer(serverId);

  bool get _useImmediateDrag =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux;

  Widget _dragServer(String serverId, Widget child) {
    final feedback = SizedBox(
      width: 50,
      height: 50,
      child: Transform.scale(scale: 1.04, child: child),
    );
    if (_useImmediateDrag) {
      return Draggable<_RailDragPayload>(
        key: ValueKey<String>('drag-server:$serverId'),
        data: _RailDragPayload.server(serverId),
        maxSimultaneousDrags: 1,
        feedback: feedback,
        childWhenDragging: Opacity(opacity: 0.3, child: child),
        child: child,
      );
    }
    return LongPressDraggable<_RailDragPayload>(
      key: ValueKey<String>('drag-server:$serverId'),
      data: _RailDragPayload.server(serverId),
      maxSimultaneousDrags: 1,
      feedback: feedback,
      childWhenDragging: Opacity(opacity: 0.3, child: child),
      child: child,
    );
  }

  Widget _dragFolder(String folderId, Widget child) {
    final feedback = SizedBox(
      width: 52,
      height: 52,
      child: Transform.scale(scale: 1.04, child: child),
    );
    if (_useImmediateDrag) {
      return Draggable<_RailDragPayload>(
        key: ValueKey<String>('drag-folder:$folderId'),
        data: _RailDragPayload.folder(folderId),
        maxSimultaneousDrags: 1,
        feedback: feedback,
        childWhenDragging: Opacity(opacity: 0.3, child: child),
        child: child,
      );
    }
    return LongPressDraggable<_RailDragPayload>(
      key: ValueKey<String>('drag-folder:$folderId'),
      data: _RailDragPayload.folder(folderId),
      maxSimultaneousDrags: 1,
      feedback: feedback,
      childWhenDragging: Opacity(opacity: 0.3, child: child),
      child: child,
    );
  }

  Widget _dropTargetFrame(BuildContext context, Widget child, bool active) {
    final colors = context.pikoColors;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 100),
      decoration: BoxDecoration(
        color: active ? colors.accent.withValues(alpha: 0.12) : null,
        borderRadius: BorderRadius.circular(PikoRadii.md),
      ),
      child: child,
    );
  }

  Widget _dropOnFolder(YapinServerFolder folder, Widget child) {
    return DragTarget<_RailDragPayload>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (details) {
        final payload = details.data;
        if (payload.folderId case final folderId?) {
          onMoveFolder(folderId, targetFolderId: folder.id, insertAfter: true);
        } else if (payload.serverId case final serverId?) {
          onMoveServer(
            serverId,
            targetFolderId: folder.id,
            insertAfter: true,
            createGroup: false,
          );
        }
      },
      builder: (context, candidates, rejected) =>
          _dropTargetFrame(context, child, candidates.isNotEmpty),
    );
  }

  Widget _dropOnRail(Widget child) {
    return DragTarget<_RailDragPayload>(
      onWillAcceptWithDetails: (details) =>
          details.data.folderId != null ||
          folders.any(
            (folder) => folder.serverIds.contains(details.data.serverId),
          ),
      onAcceptWithDetails: (details) {
        final payload = details.data;
        if (payload.folderId case final folderId?) {
          onMoveFolder(folderId, insertAfter: true);
        } else if (payload.serverId case final serverId?) {
          onMoveServer(serverId, insertAfter: true, createGroup: false);
        }
      },
      builder: (context, candidates, rejected) => child,
    );
  }

  void _openServerMenu(BuildContext context, YapinServer server, Offset pos) {
    final isMuted = mutedServerIds.contains(server.id);
    final isOwner = server.ownerId == currentUserId;
    final inFolder = folders.any((f) => f.serverIds.contains(server.id));

    final folderChoices = <PikoMenuEntry>[
      for (final f in folders)
        PikoMenuEntry(
          label: 'Move to ${f.name ?? 'Folder'}',
          icon: LucideIcons.folder,
          onTap: () => onAddToFolder(server.id, folderId: f.id),
        ),
      PikoMenuEntry(
        label: 'New folder',
        icon: LucideIcons.folderPlus,
        onTap: () => onAddToFolder(
          server.id,
          newFolderName: '${server.initials} Folder',
        ),
      ),
      if (inFolder)
        PikoMenuEntry(
          label: 'Remove from folder',
          icon: LucideIcons.folderX,
          onTap: () => onRemoveFromFolder(server.id),
        ),
      const PikoMenuEntry.divider(),
      PikoMenuEntry(
        label: 'Reset server order',
        icon: LucideIcons.rotateCw,
        onTap: onResetServerOrder,
      ),
    ];

    showPikoPopoverMenu(
      context: context,
      position: pos,
      width: 224,
      entries: <PikoMenuEntry>[
        ...serverMenuActions(
          server: server,
          isOwner: isOwner,
          isMuted: isMuted,
          notificationLevel: serverNotificationLevels[server.id] ?? 'mentions',
          quietEveryone: serverQuietEveryoneIds.contains(server.id),
          quietRoles: serverQuietRoleIds.contains(server.id),
          mutedUntil: serverMuteUntil[server.id],
          canSuppressMentions:
              canSuppressMentionsForServer?.call(server.id) ?? false,
          canInvite: canInviteServer?.call(server.id) ?? false,
          canOpenSettings: canOpenServerSettings?.call(server.id) ?? false,
          eventsEnabled: eventsEnabledForServer?.call(server.id) ?? false,
          onEvents: () => ServerEventsDialog.show(context, server),
          canChangeNickname: canChangeServerNickname?.call(server.id) ?? false,
          onChangeNickname: () => ServerNicknameDialog.show(context, server),
          onInvite: () => onInvitePeople(server.id),
          onMarkRead: () => onMarkServerRead(server.id),
          onToggleMute: () => onToggleMuteServer(server.id),
          onSetNotificationLevel: (level) =>
              onSetServerNotificationLevel?.call(server.id, level),
          onSetQuietEveryone: (value) =>
              onSetServerNotificationSuppression?.call(
                server.id,
                everyone: value,
                roles: serverQuietRoleIds.contains(server.id),
              ),
          onSetQuietRoles: (value) => onSetServerNotificationSuppression?.call(
            server.id,
            everyone: serverQuietEveryoneIds.contains(server.id),
            roles: value,
          ),
          onSetMuteDuration: (minutes) =>
              onSetServerMuteDuration?.call(server.id, minutes),
          onOpenSettings: () =>
              ServerSettingsDialog.show(context: context, server: server),
          onEditProfile: () => ServerMemberProfileDialog.show(context, server),
          onLeave: () => onLeaveServer(server.id),
        ),
        const PikoMenuEntry.divider(),
        PikoMenuEntry(
          label: 'Jump to unread',
          icon: LucideIcons.arrowRight,
          onTap: () => onJumpToUnread(server.id),
        ),
        PikoMenuEntry(
          label: 'More',
          hasSubmenu: true,
          submenuEntries: folderChoices,
        ),
      ],
    );
  }

  void _openFolderMenu(
    BuildContext context,
    YapinServerFolder folder,
    List<YapinServer> serversInFolder,
    Offset pos,
  ) {
    final isOpen = openFolderIds.contains(folder.id);
    final leaveableServers = serversInFolder
        .where((server) => server.ownerId != currentUserId)
        .toList();
    showPikoPopoverMenu(
      context: context,
      position: pos,
      width: 196,
      entries: <PikoMenuEntry>[
        PikoMenuEntry(
          label: 'Edit group',
          icon: LucideIcons.folderPen,
          onTap: () => ServerFolderDialog.show(
            context: context,
            folder: folder,
            onSave: onUpdateFolder,
          ),
        ),
        PikoMenuEntry(
          label: isOpen ? 'Collapse group' : 'Expand group',
          icon: isOpen ? LucideIcons.chevronUp : LucideIcons.chevronDown,
          onTap: () => onToggleFolder(folder.id),
        ),
        if (leaveableServers.isNotEmpty) ...<PikoMenuEntry>[
          const PikoMenuEntry.divider(),
          PikoMenuEntry(
            label: 'Leave ${leaveableServers.length} servers',
            icon: LucideIcons.logOut,
            isDanger: true,
            onTap: () => _confirmLeaveFolder(context, folder, leaveableServers),
          ),
        ],
      ],
    );
  }

  Future<void> _confirmLeaveFolder(
    BuildContext context,
    YapinServerFolder folder,
    List<YapinServer> serversInFolder,
  ) async {
    final count = serversInFolder.length;
    final confirmed = await showPikoDialog<bool>(
      context: context,
      barrierLabel: 'Confirm leaving servers',
      builder: (dialogContext) => PikoDialog(
        title: 'Leave $count ${count == 1 ? 'server' : 'servers'}?',
        content: Text(
          'You will leave these $count servers from “${folder.name ?? 'Folder'}”. '
          'You can rejoin them later with an invite.',
        ),
        actions: <Widget>[
          PikoButton(
            label: 'Cancel',
            variant: PikoButtonVariant.secondary,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          PikoButton(
            label: 'Leave $count ${count == 1 ? 'server' : 'servers'}',
            variant: PikoButtonVariant.danger,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (!context.mounted || confirmed != true) return;
    for (final server in serversInFolder) {
      await onLeaveServer(server.id);
      if (!context.mounted) return;
    }
  }

  List<_RailItem> _buildItems() {
    final byId = <String, YapinServer>{for (final s in servers) s.id: s};
    final folderByServer = <String, YapinServerFolder>{};
    for (final f in folders) {
      for (final sid in f.serverIds) {
        if (byId.containsKey(sid)) {
          folderByServer[sid] = f;
        }
      }
    }

    final emittedFolders = <String>{};
    final items = <_RailItem>[];
    for (final s in servers) {
      final folder = folderByServer[s.id];
      if (folder == null) {
        items.add(_RailItem.server(s));
        continue;
      }
      if (emittedFolders.add(folder.id)) {
        final members = folder.serverIds
            .map((id) => byId[id])
            .whereType<YapinServer>()
            .toList();
        if (members.length == 1) {
          items.add(_RailItem.server(members.first));
        } else if (members.isNotEmpty) {
          items.add(_RailItem.folder(folder, members));
        }
      }
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final items = _buildItems();
    final unreadDms =
        dmChannels
            .where(
              (c) =>
                  !mutedChannelIds.contains(c.id) &&
                  (unreadByChannel[c.id] ?? 0) > 0,
            )
            .toList()
          ..sort((a, b) {
            final ta =
                a.lastMessageAt ?? DateTime.fromMillisecondsSinceEpoch(0);
            final tb =
                b.lastMessageAt ?? DateTime.fromMillisecondsSinceEpoch(0);
            return tb.compareTo(ta);
          });
    final visibleUnreadDms = unreadDms.take(5).toList();
    final preServerItems =
        1 +
        visibleUnreadDms.length +
        (favoriteCount > 0 ? 1 : 0) +
        (isDemo ? 1 : 0) +
        1;

    return Container(
      width: 64,
      decoration: BoxDecoration(
        color: colors.railBg,
        border: Border(right: BorderSide(color: colors.border)),
      ),
      child: Column(
        children: <Widget>[
          Expanded(
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context)
                  .copyWith(scrollbars: false),
              child: _dropOnRail(
                ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  itemCount: preServerItems + items.length + 2,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return _RailTile(
                        key: const ValueKey<String>('server-rail-dms'),
                        tooltip: 'Direct Messages',
                        selected: navSection == WorkspaceNavSection.dms,
                        unreadCount: unreadForDms,
                        showBadgeWhenSelected: true,
                        onTap: onSelectDms,
                        child: const Center(
                          child: PikoLogo(size: 24, semanticLabel: null),
                        ),
                      );
                    }
                    if (index <= visibleUnreadDms.length) {
                      return _buildUnreadDmTile(
                        context,
                        visibleUnreadDms[index - 1],
                      );
                    }

                    var specialIndex = 1 + visibleUnreadDms.length;
                    if (favoriteCount > 0) {
                      if (index == specialIndex) {
                        return _RailTile(
                          key: const ValueKey<String>('server-rail-favorites'),
                          tooltip: 'Favorites',
                          selected: navSection == WorkspaceNavSection.favorites,
                          unreadCount: 0,
                          onTap: onSelectFavorites,
                          badgeText: '$favoriteCount',
                          child: Icon(
                            LucideIcons.star,
                            size: 21,
                            color: navSection == WorkspaceNavSection.favorites
                                ? Colors.white
                                : colors.textSecondary,
                          ),
                        );
                      }
                      specialIndex++;
                    }
                    if (isDemo) {
                      if (index == specialIndex) {
                        return Center(
                          child: PikoBadgePill(
                            label: 'DEMO',
                            backgroundColor: colors.surfaceElevated,
                            foregroundColor: colors.textMuted,
                            borderColor: colors.border,
                            compact: true,
                            letterSpacing: 0.4,
                          ),
                        );
                      }
                      specialIndex++;
                    }
                    if (index == specialIndex) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Divider(height: 1, color: colors.border),
                      );
                    }

                    final serverIndex = index - preServerItems;
                    if (serverIndex == items.length) {
                      return KeyedSubtree(
                        key: const ValueKey<String>('server-rail-discover'),
                        child: _RailTile(
                          tooltip: 'Discover',
                          selected: navSection == WorkspaceNavSection.discover,
                          unreadCount: 0,
                          onTap: onSelectDiscover,
                          child: Icon(
                            LucideIcons.compass,
                            size: 21,
                            color: navSection == WorkspaceNavSection.discover
                                ? Colors.white
                                : colors.textSecondary,
                          ),
                        ),
                      );
                    }
                    if (serverIndex == items.length + 1) {
                      return KeyedSubtree(
                        key: const ValueKey<String>('server-rail-create'),
                        child: _RailTile(
                          tooltip: 'Create a server',
                          selected: false,
                          unreadCount: 0,
                          onTap: onCreateServer,
                          child: Icon(
                            LucideIcons.plus,
                            size: 22,
                            color: colors.textSecondary,
                          ),
                        ),
                      );
                    }
                    final item = items[serverIndex];
                    if (item.folder != null) {
                      final folder = item.folder!;
                      final folderTile = _FolderTile(
                        folder: folder,
                        servers: item.folderServers!,
                        isOpen: openFolderIds.contains(folder.id),
                        notificationCountForServer: _notificationsForServer,
                        onToggle: () => onToggleFolder(folder.id),
                        onSecondaryTapDown: (details) => _openFolderMenu(
                          context,
                          folder,
                          item.folderServers!,
                          details.globalPosition,
                        ),
                        buildServerTile: (server) => _buildServerTile(
                          context,
                          server,
                          folderId: folder.id,
                          fontSize: 12.5,
                        ),
                      );
                      return _dropOnFolder(
                        folder,
                        _dragFolder(folder.id, folderTile),
                      );
                    }
                    return _buildServerTile(context, item.server!);
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUnreadDmTile(BuildContext context, YapinChannel dm) {
    final colors = context.pikoColors;
    final selected =
        navSection == WorkspaceNavSection.dms && activeChannelId == dm.id;
    final title = dm.resolveTitle(currentUserId, profiles);
    final isGroup = dm.kind == 'group';
    final otherId = !isGroup
        ? dm.memberIds.where((id) => id != currentUserId).firstOrNull
        : null;
    final otherProfile = otherId != null ? profiles[otherId] : null;
    final avatarUrl = isGroup
        ? YapinMediaUrlBuilder.resolve('icons', dm.iconPath)
        : YapinMediaUrlBuilder.resolve('avatars', otherProfile?.avatarPath);
    final initials = isGroup
        ? extractInitials(title, fallback: 'G')
        : (otherProfile?.initials ?? extractInitials(title, fallback: '?'));

    return _RailTile(
      tooltip: title,
      selected: selected,
      unreadCount: unreadByChannel[dm.id] ?? 0,
      showBadgeWhenSelected: true,
      onTap: () {
        if (onSelectDmChannel != null) {
          onSelectDmChannel!(dm.id);
        } else {
          onSelectDms();
        }
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(selected ? 13 : 21),
        child: PikoAvatar(
          initials: initials,
          imageUrl: avatarUrl,
          radius: 21,
          tint: parseHexColor(otherProfile?.accentColor),
          cutoutColor: colors.railBg,
        ),
      ),
    );
  }

  Widget _buildServerTile(
    BuildContext context,
    YapinServer server, {
    String? folderId,
    double? fontSize,
  }) {
    final selected =
        navSection == WorkspaceNavSection.server && activeServerId == server.id;

    final tile = _RailTile(
      tooltip: server.name,
      tooltipLeading: server.isPartner ? const PartnerHomeBadge() : null,
      selected: selected,
      unreadCount: _notificationsForServer(server.id),
      onTap: () => onSelectServer(server.id),
      onSecondaryTapDown: (d) =>
          _openServerMenu(context, server, d.globalPosition),
      child: _ServerIconVisual(
        server: server,
        size: 42,
        borderRadius: selected ? 13 : 21,
        selected: selected,
        fontSize: fontSize,
      ),
    );
    return _ServerDropTarget(
      serverId: server.id,
      folderId: folderId,
      onMoveServer: onMoveServer,
      onMoveFolder: onMoveFolder,
      child: _dragServer(server.id, tile),
    );
  }
}

class _ServerDropTarget extends StatefulWidget {
  const _ServerDropTarget({
    required this.serverId,
    required this.folderId,
    required this.onMoveServer,
    required this.onMoveFolder,
    required this.child,
  });

  final String serverId;
  final String? folderId;
  final void Function(
    String serverId, {
    String? targetServerId,
    String? targetFolderId,
    required bool insertAfter,
    required bool createGroup,
  })
  onMoveServer;
  final void Function(
    String folderId, {
    String? targetServerId,
    String? targetFolderId,
    required bool insertAfter,
  })
  onMoveFolder;
  final Widget child;

  @override
  State<_ServerDropTarget> createState() => _ServerDropTargetState();
}

class _ServerDropTargetState extends State<_ServerDropTarget> {
  final GlobalKey _targetKey = GlobalKey();
  double? _hoverRatio;

  double? _ratioFor(Offset globalPosition) {
    final renderObject = _targetKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return null;
    final local = renderObject.globalToLocal(globalPosition);
    return (local.dy / renderObject.size.height).clamp(0, 1);
  }

  bool _isGroupDrop(double ratio) =>
      widget.folderId == null && ratio >= 0.3 && ratio <= 0.7;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return DragTarget<_RailDragPayload>(
      onWillAcceptWithDetails: (details) =>
          details.data.serverId != widget.serverId ||
          details.data.folderId != widget.folderId,
      onMove: (details) {
        final nextRatio = _ratioFor(details.offset);
        if (nextRatio != null &&
            (_hoverRatio == null || (nextRatio - _hoverRatio!).abs() > 0.04)) {
          setState(() => _hoverRatio = nextRatio);
        }
      },
      onLeave: (_) => setState(() => _hoverRatio = null),
      onAcceptWithDetails: (details) {
        final ratio = _ratioFor(details.offset) ?? _hoverRatio ?? 0.5;
        final payload = details.data;
        if (payload.folderId case final folderId?) {
          widget.onMoveFolder(
            folderId,
            targetServerId: widget.serverId,
            targetFolderId: widget.folderId,
            insertAfter: ratio >= 0.5,
          );
        } else if (payload.serverId case final serverId?) {
          final createGroup = _isGroupDrop(ratio);
          widget.onMoveServer(
            serverId,
            targetServerId: widget.serverId,
            targetFolderId: widget.folderId,
            insertAfter: !createGroup && ratio >= 0.5,
            createGroup: createGroup,
          );
        }
        setState(() => _hoverRatio = null);
      },
      builder: (context, candidates, rejected) {
        final ratio = candidates.isEmpty ? null : _hoverRatio;
        final groupDrop = ratio != null && _isGroupDrop(ratio);
        return Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: <Widget>[
            AnimatedContainer(
              key: _targetKey,
              duration: const Duration(milliseconds: 100),
              decoration: BoxDecoration(
                color: groupDrop ? colors.accent.withValues(alpha: 0.18) : null,
                borderRadius: BorderRadius.circular(PikoRadii.md),
              ),
              child: widget.child,
            ),
            if (groupDrop)
              IgnorePointer(
                child: Icon(
                  LucideIcons.folderPlus,
                  size: 20,
                  color: colors.accent,
                ),
              )
            else if (ratio != null)
              Positioned(
                left: 3,
                right: 3,
                top: ratio < 0.5 ? 0 : null,
                bottom: ratio >= 0.5 ? 0 : null,
                child: IgnorePointer(
                  child: Container(
                    height: 3,
                    decoration: BoxDecoration(
                      color: colors.accent,
                      borderRadius: BorderRadius.circular(PikoRadii.xs),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ServerIconVisual extends StatelessWidget {
  const _ServerIconVisual({
    required this.server,
    required this.size,
    required this.borderRadius,
    this.selected = false,
    this.fontSize,
    this.singleLetter = false,
    this.backgroundColor,
  });

  final YapinServer server;
  final double size;
  final double borderRadius;
  final bool selected;
  final double? fontSize;
  final bool singleLetter;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final iconUrl = YapinMediaUrlBuilder.resolve('icons', server.iconPath);
    final label = singleLetter && server.initials.isNotEmpty
        ? firstGraphemeCluster(server.initials)
        : server.initials;

    return PikoServerIcon(
      initials: label,
      imageUrl: iconUrl,
      size: size,
      borderRadius: borderRadius,
      selected: selected,
      fontSize: fontSize,
      backgroundColor: backgroundColor,
    );
  }
}

class _RailDragPayload {
  const _RailDragPayload.server(this.serverId) : folderId = null;
  const _RailDragPayload.folder(this.folderId) : serverId = null;

  final String? serverId;
  final String? folderId;
}

class _RailItem {
  const _RailItem.server(this.server) : folder = null, folderServers = null;

  const _RailItem.folder(this.folder, this.folderServers) : server = null;

  final YapinServer? server;
  final YapinServerFolder? folder;
  final List<YapinServer>? folderServers;
}

class _FolderTile extends StatelessWidget {
  const _FolderTile({
    required this.folder,
    required this.servers,
    required this.isOpen,
    required this.notificationCountForServer,
    required this.onToggle,
    required this.onSecondaryTapDown,
    required this.buildServerTile,
  });

  final YapinServerFolder folder;
  final List<YapinServer> servers;
  final bool isOpen;
  final int Function(String serverId) notificationCountForServer;
  final VoidCallback onToggle;
  final GestureTapDownCallback onSecondaryTapDown;
  final Widget Function(YapinServer server) buildServerTile;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final tint = parseHexColor(folder.color) ?? colors.accent;
    final totalUnread = servers.fold<int>(
      0,
      (sum, s) => sum + notificationCountForServer(s.id),
    );

    final Widget body;
    if (!isOpen) {
      body = PikoTooltip(
        label: folder.name ?? 'Folder',
        direction: PikoTooltipDirection.right,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: onToggle,
            onSecondaryTapDown: onSecondaryTapDown,
            child: SizedBox(
              height: 44,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: <Widget>[
                  Container(
                    width: 42,
                    height: 42,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: tint.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: tint.withValues(alpha: 0.45)),
                    ),
                    child: Wrap(
                      spacing: 2,
                      runSpacing: 2,
                      children: <Widget>[
                        for (final s in servers.take(4))
                          _ServerIconVisual(
                            server: s,
                            size: 15,
                            borderRadius: 4,
                            singleLetter: true,
                            backgroundColor: colors.surfaceElevated,
                          ),
                      ],
                    ),
                  ),
                  if (totalUnread > 0)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: IgnorePointer(
                        child: PikoUnreadBadge(count: totalUnread),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    } else {
      body = Container(
        margin: const EdgeInsets.symmetric(horizontal: 6),
        padding: const EdgeInsets.symmetric(vertical: 5),
        decoration: BoxDecoration(
          color: tint.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: <Widget>[
            PikoTooltip(
              label: folder.name ?? 'Folder',
              direction: PikoTooltipDirection.right,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: onToggle,
                  onSecondaryTapDown: onSecondaryTapDown,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Icon(LucideIcons.folder, size: 20, color: tint),
                  ),
                ),
              ),
            ),
            for (final s in servers) ...<Widget>[
              const SizedBox(height: 6),
              buildServerTile(s),
            ],
          ],
        ),
      );
    }

    // Let the rail list adopt the folder's expanded height in the same frame.
    // AnimatedSize kept laying out the expanded Column at the old 42px folder
    // height during its transition, which produced a RenderFlex overflow.
    return body;
  }
}

class _RailTile extends StatefulWidget {
  const _RailTile({
    super.key,
    required this.tooltip,
    required this.selected,
    required this.unreadCount,
    required this.onTap,
    required this.child,
    this.tooltipLeading,
    this.badgeText,
    this.showBadgeWhenSelected = false,
    this.onSecondaryTapDown,
  });

  final String tooltip;
  final Widget? tooltipLeading;
  final bool selected;
  final int unreadCount;
  final VoidCallback onTap;
  final GestureTapDownCallback? onSecondaryTapDown;
  final Widget child;
  final String? badgeText;
  final bool showBadgeWhenSelected;

  @override
  State<_RailTile> createState() => _RailTileState();
}

class _RailTileState extends State<_RailTile> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final active = widget.selected || _hovered;
    final pillHeight = widget.selected
        ? 26.0
        : (_hovered ? 14.0 : (widget.unreadCount > 0 ? 8.0 : 0.0));
    final showUnread =
        widget.unreadCount > 0 &&
        (!widget.selected || widget.showBadgeWhenSelected);

    return PikoTooltip(
      label: widget.tooltip,
      leading: widget.tooltipLeading,
      direction: PikoTooltipDirection.right,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: Listener(
          onPointerDown: (_) => setState(() => _pressed = true),
          onPointerUp: (_) => setState(() => _pressed = false),
          onPointerCancel: (_) => setState(() => _pressed = false),
          child: SizedBox(
            height: 42,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: <Widget>[
                Positioned(
                  left: 0,
                  child: AnimatedContainer(
                    duration: PikoMotion.snappy,
                    curve: PikoMotion.curve,
                    width: 3.5,
                    height: pillHeight,
                    decoration: BoxDecoration(
                      color: colors.textPrimary,
                      borderRadius: const BorderRadius.horizontal(
                        right: Radius.circular(3),
                      ),
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: widget.onTap,
                  onSecondaryTapDown: widget.onSecondaryTapDown,
                  child: AnimatedScale(
                    scale: _pressed ? 0.94 : 1.0,
                    duration: PikoMotion.instant,
                    curve: PikoMotion.curve,
                    child: AnimatedContainer(
                      duration: PikoMotion.snappy,
                      curve: PikoMotion.curve,
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: widget.selected
                            ? colors.accent
                            : (_hovered
                                  ? colors.activeItemBg
                                  : colors.composerBg),
                        borderRadius: BorderRadius.circular(active ? 13 : 21),
                      ),
                      child: widget.child,
                    ),
                  ),
                ),
                if (showUnread)
                  Positioned(
                    right: 2,
                    bottom: 0,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: colors.railBg, width: 1.5),
                        ),
                        child: PikoUnreadBadge(count: widget.unreadCount),
                      ),
                    ),
                  )
                else if (widget.badgeText != null && !widget.selected)
                  Positioned(
                    right: 7,
                    bottom: 0,
                    child: IgnorePointer(
                      child: PikoBadgePill(
                        label: widget.badgeText!,
                        backgroundColor: colors.surfaceElevated,
                        foregroundColor: colors.textSecondary,
                        borderColor: colors.borderStrong,
                        compact: true,
                        fontSize: 8.5,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
