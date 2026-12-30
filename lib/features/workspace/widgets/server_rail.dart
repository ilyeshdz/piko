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
    required this.onMarkServerRead,
    required this.onJumpToUnread,
    required this.onInvitePeople,
    required this.onToggleMuteServer,
    required this.onAddToFolder,
    required this.onRemoveFromFolder,
    required this.onReorderServers,
    required this.onResetServerOrder,
    required this.onLeaveServer,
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
  final VoidCallback onSelectDms;
  final VoidCallback onSelectFavorites;
  final VoidCallback onSelectDiscover;
  final VoidCallback onCreateServer;
  final ValueChanged<String> onSelectServer;
  final ValueChanged<String> onToggleFolder;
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
  final ValueChanged<List<String>> onReorderServers;
  final VoidCallback onResetServerOrder;
  final ValueChanged<String> onLeaveServer;

  int _notificationsForServer(String serverId) =>
      notificationCountForServer?.call(serverId) ?? unreadForServer(serverId);

  Widget _reorderGesture(int index, Widget child) {
    final immediate =
        kIsWeb ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux;
    return immediate
        ? ReorderableDragStartListener(index: index, child: child)
        : ReorderableDelayedDragStartListener(index: index, child: child);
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
          canInvite: canInviteServer?.call(server.id) ?? false,
          canOpenSettings: canOpenServerSettings?.call(server.id) ?? false,
          eventsEnabled: eventsEnabledForServer?.call(server.id) ?? false,
          onEvents: () => ServerEventsDialog.show(context, server),
          canChangeNickname: canChangeServerNickname?.call(server.id) ?? false,
          onChangeNickname: () => ServerNicknameDialog.show(context, server),
          onInvite: () => onInvitePeople(server.id),
          onMarkRead: () => onMarkServerRead(server.id),
          onToggleMute: () => onToggleMuteServer(server.id),
          onOpenSettings: () =>
              ServerSettingsDialog.show(context: context, server: server),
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

    return Container(
      width: 64,
      decoration: BoxDecoration(
        color: colors.railBg,
        border: Border(right: BorderSide(color: colors.border)),
      ),
      child: Column(
        children: <Widget>[
          const SizedBox(height: 10),
          _RailTile(
            tooltip: 'Direct Messages',
            selected: navSection == WorkspaceNavSection.dms,
            unreadCount: unreadForDms,
            showBadgeWhenSelected: true,
            onTap: onSelectDms,
            child: const Center(child: PikoLogo(size: 24, semanticLabel: null)),
          ),
          for (final dm in visibleUnreadDms) ...<Widget>[
            const SizedBox(height: 8),
            _buildUnreadDmTile(context, dm),
          ],
          if (favoriteCount > 0) ...<Widget>[
            const SizedBox(height: 8),
            _RailTile(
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
            ),
          ],
          if (isDemo) ...<Widget>[
            const SizedBox(height: 6),
            PikoBadgePill(
              label: 'DEMO',
              backgroundColor: colors.surfaceElevated,
              foregroundColor: colors.textMuted,
              borderColor: colors.border,
              compact: true,
              letterSpacing: 0.4,
            ),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Divider(height: 1, color: colors.border),
          ),
          Expanded(
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context)
                  .copyWith(scrollbars: false),
              child: ReorderableListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 2),
                itemCount: items.length + 2,
                buildDefaultDragHandles: false,
                onReorderItem: (oldIndex, newIndex) {
                  if (oldIndex >= items.length || newIndex > items.length) {
                    return;
                  }
                  final reordered = List<_RailItem>.from(items);
                  final moved = reordered.removeAt(oldIndex);
                  reordered.insert(newIndex.clamp(0, reordered.length), moved);
                  onReorderServers(<String>[
                    for (final entry in reordered)
                      if (entry.server != null)
                        entry.server!.id
                      else
                        ...entry.folderServers!.map((server) => server.id),
                  ]);
                },
                itemBuilder: (context, index) {
                  if (index >= items.length) {
                    final discover = index == items.length;
                    return Padding(
                      key: ValueKey<String>(
                        discover
                            ? 'server-rail-discover'
                            : 'server-rail-create',
                      ),
                      padding: EdgeInsets.only(
                        top: index == 0 ? 0 : 8,
                        bottom: index == items.length + 1 ? 0 : 0,
                      ),
                      child: discover
                          ? _RailTile(
                              tooltip: 'Discover servers',
                              selected:
                                  navSection == WorkspaceNavSection.discover,
                              unreadCount: 0,
                              onTap: onSelectDiscover,
                              child: Icon(
                                LucideIcons.compass,
                                size: 21,
                                color:
                                    navSection == WorkspaceNavSection.discover
                                    ? Colors.white
                                    : colors.textSecondary,
                              ),
                            )
                          : _RailTile(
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
                  final item = items[index];
                  final key = item.folder != null
                      ? 'folder:${item.folder!.id}'
                      : 'server:${item.server!.id}';
                  final child = item.folder != null
                      ? _FolderTile(
                          folder: item.folder!,
                          servers: item.folderServers!,
                          isOpen: openFolderIds.contains(item.folder!.id),
                          navSection: navSection,
                          activeServerId: activeServerId,
                          unreadForServer: unreadForServer,
                          notificationCountForServer: _notificationsForServer,
                          onToggle: () => onToggleFolder(item.folder!.id),
                          onSelectServer: onSelectServer,
                          onSecondaryTapServer: (server, pos) =>
                              _openServerMenu(context, server, pos),
                        )
                      : _buildServerTile(context, item.server!);
                  return Padding(
                    key: ValueKey<String>(key),
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _reorderGesture(index, child),
                  );
                },
                proxyDecorator: (child, index, animation) => child,
              ),
            ),
          ),
          const SizedBox(height: 10),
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

  Widget _buildServerTile(BuildContext context, YapinServer server) {
    final selected =
        navSection == WorkspaceNavSection.server && activeServerId == server.id;

    return _RailTile(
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
      ),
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
    required this.navSection,
    required this.activeServerId,
    required this.unreadForServer,
    required this.notificationCountForServer,
    required this.onToggle,
    required this.onSelectServer,
    required this.onSecondaryTapServer,
  });

  final YapinServerFolder folder;
  final List<YapinServer> servers;
  final bool isOpen;
  final WorkspaceNavSection navSection;
  final String? activeServerId;
  final int Function(String serverId) unreadForServer;
  final int Function(String serverId) notificationCountForServer;
  final VoidCallback onToggle;
  final ValueChanged<String> onSelectServer;
  final void Function(YapinServer server, Offset pos) onSecondaryTapServer;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final tint = parseHexColor(folder.color) ?? colors.accent;
    final totalUnread = servers.fold<int>(
      0,
      (sum, s) => sum + notificationCountForServer(s.id),
    );

    if (!isOpen) {
      return PikoTooltip(
        label: folder.name ?? 'Folder',
        direction: PikoTooltipDirection.right,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: onToggle,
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
    }

    return Container(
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
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Icon(LucideIcons.folder, size: 20, color: tint),
                ),
              ),
            ),
          ),
          for (final s in servers) ...<Widget>[
            const SizedBox(height: 6),
            _RailTile(
              tooltip: s.name,
              tooltipLeading: s.isPartner ? const PartnerHomeBadge() : null,
              selected:
                  navSection == WorkspaceNavSection.server &&
                  activeServerId == s.id,
              unreadCount: notificationCountForServer(s.id),
              onTap: () => onSelectServer(s.id),
              onSecondaryTapDown: (d) =>
                  onSecondaryTapServer(s, d.globalPosition),
              child: _ServerIconVisual(
                server: s,
                size: 42,
                borderRadius:
                    (navSection == WorkspaceNavSection.server &&
                        activeServerId == s.id)
                    ? 13
                    : 21,
                selected:
                    navSection == WorkspaceNavSection.server &&
                    activeServerId == s.id,
                fontSize: 12.5,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RailTile extends StatefulWidget {
  const _RailTile({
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
