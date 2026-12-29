import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/models/channel.dart';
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
      width: 248,
      decoration: BoxDecoration(
        color: colors.sidebarBg,
        border: Border(right: BorderSide(color: colors.border)),
      ),
      child: Column(
        children: <Widget>[
          Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.border)),
            ),
            child: Text(
              server?.name ?? 'Direct Messages',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
            child: SizedBox(
              height: 34,
              child: TextField(
                onChanged: widget.onFilterChanged,
                style: TextStyle(color: colors.textPrimary, fontSize: 12.5),
                decoration: InputDecoration(
                  hintText:
                      server == null ? 'Filter DMs...' : 'Filter channels...',
                  prefixIcon: Icon(
                    Icons.search,
                    size: 16,
                    color: colors.textMuted,
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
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
                    borderRadius: BorderRadius.circular(6),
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
                      padding: const EdgeInsets.fromLTRB(4, 12, 6, 4),
                      child: Row(
                        children: <Widget>[
                          Icon(
                            collapsed
                                ? Icons.chevron_right
                                : Icons.expand_more,
                            size: 14,
                            color: colors.textMuted,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              cat.name.toUpperCase(),
                              style: TextStyle(
                                color: colors.textMuted,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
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
    return _ChannelRow(
      label: channel.resolveTitle(
        widget.state.currentUserId,
        widget.state.profiles,
      ),
      selected: widget.state.activeChannelId == channel.id,
      unreadCount: widget.state.unreadByChannel[channel.id] ?? 0,
      isVoice: channel.isVoice,
      leading: Icon(
        channel.isVoice
            ? Icons.volume_up_rounded
            : (channel.isPrivate ? Icons.lock_outline : Icons.tag),
        size: 16,
        color: widget.state.activeChannelId == channel.id
            ? colors.textPrimary
            : colors.textMuted,
      ),
      onTap: () => widget.onSelectChannel(channel.id),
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
        borderRadius: BorderRadius.circular(7),
        onTap: onTap,
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: selected ? colors.activeItemBg : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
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
              if (isVoice)
                Text(
                  'SOON',
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  ),
                )
              else if (unreadCount > 0)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: colors.danger,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    unreadCount > 99 ? '99+' : '$unreadCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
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
      width: 24,
      height: 24,
      child: Stack(
        children: <Widget>[
          CircleAvatar(
            radius: 11,
            backgroundColor: colors.accentSoft,
            child: Text(
              initials,
              style: TextStyle(
                color: colors.accent,
                fontSize: 10.5,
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
    final rtLabel = switch (state.connectionState) {
      RealtimeConnectionState.connected =>
        state.isDemo ? 'Demo Live' : 'Connected',
      RealtimeConnectionState.connecting => 'Connecting…',
      RealtimeConnectionState.authenticating => 'Authenticating…',
      RealtimeConnectionState.reconnecting => 'Reconnecting…',
      RealtimeConnectionState.disconnected => 'Offline',
    };

    return Container(
      height: 58,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: colors.railBg.withValues(alpha: 0.45),
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: <Widget>[
          CircleAvatar(
            radius: 16,
            backgroundColor: colors.accent,
            child: Text(
              profile?.initials ?? 'P',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  profile?.effectiveName ?? 'Piko User',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Row(
                  children: <Widget>[
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: rtColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      rtLabel,
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
