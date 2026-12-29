import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/models/channel.dart';
import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../core/realtime/realtime_models.dart';
import '../workspace_state.dart';

class ChannelSidebar extends StatefulWidget {
  const ChannelSidebar({
    super.key,
    required this.state,
    required this.onSelectChannel,
    required this.onFilterChanged,
  });

  final WorkspaceState state;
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
    final server = state.activeServer;

    return Container(
      width: 244,
      decoration: BoxDecoration(
        color: colors.sidebarBg,
        border: Border(right: BorderSide(color: colors.border)),
      ),
      child: Column(
        children: <Widget>[
          if (server != null)
            _ServerBannerHeader(server: server)
          else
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
          if (server == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
              child: SizedBox(
                height: 30,
                child: TextField(
                  onChanged: widget.onFilterChanged,
                  style: TextStyle(color: colors.textPrimary, fontSize: 12.5),
                  decoration: InputDecoration(
                    hintText: 'Find a conversation',
                    fillColor: colors.searchBg,
                    prefixIcon: Icon(
                      Icons.search,
                      size: 15,
                      color: colors.textMuted,
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                ),
              ),
            ),
          Expanded(
            child: server == null
                ? _buildDmList(context)
                : _buildServerChannels(context, server.id),
          ),
          _UserFooter(state: state),
        ],
      ),
    );
  }

  Widget _buildDmList(BuildContext context) {
    final dms = widget.state.filteredDmChannels;
    if (dms.isEmpty) {
      return Center(
        child: Text(
          'No direct messages',
          style: TextStyle(color: context.pikoColors.textMuted, fontSize: 13),
        ),
      );
    }

    return ListView.builder(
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
        final status =
            otherId != null ? widget.state.presenceByUser[otherId] : null;
        return _ChannelRow(
          label: title,
          selected: widget.state.activeChannelId == channel.id,
          unreadCount: widget.state.unreadByChannel[channel.id] ?? 0,
          isVoice: false,
          leading: _PresenceAvatarMini(
            initials: title.isNotEmpty ? title[0].toUpperCase() : '?',
            status: status,
          ),
          onTap: () => widget.onSelectChannel(channel.id),
        );
      },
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
    final bannerUrl =
        YapinMediaUrlBuilder.resolve('banners', server.bannerPath);

    return SizedBox(
      height: 122,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          if (bannerUrl != null)
            Image.network(
              bannerUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const _GradientServerBanner(),
            )
          else
            const _GradientServerBanner(),
          // Subtle bottom vignette + centered server monogram
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  Colors.black.withValues(alpha: 0.35),
                  Colors.black.withValues(alpha: 0.05),
                  Colors.black.withValues(alpha: 0.32),
                ],
              ),
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.only(top: 18),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 34,
                    height: 34,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        server.initials,
                        style: const TextStyle(
                          color: Color(0xFF14184D),
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Flexible(
                    child: Text(
                      server.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Top overlay bar
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 44,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.verified_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      server.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: Colors.white,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GradientServerBanner extends StatelessWidget {
  const _GradientServerBanner();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color(0xFF182266),
            Color(0xFF3342BA),
            Color(0xFF161D59),
          ],
        ),
      ),
    );
  }
}

class _ChannelRow extends StatelessWidget {
  const _ChannelRow({
    required this.label,
    required this.selected,
    required this.unreadCount,
    required this.isVoice,
    required this.leading,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final int unreadCount;
  final bool isVoice;
  final Widget leading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: selected ? colors.activeItemBg : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: <Widget>[
              leading,
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: selected || unreadCount > 0
                        ? colors.textPrimary
                        : colors.textSecondary,
                    fontSize: 13.5,
                    fontWeight: selected || unreadCount > 0
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (selected)
                Icon(
                  Icons.person_add_alt_1_outlined,
                  size: 14,
                  color: colors.textMuted,
                )
              else if (isVoice)
                Text(
                  'SOON',
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                )
              else if (unreadCount > 0)
                Container(
                  constraints: const BoxConstraints(minWidth: 16),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.danger,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    unreadCount > 99 ? '99+' : '$unreadCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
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

class _PresenceAvatarMini extends StatelessWidget {
  const _PresenceAvatarMini({
    required this.initials,
    this.status,
  });

  final String initials;
  final String? status;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return SizedBox(
      width: 22,
      height: 22,
      child: Stack(
        children: <Widget>[
          CircleAvatar(
            radius: 10,
            backgroundColor: colors.accentSoft,
            child: Text(
              initials,
              style: TextStyle(
                color: colors.accent,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: colors.presenceColor(status),
                shape: BoxShape.circle,
                border: Border.all(color: colors.sidebarBg, width: 1.5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UserFooter extends StatelessWidget {
  const _UserFooter({required this.state});

  final WorkspaceState state;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final profile = state.currentProfile;
    final rtColor = switch (state.connectionState) {
      RealtimeConnectionState.connected => colors.online,
      RealtimeConnectionState.connecting ||
      RealtimeConnectionState.authenticating ||
      RealtimeConnectionState.reconnecting =>
        colors.idle,
      RealtimeConnectionState.disconnected => colors.offline,
    };

    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: colors.footerBg,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 32,
            height: 32,
            child: Stack(
              children: <Widget>[
                CircleAvatar(
                  radius: 15,
                  backgroundColor: colors.accent,
                  child: Text(
                    profile?.initials ?? 'P',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: rtColor,
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.footerBg, width: 2),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  profile?.effectiveName ?? 'Piko User',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  profile?.customStatus ??
                      (state.isDemo ? 'Demo workspace' : 'Connected'),
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: 11,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Icon(Icons.mic_rounded, size: 17, color: colors.textMuted),
          const SizedBox(width: 10),
          Icon(Icons.volume_up_rounded, size: 17, color: colors.textMuted),
          const SizedBox(width: 10),
          Icon(Icons.settings_rounded, size: 17, color: colors.textMuted),
        ],
      ),
    );
  }
}
