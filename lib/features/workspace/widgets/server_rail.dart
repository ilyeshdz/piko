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
    required this.onOpenQuickSwitcher,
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
  final VoidCallback onOpenQuickSwitcher;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;

    return Container(
      width: 60,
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
              size: 18,
              color: navSection == WorkspaceNavSection.dms
                  ? Colors.white
                  : colors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          _RailTile(
            tooltip: 'Favorites',
            selected: navSection == WorkspaceNavSection.favorites,
            unreadCount: 0,
            onTap: onSelectFavorites,
            badgeText: favoriteCount > 0 ? '$favoriteCount' : null,
            child: Icon(
              Icons.star_rounded,
              size: 20,
              color: navSection == WorkspaceNavSection.favorites
                  ? Colors.white
                  : colors.textSecondary,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
                  selected: selected,
                  unreadCount: unreadForServer(server.id),
                  onTap: () => onSelectServer(server.id),
                  child: iconUrl != null
                      ? ClipRRect(
                          borderRadius:
                              BorderRadius.circular(selected ? 12 : 20),
                          child: Image.network(
                            iconUrl,
                            width: 40,
                            height: 40,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Center(
                              child: Text(
                                server.initials,
                                style: TextStyle(
                                  color: selected
                                      ? Colors.white
                                      : colors.textPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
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
                              fontSize: 13,
                            ),
                          ),
                        ),
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          PikoIconButton(
            icon: Icons.search_rounded,
            tooltip: 'Quick switcher',
            shortcuts: const <String>['⌘', 'K'],
            size: 34,
            iconSize: 17,
            onPressed: onOpenQuickSwitcher,
          ),
          if (isDemo) ...<Widget>[
            const SizedBox(height: 4),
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
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _RailTile extends StatelessWidget {
  const _RailTile({
    required this.tooltip,
    required this.selected,
    required this.unreadCount,
    required this.onTap,
    required this.child,
    this.badgeText,
  });

  final String tooltip;
  final bool selected;
  final int unreadCount;
  final VoidCallback onTap;
  final Widget child;
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;

    return PikoTooltip(
      label: tooltip,
      preferAbove: false,
      child: SizedBox(
        height: 40,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Positioned(
              left: 0,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: 4,
                height: selected ? 30 : (unreadCount > 0 ? 8 : 0),
                decoration: BoxDecoration(
                  color: selected ? Colors.white : colors.textSecondary,
                  borderRadius: const BorderRadius.horizontal(
                    right: Radius.circular(4),
                  ),
                ),
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(selected ? 12 : 20),
              onTap: onTap,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: selected ? colors.accent : colors.composerBg,
                  borderRadius: BorderRadius.circular(selected ? 12 : 20),
                ),
                child: child,
              ),
            ),
            if (unreadCount > 0 && !selected)
              Positioned(
                right: 7,
                bottom: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: colors.railBg, width: 1.5),
                  ),
                  child: PikoUnreadBadge(count: unreadCount),
                ),
              )
            else if (badgeText != null && !selected)
              Positioned(
                right: 7,
                bottom: 0,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(
                    color: colors.surfaceElevated,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: colors.borderStrong),
                  ),
                  child: Text(
                    badgeText!,
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: 8.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
