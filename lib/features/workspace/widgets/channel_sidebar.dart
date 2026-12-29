import 'package:material_ui/material_ui.dart';

import '../../../core/models/channel.dart';
import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../ui/piko_ui.dart';
import '../workspace_state.dart';
import 'message_formatters.dart';
import 'server_rail.dart';

class ChannelSidebar extends StatefulWidget {
  const ChannelSidebar({
    super.key,
    required this.state,
    required this.favoriteChannelIds,
    required this.onSelectChannel,
    required this.onFilterChanged,
  });

  final WorkspaceState state;
  final Set<String> favoriteChannelIds;
  final ValueChanged<String> onSelectChannel;
  final ValueChanged<String> onFilterChanged;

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
        WorkspaceNavSection.server => _buildServerView(context, state.activeServer),
        WorkspaceNavSection.dms => _buildDmsView(context),
        WorkspaceNavSection.favorites => _buildFavoritesView(context),
      },
    );
  }

  Widget _buildServerView(BuildContext context, YapinServer? server) {
    if (server == null) {
      return _buildDmsView(context);
    }
    return Column(
      children: <Widget>[
        _ServerBannerHeader(server: server),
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
            prefixIcon: Icons.search_rounded,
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
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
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
                      subtitle: otherProfile?.customStatus,
                      selected: widget.state.activeChannelId == channel.id,
                      unreadCount:
                          widget.state.unreadByChannel[channel.id] ?? 0,
                      isVoice: false,
                      leading: PikoAvatar(
                        initials: otherProfile?.initials ??
                            (title.isNotEmpty ? title[0].toUpperCase() : '?'),
                        imageUrl: YapinMediaUrlBuilder.resolve(
                          'avatars',
                          otherProfile?.avatarPath,
                        ),
                        tint: parseHexColor(otherProfile?.accentColor),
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
              Icon(Icons.star_rounded, size: 17, color: colors.idle),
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
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  itemCount: favs.length,
                  itemBuilder: (context, index) {
                    final channel = favs[index];
                    final serverLabel =
                        widget.state.serverNameFor(channel.serverId);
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
                      leading: Icon(
                        channel.isDm ? Icons.alternate_email : Icons.tag,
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
    final channels = widget.state.channelsForServer(serverId);
    final categories = widget.state.categoriesForServer(serverId);
    final uncategorized =
        channels.where((c) => c.categoryId == null).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
      children: <Widget>[
        for (final ch in uncategorized) _serverChannelRow(ch),
        for (final cat in categories) ...<Widget>[
          Builder(
            builder: (context) {
              final catChannels =
                  channels.where((c) => c.categoryId == cat.id).toList();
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
                                ? Icons.chevron_right
                                : Icons.expand_more,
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
    final isAnnouncement =
        channel.name == 'announcements' || channel.name == 'welcome';

    return _ChannelRow(
      label: channel.resolveTitle(
        widget.state.currentUserId,
        widget.state.profiles,
      ),
      selected: selected,
      unreadCount: unread,
      isVoice: channel.isVoice,
      leading: Icon(
        channel.isVoice
            ? Icons.volume_up_rounded
            : channel.isPrivate
                ? Icons.lock_outline
                : isAnnouncement
                    ? Icons.campaign_rounded
                    : Icons.tag,
        size: 17,
        color: selected
            ? colors.textPrimary
            : (unread > 0 ? colors.textSecondary : colors.textMuted),
      ),
      onTap: () => widget.onSelectChannel(channel.id),
    );
  }
}

class _ServerBannerHeader extends StatelessWidget {
  const _ServerBannerHeader({required this.server});

  final YapinServer server;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final bannerUrl =
        YapinMediaUrlBuilder.resolve('banners', server.bannerPath);

    final headerRow = Container(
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
                color: bannerUrl != null ? Colors.white : colors.textPrimary,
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
            Icons.keyboard_arrow_down_rounded,
            size: 18,
            color: bannerUrl != null ? Colors.white : colors.textSecondary,
          ),
        ],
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
            fit: BoxFit.cover,
            alignment: Alignment(alignX, alignY),
            errorBuilder: (_, _, _) => Container(color: colors.surfaceElevated),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  Color(0x8C000000),
                  Color(0x00000000),
                ],
                stops: <double>[0.0, 0.62],
              ),
            ),
          ),
          Align(
            alignment: Alignment.topCenter,
            child: headerRow,
          ),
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
    required this.leading,
    required this.onTap,
  });

  final String label;
  final String? subtitle;
  final bool selected;
  final int unreadCount;
  final bool isVoice;
  final Widget leading;
  final VoidCallback onTap;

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
        : colors.textSecondary;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            height: widget.subtitle != null ? 42 : 32,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(PikoRadii.sm),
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
                      Text(
                        widget.label,
                        style: TextStyle(
                          color: fg,
                          fontSize: 13.5,
                          fontWeight:
                              widget.selected || widget.unreadCount > 0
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
                if (widget.selected)
                  Icon(
                    Icons.person_add_alt_1_outlined,
                    size: 14,
                    color: colors.textMuted,
                  )
                else if (widget.isVoice)
                  Text(
                    'SOON',
                    style: TextStyle(
                      color: colors.textMuted,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                    ),
                  )
                else if (widget.unreadCount > 0)
                  PikoUnreadBadge(count: widget.unreadCount),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
