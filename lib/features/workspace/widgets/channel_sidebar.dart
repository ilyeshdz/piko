import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/channel.dart';
import '../../../core/models/emoji.dart';
import '../../../core/models/profile.dart';
import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../core/utils/text_initials.dart';
import '../../../ui/piko_ui.dart';
import '../workspace_state.dart';
import 'invite_server_dialog.dart';
import 'message_formatters.dart';
import 'server_menu_actions.dart';
import 'server_nickname_dialog.dart';
import 'server_events_dialog.dart';
import 'server_settings_dialog.dart';
import 'server_links_bar.dart';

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
    required this.onLeaveServer,
    this.developerMode = false,
    this.showingFriendsView = false,
    this.onSelectExploreSection,
    this.onSelectFriends,
    this.onCreateGroup,
    this.onOpenSavedNotes,
    this.onEditGroup,
    this.onAddGroupMembers,
    this.onLeaveGroup,
    this.onOpenExternalLink,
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
  final ValueChanged<String> onLeaveServer;
  final bool developerMode;
  final bool showingFriendsView;
  final ValueChanged<WorkspaceExploreSection>? onSelectExploreSection;
  final VoidCallback? onSelectFriends;
  final VoidCallback? onCreateGroup;
  final VoidCallback? onOpenSavedNotes;
  final ValueChanged<YapinChannel>? onEditGroup;
  final ValueChanged<YapinChannel>? onAddGroupMembers;
  final ValueChanged<String>? onLeaveGroup;
  final void Function(String url, String sourceName)? onOpenExternalLink;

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
        WorkspaceNavSection.discover => _buildExploreView(context),
      },
    );
  }

  Widget _buildExploreView(BuildContext context) {
    final colors = context.pikoColors;
    final section = widget.state.exploreSection;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          height: 54,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.border)),
          ),
          child: Text(
            'Explore',
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(9, 8, 9, 0),
          child: Column(
            children: <Widget>[
              PikoNavigationRow(
                label: 'Communities',
                icon: LucideIcons.users,
                selected: section == WorkspaceExploreSection.communities,
                onPressed: () => widget.onSelectExploreSection?.call(
                  WorkspaceExploreSection.communities,
                ),
              ),
              const SizedBox(height: 3),
              PikoNavigationRow(
                label: 'Bots',
                icon: LucideIcons.bot,
                selected: section == WorkspaceExploreSection.bots,
                onPressed: () => widget.onSelectExploreSection?.call(
                  WorkspaceExploreSection.bots,
                ),
              ),
            ],
          ),
        ),
      ],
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
        ...serverMenuActions(
          server: server,
          isOwner: isOwner,
          isMuted: isMuted,
          canInvite: widget.state.hasPermission(server.id, 'create_invite'),
          canOpenSettings: canManage,
          eventsEnabled:
              widget.state.isDemo ||
              widget.state.isFeatureFlagEnabled(
                'server_events',
                serverId: server.id,
              ),
          onEvents: () => ServerEventsDialog.show(context, server),
          canChangeNickname: widget.state.hasPermission(
            server.id,
            'change_nickname',
          ),
          onChangeNickname: () => ServerNicknameDialog.show(context, server),
          onInvite: () =>
              InviteServerDialog.show(context: context, server: server),
          onMarkRead: () => widget.onMarkServerRead(server.id),
          onToggleMute: () => widget.onToggleServerMuted(server.id),
          onOpenSettings: () =>
              ServerSettingsDialog.show(context: context, server: server),
          onLeave: () => widget.onLeaveServer(server.id),
        ),
        const PikoMenuEntry.divider(),
        PikoMenuEntry(
          label: 'Hide Muted Channels',
          checked: widget.hideMutedChannels,
          onTap: () => widget.onToggleHideMutedChannels(server.id),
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
          icon: LucideIcons.star,
          onTap: () => widget.onToggleFavorite(channel.id),
        ),
        PikoMenuEntry(
          label: isMuted ? 'Unmute channel' : 'Mute channel',
          icon: isMuted ? LucideIcons.bellRing : LucideIcons.bellOff,
          onTap: () => widget.onToggleChannelMuted(channel.id),
        ),
        if (widget.developerMode) ...<PikoMenuEntry>[
          const PikoMenuEntry.divider(),
          PikoMenuEntry(
            label: 'Copy channel ID',
            icon: LucideIcons.badge,
            onTap: () => Clipboard.setData(ClipboardData(text: channel.id)),
          ),
        ],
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
        ServerLinksBar(
          links: server.links,
          onOpenLink: widget.onOpenExternalLink == null
              ? null
              : (url) => widget.onOpenExternalLink!(url, server.name),
        ),
        Expanded(child: _buildServerChannels(context, server.id)),
      ],
    );
  }

  Widget _buildDmsView(BuildContext context) {
    final colors = context.pikoColors;
    final dms = widget.state.filteredDmChannels;
    final pendingCount = widget.state.pendingFriendRequestCount;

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
        if (widget.onSelectFriends != null || widget.onOpenSavedNotes != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 2),
            child: Column(
              children: <Widget>[
                if (widget.onSelectFriends != null)
                  _ChannelRow(
                    label: 'Friends',
                    selected: widget.showingFriendsView,
                    unreadCount: pendingCount,
                    isVoice: false,
                    leading: Icon(
                      LucideIcons.users,
                      size: 16,
                      color: widget.showingFriendsView
                          ? colors.textPrimary
                          : colors.textSecondary,
                    ),
                    onTap: widget.onSelectFriends!,
                  ),
                if (widget.onOpenSavedNotes != null)
                  _ChannelRow(
                    label: 'Saved Notes',
                    selected: false,
                    unreadCount: 0,
                    isVoice: false,
                    leading: Icon(
                      LucideIcons.bookmark,
                      size: 16,
                      color: colors.textSecondary,
                    ),
                    onTap: widget.onOpenSavedNotes!,
                  ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 2),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'DIRECT MESSAGES',
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              if (widget.onCreateGroup != null)
                PikoIconButton(
                  icon: LucideIcons.plus,
                  tooltip: 'Create a group',
                  tooltipDirection: PikoTooltipDirection.right,
                  size: 22,
                  iconSize: 14,
                  onPressed: widget.onCreateGroup,
                ),
            ],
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
                    vertical: 4,
                  ),
                  itemCount: dms.length,
                  itemBuilder: (context, index) {
                    final channel = dms[index];
                    final isGroup = channel.kind == 'group';
                    final title = channel.resolveTitle(
                      widget.state.currentUserId,
                      widget.state.profiles,
                    );
                    final otherId = !isGroup
                        ? channel.memberIds
                              .where((id) => id != widget.state.currentUserId)
                              .firstOrNull
                        : null;
                    final otherProfile = otherId != null
                        ? widget.state.profiles[otherId]
                        : null;
                    final status = otherId != null
                        ? widget.state.presenceByUser[otherId]
                        : null;
                    final selected =
                        !widget.showingFriendsView &&
                        widget.state.activeChannelId == channel.id;
                    final groupIconUrl = isGroup
                        ? YapinMediaUrlBuilder.resolve(
                            'icons',
                            channel.iconPath,
                          )
                        : null;
                    return _ChannelRow(
                      label: title,
                      nameStyle: isGroup ? null : otherProfile?.nameStyle,
                      nameBanner: isGroup ? null : otherProfile?.nameBanner,
                      subtitle: isGroup
                          ? '${channel.memberIds.length} members'
                          : otherProfile?.customStatus,
                      emojisById: widget.state.emojisById,
                      isDmRow: true,
                      selected: selected,
                      unreadCount:
                          widget.state.unreadByChannel[channel.id] ?? 0,
                      isVoice: false,
                      leading: isGroup
                          ? (groupIconUrl != null
                                ? PikoAvatar(
                                    initials: extractInitials(
                                      title,
                                      fallback: 'G',
                                    ),
                                    imageUrl: groupIconUrl,
                                    radius: 14,
                                    cutoutColor: selected
                                        ? colors.activeItemBg
                                        : colors.sidebarBg,
                                  )
                                : Container(
                                    width: 28,
                                    height: 28,
                                    decoration: BoxDecoration(
                                      color: colors.composerBg,
                                      shape: BoxShape.circle,
                                    ),
                                    alignment: Alignment.center,
                                    child: Icon(
                                      LucideIcons.users,
                                      size: 14,
                                      color: colors.textSecondary,
                                    ),
                                  ))
                          : PikoAvatar(
                              initials:
                                  otherProfile?.initials ??
                                  extractInitials(
                                    title,
                                    fallback: '?',
                                    maxCount: 1,
                                  ),
                              imageUrl: YapinMediaUrlBuilder.resolve(
                                'avatars',
                                otherProfile?.avatarPath,
                              ),
                              tint: parseHexColor(otherProfile?.accentColor),
                              decoration: otherProfile?.avatarDeco,
                              radius: 14,
                              presenceStatus: status ?? 'off',
                              cutoutColor: selected
                                  ? colors.activeItemBg
                                  : colors.sidebarBg,
                            ),
                      onTap: () => widget.onSelectChannel(channel.id),
                      onSecondaryTapDown: isGroup
                          ? (d) => _openGroupMenu(
                              context,
                              channel,
                              d.globalPosition,
                            )
                          : (d) => _openChannelMenu(
                              context,
                              channel,
                              d.globalPosition,
                            ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  void _openGroupMenu(
    BuildContext context,
    YapinChannel channel,
    Offset position,
  ) {
    final isMuted = widget.state.mutedChannelIds.contains(channel.id);
    showPikoPopoverMenu(
      context: context,
      position: position,
      width: 224,
      entries: <PikoMenuEntry>[
        if (widget.onEditGroup != null)
          PikoMenuEntry(
            label: 'Edit group',
            icon: LucideIcons.pencil,
            onTap: () => widget.onEditGroup!(channel),
          ),
        if (widget.onAddGroupMembers != null)
          PikoMenuEntry(
            label: 'Add members',
            icon: LucideIcons.userPlus,
            onTap: () => widget.onAddGroupMembers!(channel),
          ),
        PikoMenuEntry(
          label: 'Mark as read',
          icon: LucideIcons.listChecks,
          onTap: () => widget.onMarkChannelRead(channel.id),
        ),
        PikoMenuEntry(
          label: isMuted ? 'Unmute group' : 'Mute group',
          icon: isMuted ? LucideIcons.bellRing : LucideIcons.bellOff,
          onTap: () => widget.onToggleChannelMuted(channel.id),
        ),
        if (widget.onLeaveGroup != null) ...<PikoMenuEntry>[
          const PikoMenuEntry.divider(),
          PikoMenuEntry(
            label: 'Leave group',
            icon: LucideIcons.logOut,
            isDanger: true,
            onTap: () => widget.onLeaveGroup!(channel.id),
          ),
        ],
        if (widget.developerMode) ...<PikoMenuEntry>[
          const PikoMenuEntry.divider(),
          PikoMenuEntry(
            label: 'Copy channel ID',
            icon: LucideIcons.badge,
            onTap: () => Clipboard.setData(ClipboardData(text: channel.id)),
          ),
        ],
      ],
    );
  }

  Widget _buildFavoritesView(BuildContext context) {
    final colors = context.pikoColors;
    final favs = widget.state.allChannels
        .where(
          (c) =>
              widget.favoriteChannelIds.contains(c.id) &&
              widget.state.canViewChannel(c),
        )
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

    final entries = <(ChannelCategory?, YapinChannel?, bool)>[
      for (final ch in uncategorized) (null, ch, false),
    ];
    for (final cat in categories) {
      final catChannels = channels
          .where((c) => c.categoryId == cat.id)
          .toList();
      if (catChannels.isEmpty) continue;
      final collapsed = _collapsedCategories.contains(cat.id);
      entries.add((cat, null, collapsed));
      if (!collapsed) {
        for (final ch in catChannels) {
          entries.add((null, ch, false));
        }
      }
    }

    return ListView.builder(
      addAutomaticKeepAlives: false,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final (cat, ch, collapsed) = entries[index];
        if (ch != null) return _serverChannelRow(ch);
        final category = cat!;
        return InkWell(
          borderRadius: BorderRadius.circular(5),
          onTap: () {
            setState(() {
              if (collapsed) {
                _collapsedCategories.remove(category.id);
              } else {
                _collapsedCategories.add(category.id);
              }
            });
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 12, 6, 4),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    category.name,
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
        );
      },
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
          Image(
            image: PikoImageCache.boundedNetworkProvider(
              bannerUrl,
              maxWidth: 512,
              maxHeight: 256,
            ),
            fit: BoxFit.cover,
            filterQuality: FilterQuality.low,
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
    this.isDmRow = false,
    this.emojisById = const <String, YapinEmoji>{},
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
  final bool isDmRow;
  final Map<String, YapinEmoji> emojisById;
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
    final rawBanner = widget.nameBanner?.trim() ?? '';
    final hasNameplate =
        PikoCosmeticsScope.of(context).effectiveNameplates &&
        rawBanner.isNotEmpty &&
        rawBanner.toLowerCase() != 'none';
    final minHeight = widget.isDmRow || widget.subtitle != null ? 42.0 : 32.0;

    final rowBody = Container(
      constraints: BoxConstraints(minHeight: minHeight),
      padding: EdgeInsets.symmetric(
        horizontal: 8,
        vertical: widget.isDmRow ? 5 : 4,
      ),
      decoration: hasNameplate
          ? null
          : BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(
                widget.isDmRow ? PikoRadii.md : PikoRadii.sm,
              ),
            ),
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
                    fontWeight: widget.selected || widget.unreadCount > 0
                        ? FontWeight.w600
                        : FontWeight.w500,
                    hoverUnderline: false,
                  )
                else
                  Text(
                    widget.label,
                    style: TextStyle(
                      color: fg,
                      fontSize: 13.5,
                      fontWeight: widget.selected || widget.unreadCount > 0
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                if (widget.subtitle != null && widget.subtitle!.isNotEmpty)
                  PikoRichText(
                    text: widget.subtitle!,
                    emojisById: widget.emojisById,
                    interactive: false,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    baseStyle: TextStyle(
                      color: colors.textMuted,
                      fontSize: 10.5,
                    ),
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
    );

    return Padding(
      padding: EdgeInsets.symmetric(vertical: widget.isDmRow ? 2 : 1),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onSecondaryTapDown: widget.onSecondaryTapDown,
          child: hasNameplate
              ? PikoNameplate(
                  value: rawBanner,
                  selected: widget.selected,
                  minHeight: minHeight,
                  padding: EdgeInsets.zero,
                  borderRadius: PikoRadii.md,
                  scrimColor: widget.selected
                      ? colors.activeItemBg
                      : colors.sidebarBg,
                  child: rowBody,
                )
              : rowBody,
        ),
      ),
    );
  }
}
