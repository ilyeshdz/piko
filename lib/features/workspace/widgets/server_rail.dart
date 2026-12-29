import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../ui/piko_ui.dart';
import '../widgets/message_formatters.dart';
import '../workspace_state.dart';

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
    required this.onSelectServer,
    required this.onToggleFolder,
    required this.onMarkServerRead,
    required this.onJumpToUnread,
    required this.onInvitePeople,
    required this.onToggleMuteServer,
    required this.onAddToFolder,
    required this.onRemoveFromFolder,
    required this.onResetServerOrder,
    required this.onLeaveServer,
  });

  final List<YapinServer> servers;
  final List<YapinServerFolder> folders;
  final Set<String> openFolderIds;
  final Set<String> mutedServerIds;
  final String currentUserId;
  final WorkspaceNavSection navSection;
  final String? activeServerId;
  final int Function(String serverId) unreadForServer;
  final int unreadForDms;
  final int favoriteCount;
  final bool isDemo;
  final VoidCallback onSelectDms;
  final VoidCallback onSelectFavorites;
  final ValueChanged<String> onSelectServer;
  final ValueChanged<String> onToggleFolder;
  final ValueChanged<String> onMarkServerRead;
  final ValueChanged<String> onJumpToUnread;
  final ValueChanged<String> onInvitePeople;
  final ValueChanged<String> onToggleMuteServer;
  final void Function(String serverId, {String? folderId, String? newFolderName})
      onAddToFolder;
  final ValueChanged<String> onRemoveFromFolder;
  final VoidCallback onResetServerOrder;
  final ValueChanged<String> onLeaveServer;

  void _openServerMenu(BuildContext context, YapinServer server, Offset pos) {
    final isMuted = mutedServerIds.contains(server.id);
    final isOwner = server.ownerId == currentUserId;
    final inFolder = folders.any((f) => f.serverIds.contains(server.id));

    final folderChoices = <PikoMenuEntry>[
      for (final f in folders)
        PikoMenuEntry(
          label: 'Move to ${f.name ?? 'Folder'}',
          icon: Icons.folder_outlined,
          onTap: () => onAddToFolder(server.id, folderId: f.id),
        ),
      PikoMenuEntry(
        label: 'New folder',
        icon: Icons.create_new_folder_outlined,
        onTap: () => onAddToFolder(
          server.id,
          newFolderName: '${server.initials} Folder',
        ),
      ),
      if (inFolder)
        PikoMenuEntry(
          label: 'Remove from folder',
          icon: Icons.folder_off_outlined,
          onTap: () => onRemoveFromFolder(server.id),
        ),
      const PikoMenuEntry.divider(),
      PikoMenuEntry(
        label: 'Reset server order',
        icon: Icons.refresh_rounded,
        onTap: onResetServerOrder,
      ),
      PikoMenuEntry(
        label: 'Copy server ID',
        icon: Icons.badge_outlined,
        onTap: () => Clipboard.setData(ClipboardData(text: server.id)),
      ),
    ];

    showPikoPopoverMenu(
      context: context,
      position: pos,
      width: 224,
      entries: <PikoMenuEntry>[
        PikoMenuEntry(
          label: 'Mark as read',
          icon: Icons.done_all_rounded,
          onTap: () => onMarkServerRead(server.id),
        ),
        PikoMenuEntry(
          label: 'Jump to unread',
          icon: Icons.arrow_forward_rounded,
          onTap: () => onJumpToUnread(server.id),
        ),
        const PikoMenuEntry.divider(),
        PikoMenuEntry(
          label: 'Invite people',
          icon: Icons.link_rounded,
          onTap: () => onInvitePeople(server.id),
        ),
        PikoMenuEntry(
          label: isMuted ? 'Unmute server' : 'Mute server',
          icon: isMuted
              ? Icons.notifications_active_outlined
              : Icons.notifications_off_outlined,
          onTap: () => onToggleMuteServer(server.id),
        ),
        PikoMenuEntry(
          label: 'More',
          hasSubmenu: true,
          submenuEntries: folderChoices,
        ),
        if (!isOwner) ...<PikoMenuEntry>[
          const PikoMenuEntry.divider(),
          PikoMenuEntry(
            label: 'Leave server',
            icon: Icons.logout_rounded,
            isDanger: true,
            onTap: () => onLeaveServer(server.id),
          ),
        ],
      ],
    );
  }

  List<_RailItem> _buildItems() {
    final byId = <String, YapinServer>{
      for (final s in servers) s.id: s,
    };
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
            onTap: onSelectDms,
            child: Icon(
              Icons.chat_bubble_rounded,
              size: 19,
              color: navSection == WorkspaceNavSection.dms
                  ? Colors.white
                  : colors.textSecondary,
            ),
          ),
          if (favoriteCount > 0) ...<Widget>[
            const SizedBox(height: 8),
            _RailTile(
              tooltip: 'Favorites',
              selected: navSection == WorkspaceNavSection.favorites,
              unreadCount: 0,
              onTap: onSelectFavorites,
              badgeText: '$favoriteCount',
              child: Icon(
                Icons.star_rounded,
                size: 21,
                color: navSection == WorkspaceNavSection.favorites
                    ? Colors.white
                    : colors.textSecondary,
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Divider(height: 1, color: colors.border),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 2),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final item = items[index];
                if (item.folder != null) {
                  final folder = item.folder!;
                  final members = item.folderServers!;
                  final isOpen = openFolderIds.contains(folder.id);
                  return _FolderTile(
                    folder: folder,
                    servers: members,
                    isOpen: isOpen,
                    navSection: navSection,
                    activeServerId: activeServerId,
                    unreadForServer: unreadForServer,
                    onToggle: () => onToggleFolder(folder.id),
                    onSelectServer: onSelectServer,
                    onSecondaryTapServer: (server, pos) =>
                        _openServerMenu(context, server, pos),
                  );
                }
                final server = item.server!;
                return _buildServerTile(context, server);
              },
            ),
          ),
          if (isDemo) ...<Widget>[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: colors.surfaceElevated,
                borderRadius: BorderRadius.circular(PikoRadii.xs),
                border: Border.all(color: colors.border),
              ),
              child: Text(
                'DEMO',
                style: TextStyle(
                  color: colors.textMuted,
                  fontSize: 8.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
        ],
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
      unreadCount: unreadForServer(server.id),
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
    final colors = context.pikoColors;
    final iconUrl = YapinMediaUrlBuilder.resolve('icons', server.iconPath);
    final decodePx = (size * 2).round().clamp(32, 128);
    final label = singleLetter && server.initials.isNotEmpty
        ? server.initials.substring(0, 1)
        : server.initials;

    final fallback = Container(
      width: size,
      height: size,
      color: backgroundColor,
      alignment: Alignment.center,
      child: Text(
        label,
        style: TextStyle(
          color: selected ? Colors.white : colors.textPrimary,
          fontWeight: FontWeight.w700,
          fontSize: fontSize ?? (size >= 36 ? 13.5 : 8.5),
        ),
      ),
    );

    if (iconUrl == null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: fallback,
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.network(
        iconUrl,
        width: size,
        height: size,
        cacheWidth: decodePx,
        cacheHeight: decodePx,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}

class _RailItem {
  const _RailItem.server(this.server)
      : folder = null,
        folderServers = null;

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
  final VoidCallback onToggle;
  final ValueChanged<String> onSelectServer;
  final void Function(YapinServer server, Offset pos) onSecondaryTapServer;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final tint = parseHexColor(folder.color) ?? colors.accent;
    final totalUnread =
        servers.fold<int>(0, (sum, s) => sum + unreadForServer(s.id));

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
                      right: 6,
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
                  child: Icon(
                    Icons.folder_outlined,
                    size: 20,
                    color: tint,
                  ),
                ),
              ),
            ),
          ),
          for (final s in servers) ...<Widget>[
            const SizedBox(height: 6),
            _RailTile(
              tooltip: s.name,
              tooltipLeading: s.isPartner ? const PartnerHomeBadge() : null,
              selected: navSection == WorkspaceNavSection.server &&
                  activeServerId == s.id,
              unreadCount: unreadForServer(s.id),
              onTap: () => onSelectServer(s.id),
              onSecondaryTapDown: (d) =>
                  onSecondaryTapServer(s, d.globalPosition),
              child: _ServerIconVisual(
                server: s,
                size: 42,
                borderRadius: (navSection == WorkspaceNavSection.server &&
                        activeServerId == s.id)
                    ? 13
                    : 21,
                selected: navSection == WorkspaceNavSection.server &&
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

/// Scalloped official / partner home badge shown on hover tooltips and headers.
class PartnerHomeBadge extends StatelessWidget {
  const PartnerHomeBadge({super.key, this.size = 16});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Icon(Icons.verified_rounded, size: size, color: Colors.white),
          Icon(
            Icons.home_rounded,
            size: size * 0.56,
            color: const Color(0xFF1A1D24),
          ),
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

  @override
  State<_RailTile> createState() => _RailTileState();
}

class _RailTileState extends State<_RailTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final active = widget.selected || _hovered;
    final pillHeight = widget.selected
        ? 32.0
        : (_hovered ? 20.0 : (widget.unreadCount > 0 ? 8.0 : 0.0));

    return PikoTooltip(
      label: widget.tooltip,
      leading: widget.tooltipLeading,
      direction: PikoTooltipDirection.right,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: SizedBox(
          height: 42,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              Positioned(
                left: 0,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: 4,
                  height: pillHeight,
                  decoration: BoxDecoration(
                    color:
                        widget.selected ? Colors.white : colors.textSecondary,
                    borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(4),
                    ),
                  ),
                ),
              ),
              GestureDetector(
                onTap: widget.onTap,
                onSecondaryTapDown: widget.onSecondaryTapDown,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: widget.selected
                        ? colors.accent
                        : (_hovered ? colors.activeItemBg : colors.composerBg),
                    borderRadius: BorderRadius.circular(active ? 13 : 21),
                  ),
                  child: widget.child,
                ),
              ),
              if (widget.unreadCount > 0 && !widget.selected)
                Positioned(
                  right: 7,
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
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceElevated,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: colors.borderStrong),
                      ),
                      child: Text(
                        widget.badgeText!,
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
