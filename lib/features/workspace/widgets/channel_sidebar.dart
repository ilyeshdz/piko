import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/channel.dart';
import '../../../core/models/profile.dart';
import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../ui/piko_ui.dart';
import '../workspace_state.dart';
import 'invite_server_dialog.dart';
import 'message_formatters.dart';
import 'server_settings_dialog.dart';

class ChannelSidebar extends StatefulWidget {
  const ChannelSidebar({
    super.key,
    required this.state,
    required this.favoriteChannelIds,
    required this.hideMutedChannels,
    required this.onSelectChannel,
    required this.onFilterChanged,
    required this.onToggleFavorite,
    required this.onToggleChannelMuted,
    required this.onMarkChannelRead,
    required this.onMarkServerRead,
    required this.onToggleHideMutedChannels,
    required this.onToggleServerMuted,
    required this.onInvitePeople,
    required this.onLeaveServer,
    required this.onUpdateServerInfo,
  });

  final WorkspaceState state;
  final Set<String> favoriteChannelIds;
  final bool hideMutedChannels;
  final ValueChanged<String> onSelectChannel;
  final ValueChanged<String> onFilterChanged;
  final ValueChanged<String> onToggleFavorite;
  final ValueChanged<String> onToggleChannelMuted;
  final ValueChanged<String> onMarkChannelRead;
  final ValueChanged<String> onMarkServerRead;
  final ValueChanged<String> onToggleHideMutedChannels;
  final ValueChanged<String> onToggleServerMuted;
  final Future<String?> Function(String serverId) onInvitePeople;
  final ValueChanged<String> onLeaveServer;
  final Future<String?> Function(
    String serverId, {
    required String name,
    required String description,
  })
  onUpdateServerInfo;

  @override
  State<ChannelSidebar> createState() => _ChannelSidebarState();
}

class _ChannelSidebarState extends State<ChannelSidebar> {
  final Set<String> _collapsedCategories = <String>{};

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final state = widget.state;

