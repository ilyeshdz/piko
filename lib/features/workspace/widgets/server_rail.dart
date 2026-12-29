import 'package:material_ui/material_ui.dart';

import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../ui/piko_ui.dart';
import '../workspace_state.dart';

class ServerRail extends StatelessWidget {
  const ServerRail({
    super.key,
    required this.servers,
    required this.navSection,
    required this.activeServerId,
    required this.unreadForServer,
    required this.unreadForDms,
    required this.favoriteCount,
    required this.isDemo,
    required this.onSelectDms,
    required this.onSelectFavorites,
    required this.onSelectServer,
  });

  final List<YapinServer> servers;
  final WorkspaceNavSection navSection;
  final String? activeServerId;
  final int Function(String serverId) unreadForServer;
  final int unreadForDms;
  final int favoriteCount;
  final bool isDemo;
  final VoidCallback onSelectDms;
  final VoidCallback onSelectFavorites;
  final ValueChanged<String> onSelectServer;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;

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
              itemCount: servers.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final server = servers[index];
                final selected = navSection == WorkspaceNavSection.server &&
                    activeServerId == server.id;
                final iconUrl =
                    YapinMediaUrlBuilder.resolve('icons', server.iconPath);
                return _RailTile(
                  tooltip: server.name,
                  tooltipLeading:
                      server.isPartner ? const PartnerHomeBadge() : null,
                  selected: selected,
                  unreadCount: unreadForServer(server.id),
                  onTap: () => onSelectServer(server.id),
                  child: iconUrl != null
                      ? ClipRRect(
                          borderRadius:
                              BorderRadius.circular(selected ? 13 : 21),
                          child: Image.network(
                            iconUrl,
                            width: 42,
                            height: 42,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Center(
                              child: Text(
                                server.initials,
                                style: TextStyle(
                                  color: selected
                                      ? Colors.white
                                      : colors.textPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                          ),
                        )
                      : Center(
                          child: Text(
                            server.initials,
                            style: TextStyle(
                              color:
                                  selected ? Colors.white : colors.textPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                );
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
          Icon(Icons.home_rounded, size: size * 0.56, color: const Color(0xFF1A1D24)),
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
  });

  final String tooltip;
  final Widget? tooltipLeading;
  final bool selected;
  final int unreadCount;
  final VoidCallback onTap;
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
                    color: widget.selected ? Colors.white : colors.textSecondary,
                    borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(4),
                    ),
                  ),
                ),
              ),
              GestureDetector(
                onTap: widget.onTap,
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
                        borderRadius: BorderRadius.circular(9),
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
