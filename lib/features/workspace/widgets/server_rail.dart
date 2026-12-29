import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';

class ServerRail extends StatelessWidget {
  const ServerRail({
    super.key,
    required this.servers,
    required this.activeServerId,
    required this.unreadForServer,
    required this.unreadForDms,
    required this.isDemo,
    required this.isDarkMode,
    required this.onSelectServer,
    required this.onToggleTheme,
    required this.onSignOut,
  });

  final List<YapinServer> servers;
  final String? activeServerId;
  final int Function(String serverId) unreadForServer;
  final int unreadForDms;
  final bool isDemo;
  final bool isDarkMode;
  final ValueChanged<String?> onSelectServer;
  final VoidCallback onToggleTheme;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;

    return Container(
      width: 68,
      decoration: BoxDecoration(
        color: colors.railBg,
        border: Border(right: BorderSide(color: colors.border)),
      ),
      child: Column(
        children: <Widget>[
          const SizedBox(height: 12),
          _RailTile(
            tooltip: 'Direct Messages',
            selected: activeServerId == null,
            unreadCount: unreadForDms,
            onTap: () => onSelectServer(null),
            child: Icon(
              Icons.chat_bubble_rounded,
              size: 20,
              color: activeServerId == null
                  ? Colors.white
                  : colors.textSecondary,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            child: Divider(height: 1, color: colors.border),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 2),
              itemCount: servers.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final server = servers[index];
                final selected = activeServerId == server.id;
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
                              BorderRadius.circular(selected ? 14 : 22),
                          child: Image.network(
                            iconUrl,
                            width: 44,
                            height: 44,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Center(
                              child: Text(
                                server.initials,
                                style: TextStyle(
                                  color: selected
                                      ? Colors.white
                                      : colors.textPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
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
                              fontSize: 14,
                            ),
                          ),
                        ),
                );
              },
            ),
          ),
          if (isDemo)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Tooltip(
                message: 'Running with local demo data',
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: colors.accentSoft,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: colors.accent.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    'DEMO',
                    style: TextStyle(
                      color: colors.accent,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
            ),
          IconButton(
            tooltip: isDarkMode ? 'Light theme' : 'Dark theme',
            onPressed: onToggleTheme,
            icon: Icon(
              isDarkMode
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
              size: 19,
              color: colors.textSecondary,
            ),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: onSignOut,
            icon: Icon(
              Icons.logout_rounded,
              size: 19,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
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
  });

  final String tooltip;
  final bool selected;
  final int unreadCount;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;

    return Tooltip(
      message: tooltip,
      child: SizedBox(
        height: 44,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Positioned(
              left: 0,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 4,
                height: selected ? 30 : (unreadCount > 0 ? 10 : 0),
                decoration: BoxDecoration(
                  color: colors.accent,
                  borderRadius: const BorderRadius.horizontal(
                    right: Radius.circular(4),
                  ),
                ),
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(selected ? 14 : 22),
              onTap: onTap,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: selected ? colors.accent : colors.composerBg,
                  borderRadius: BorderRadius.circular(selected ? 14 : 22),
                  border: Border.all(
                    color: selected ? colors.accent : colors.border,
                  ),
                ),
                child: child,
              ),
            ),
            if (unreadCount > 0 && !selected)
              Positioned(
                right: 9,
                bottom: 0,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: colors.danger,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: colors.railBg, width: 1.5),
                  ),
                  child: Text(
                    unreadCount > 99 ? '99+' : '$unreadCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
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