    return Container(
      width: 240,
      decoration: BoxDecoration(
        color: colors.sidebarBg,
        border: Border(right: BorderSide(color: colors.border)),
      ),
      child: switch (state.navSection) {
        WorkspaceNavSection.server => _buildServerView(
          context,
          state.activeServer,
        ),
        WorkspaceNavSection.dms => _buildDmsView(context),
        WorkspaceNavSection.favorites => _buildFavoritesView(context),
      },
    );
  }

  void _openServerDropdown(
    BuildContext context,
    YapinServer server,
    Offset position,
  ) {
    final isMuted = widget.state.mutedServerIds.contains(server.id);
    final isOwner = server.ownerId == widget.state.currentUserId;
    final canManage = widget.state.canOpenServerSettings(server.id);

    showPikoPopoverMenu(
      context: context,
      position: position,
      width: 232,
      entries: <PikoMenuEntry>[
        PikoMenuEntry(
          label: 'Invite to Server',
          icon: LucideIcons.userPlus,
          onTap: () =>
              InviteServerDialog.show(context: context, server: server),
        ),
        PikoMenuEntry(
          label: 'Mark Server as Read',
          icon: LucideIcons.listChecks,
          onTap: () => widget.onMarkServerRead(server.id),
        ),
        const PikoMenuEntry.divider(),
        PikoMenuEntry(
          label: 'Hide Muted Channels',
          checked: widget.hideMutedChannels,
          onTap: () => widget.onToggleHideMutedChannels(server.id),
        ),
        PikoMenuEntry(
          label: isMuted ? 'Unmute Server' : 'Mute Server',
          icon: isMuted ? LucideIcons.bellRing : LucideIcons.bellOff,
          onTap: () => widget.onToggleServerMuted(server.id),
        ),
        if (canManage) ...<PikoMenuEntry>[
          const PikoMenuEntry.divider(),
          PikoMenuEntry(
            label: 'Server Settings',
            icon: LucideIcons.settings,
            onTap: () =>
                ServerSettingsDialog.show(context: context, server: server),
          ),
        ],
        const PikoMenuEntry.divider(),
        PikoMenuEntry(
          label: 'Copy Server ID',
          icon: LucideIcons.badge,
          onTap: () => Clipboard.setData(ClipboardData(text: server.id)),
        ),
        if (!isOwner)
          PikoMenuEntry(
            label: 'Leave Server',
            icon: LucideIcons.logOut,
            isDanger: true,
            onTap: () => widget.onLeaveServer(server.id),
          ),
      ],
    );
  }

  void _openChannelMenu(
    BuildContext context,
    YapinChannel channel,
    Offset position,
  ) {
    final isFav = widget.favoriteChannelIds.contains(channel.id);
    final isMuted = widget.state.mutedChannelIds.contains(channel.id);

    showPikoPopoverMenu(
      context: context,
      position: position,
      width: 224,
      entries: <PikoMenuEntry>[
        PikoMenuEntry(
          label: 'Mark as read',
          icon: LucideIcons.listChecks,
          onTap: () => widget.onMarkChannelRead(channel.id),
        ),
        PikoMenuEntry(
          label: isFav ? 'Remove from Favorites' : 'Add to Favorites',
          icon: isFav ? LucideIcons.star : LucideIcons.star,
          onTap: () => widget.onToggleFavorite(channel.id),
        ),
        PikoMenuEntry(
          label: isMuted ? 'Unmute channel' : 'Mute channel',
          icon: isMuted ? LucideIcons.bellRing : LucideIcons.bellOff,
          onTap: () => widget.onToggleChannelMuted(channel.id),
        ),
        const PikoMenuEntry.divider(),
        PikoMenuEntry(
          label: 'Copy channel ID',
          icon: LucideIcons.badge,
          onTap: () => Clipboard.setData(ClipboardData(text: channel.id)),
        ),
      ],
    );
  }

  Widget _buildServerView(BuildContext context, YapinServer? server) {
    if (server == null) {
      return _buildDmsView(context);
    }
    return Column(
      children: <Widget>[
        _ServerBannerHeader(
          server: server,
          onOpenMenu: (pos) => _openServerDropdown(context, server, pos),
        ),
        Expanded(child: _buildServerChannels(context, server.id)),
      ],
    );
  }

  Widget _buildDmsView(BuildContext context) {
    final colors = context.pikoColors;
    final dms = widget.state.filteredDmChannels;

    return Column(
      children: <Widget>[
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.border)),
          ),
          child: Text(
            'Direct Messages',
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
          child: PikoInput(
            hintText: 'Find a conversation',
            prefixIcon: LucideIcons.search,
            onChanged: widget.onFilterChanged,
          ),
        ),
        Expanded(
          child: dms.isEmpty
              ? Center(
                  child: Text(
                    'No direct messages',
                    style: TextStyle(color: colors.textMuted, fontSize: 13),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  itemCount: dms.length,
                  itemBuilder: (context, index) {
                    final channel = dms[index];
                    final title = channel.resolveTitle(
                      widget.state.currentUserId,
                      widget.state.profiles,
                    );
                    final otherId = channel.memberIds
                        .where((id) => id != widget.state.currentUserId)
                        .firstOrNull;
                    final otherProfile = otherId != null
                        ? widget.state.profiles[otherId]
                        : null;
                    final status = otherId != null
                        ? widget.state.presenceByUser[otherId]
                        : null;
                    return _ChannelRow(
                      label: title,
                      nameStyle: otherProfile?.nameStyle,
                      nameBanner: otherProfile?.nameBanner,
                      subtitle: otherProfile?.customStatus,
                      selected: widget.state.activeChannelId == channel.id,
                      unreadCount:
                          widget.state.unreadByChannel[channel.id] ?? 0,
                      isVoice: false,
                      leading: PikoAvatar(
                        initials:
                            otherProfile?.initials ??
                            (title.isNotEmpty ? title[0].toUpperCase() : '?'),
                        imageUrl: YapinMediaUrlBuilder.resolve(
                          'avatars',
                          otherProfile?.avatarPath,
                        ),
                        tint: parseHexColor(otherProfile?.accentColor),
                        decoration: otherProfile?.avatarDeco,
                        radius: 13,
                        presenceStatus: status ?? 'off',
                        cutoutColor: widget.state.activeChannelId == channel.id
                            ? colors.activeItemBg
                            : colors.sidebarBg,
                      ),
                      onTap: () => widget.onSelectChannel(channel.id),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildFavoritesView(BuildContext context) {
    final colors = context.pikoColors;
    final favs = widget.state.allChannels
        .where((c) => widget.favoriteChannelIds.contains(c.id))
        .toList();

    return Column(
      children: <Widget>[
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.border)),
          ),
          child: Row(
            children: <Widget>[
              Icon(LucideIcons.star, size: 17, color: colors.idle),
              const SizedBox(width: 7),
              Text(
                'Favorites',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: favs.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Click the star icon in any channel header to keep it pinned here.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  itemCount: favs.length,
                  itemBuilder: (context, index) {
                    final channel = favs[index];
                    final serverLabel = widget.state.serverNameFor(
                      channel.serverId,
                    );
                    final title = channel.resolveTitle(
                      widget.state.currentUserId,
                      widget.state.profiles,
                    );
                    return _ChannelRow(
                      label: title,
                      subtitle: serverLabel,
                      selected: widget.state.activeChannelId == channel.id,
                      unreadCount:
                          widget.state.unreadByChannel[channel.id] ?? 0,
                      isVoice: channel.isVoice,
                      leading: PikoChannelIcon(
                        channel: channel,
                        size: 16,
                        color: colors.idle,
                      ),
                      onTap: () => widget.onSelectChannel(channel.id),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildServerChannels(BuildContext context, String serverId) {
    final colors = context.pikoColors;
    final channels = widget.state.channelsForServer(serverId).where((c) {
      return !widget.hideMutedChannels ||
          !widget.state.mutedChannelIds.contains(c.id);
    }).toList();
    final categories = widget.state.categoriesForServer(serverId);
    final uncategorized = channels.where((c) => c.categoryId == null).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
      children: <Widget>[
        for (final ch in uncategorized) _serverChannelRow(ch),
        for (final cat in categories) ...<Widget>[
          Builder(
            builder: (context) {
              final catChannels = channels
                  .where((c) => c.categoryId == cat.id)
                  .toList();
              if (catChannels.isEmpty) return const SizedBox.shrink();
              final collapsed = _collapsedCategories.contains(cat.id);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  InkWell(
                    borderRadius: BorderRadius.circular(5),
                    onTap: () {
                      setState(() {
                        if (collapsed) {
                          _collapsedCategories.remove(cat.id);
                        } else {
                          _collapsedCategories.add(cat.id);
                        }
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(6, 12, 6, 4),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              cat.name,
                              style: TextStyle(
                                color: colors.textMuted,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Icon(
                            collapsed
                                ? LucideIcons.chevronRight
                                : LucideIcons.chevronDown,
                            size: 14,
                            color: colors.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (!collapsed)
                    for (final ch in catChannels) _serverChannelRow(ch),
                ],
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _serverChannelRow(YapinChannel channel) {
    final colors = context.pikoColors;
    final selected = widget.state.activeChannelId == channel.id;
    final unread = widget.state.unreadByChannel[channel.id] ?? 0;
    final activeServer = widget.state.activeServer;
    final isRules = activeServer?.rulesChannelId == channel.id;

    return _ChannelRow(
      label: channel.resolveTitle(
        widget.state.currentUserId,
        widget.state.profiles,
      ),
      selected: selected,
      unreadCount: unread,
      isVoice: channel.isVoice,
      muted: widget.state.mutedChannelIds.contains(channel.id),
      leading: PikoChannelIcon(
        channel: channel,
        isRules: isRules,
        size: 17,
        color: selected
            ? colors.textPrimary
            : (unread > 0 ? colors.textSecondary : colors.textMuted),
      ),
      onTap: () => widget.onSelectChannel(channel.id),
      onSecondaryTapDown: (d) =>
          _openChannelMenu(context, channel, d.globalPosition),
    );
  }
}

class _ServerBannerHeader extends StatelessWidget {
  const _ServerBannerHeader({required this.server, required this.onOpenMenu});

  final YapinServer server;
  final ValueChanged<Offset> onOpenMenu;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final bannerUrl = YapinMediaUrlBuilder.resolve(
      'banners',
      server.bannerPath,
    );

    final headerRow = MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Builder(
        builder: (headerCtx) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            final box = headerCtx.findRenderObject() as RenderBox?;
            final origin = box != null
                ? box.localToGlobal(Offset(8, box.size.height))
                : const Offset(72, 86);
            onOpenMenu(origin);
          },
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: <Widget>[
                if (server.isPartner) ...<Widget>[
                  const PartnerHomeBadge(size: 16),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    server.name,
                    style: TextStyle(
                      color: bannerUrl != null
                          ? Colors.white
                          : colors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      shadows: bannerUrl != null
                          ? const <Shadow>[
                              Shadow(
                                color: Color(0x99000000),
                                blurRadius: 6,
                                offset: Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(
                  LucideIcons.chevronDown,
                  size: 18,
                  color: bannerUrl != null
                      ? Colors.white
                      : colors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (bannerUrl == null) {
      return Container(
        height: 48,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.border)),
        ),
        child: headerRow,
      );
    }

    final alignX = ((server.bannerX - 50) / 50).clamp(-1.0, 1.0);
    final alignY = ((server.bannerY - 50) / 50).clamp(-1.0, 1.0);

    return SizedBox(
      height: 120,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Image.network(
            bannerUrl,
            cacheWidth: 520,
            fit: BoxFit.cover,
            alignment: Alignment(alignX, alignY),
            errorBuilder: (_, _, _) => Container(color: colors.surfaceElevated),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[Color(0x8C000000), Color(0x00000000)],
                stops: <double>[0.0, 0.62],
              ),
            ),
          ),
          Align(alignment: Alignment.topCenter, child: headerRow),
        ],
      ),
    );
  }
}

class _ChannelRow extends StatefulWidget {
  const _ChannelRow({
    required this.label,
    this.subtitle,
    required this.selected,
    required this.unreadCount,
    required this.isVoice,
    this.muted = false,
    required this.leading,
    required this.onTap,
    this.nameStyle,
    this.nameBanner,
    this.onSecondaryTapDown,
  });

  final String label;
  final YapinNameStyle? nameStyle;
  final String? nameBanner;
  final String? subtitle;
  final bool selected;
  final int unreadCount;
  final bool isVoice;
  final bool muted;
  final Widget leading;
  final VoidCallback onTap;
  final GestureTapDownCallback? onSecondaryTapDown;

  @override
  State<_ChannelRow> createState() => _ChannelRowState();
}

class _ChannelRowState extends State<_ChannelRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final bg = widget.selected
        ? colors.activeItemBg
        : (_hovered ? colors.hoverBg : Colors.transparent);
    final fg = widget.selected || widget.unreadCount > 0 || _hovered
        ? colors.textPrimary
        : (widget.muted ? colors.textMuted : colors.textSecondary);
    final nameplateUrl = YapinMediaUrlBuilder.resolve(
      'banners',
      widget.nameBanner,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onSecondaryTapDown: widget.onSecondaryTapDown,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(PikoRadii.sm),
            child: SizedBox(
              height: widget.subtitle != null ? 42 : 32,
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  if (nameplateUrl != null)
                    Image.network(
                      nameplateUrl,
                      fit: BoxFit.cover,
                      cacheWidth: 720,
                      errorBuilder: (_, _, _) => ColoredBox(color: bg),
                    )
                  else
                    ColoredBox(color: bg),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    color: nameplateUrl == null ? Colors.transparent : null,
                    child: Row(
                      children: <Widget>[
                        widget.leading,
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              if (widget.nameStyle != null)
                                PikoStyledName(
                                  text: widget.label,
                                  nameStyle: widget.nameStyle,
                                  fallbackColor: fg,
                                  fontSize: 13.5,
                                  fontWeight:
                                      widget.selected || widget.unreadCount > 0
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  hoverUnderline: true,
                                )
                              else
                                Text(
                                  widget.label,
                                  style: TextStyle(
                                    color: fg,
                                    fontSize: 13.5,
                                    fontWeight:
                                        widget.selected ||
                                            widget.unreadCount > 0
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              if (widget.subtitle != null)
                                Text(
                                  widget.subtitle!,
                                  style: TextStyle(
                                    color: colors.textMuted,
                                    fontSize: 10.5,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                          ),
                        ),
                        if (widget.isVoice)
                          PikoBadgePill(
                            label: 'SOON',
                            backgroundColor: colors.composerBg,
                            foregroundColor: colors.textMuted,
                            borderColor: colors.border,
                            compact: true,
                            fontSize: 9,
                            letterSpacing: 0.3,
                          )
                        else if (widget.unreadCount > 0)
                          PikoUnreadBadge(count: widget.unreadCount),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
