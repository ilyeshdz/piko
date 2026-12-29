import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../ui/piko_ui.dart';

class ServerDiscoveryPane extends StatelessWidget {
  const ServerDiscoveryPane({
    super.key,
    required this.servers,
    required this.loading,
    required this.query,
    required this.onQueryChanged,
    required this.onJoin,
    required this.onCreate,
    required this.onRefresh,
  });

  final List<YapinServer> servers;
  final bool loading;
  final String query;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<String> onJoin;
  final VoidCallback onCreate;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return ColoredBox(
      color: colors.chatBg,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Discover',
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 26,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Find a community, or start one of your own.',
                            style: TextStyle(color: colors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    PikoButton(
                      label: 'Create a server',
                      icon: LucideIcons.plus,
                      onPressed: onCreate,
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: 420,
                  child: PikoInput(
                    hintText: 'Search public servers',
                    prefixIcon: LucideIcons.search,
                    onChanged: onQueryChanged,
                    onSubmitted: (_) => onRefresh(),
                  ),
                ),
                const SizedBox(height: 18),
                Expanded(
                  child: loading
                      ? const Center(child: PikoSpinner())
                      : servers.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                LucideIcons.compass,
                                size: 32,
                                color: colors.textMuted,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                query.isEmpty
                                    ? 'No public servers yet'
                                    : 'No servers match that search',
                                style: TextStyle(color: colors.textSecondary),
                              ),
                            ],
                          ),
                        )
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            final columns = constraints.maxWidth > 680 ? 2 : 1;
                            final width =
                                (constraints.maxWidth - (columns - 1) * 14) /
                                columns;
                            return SingleChildScrollView(
                              child: Wrap(
                                spacing: 14,
                                runSpacing: 14,
                                children: <Widget>[
                                  for (final server in servers)
                                    SizedBox(
                                      width: width,
                                      child: _DiscoverServerCard(
                                        server: server,
                                        onJoin: () => onJoin(server.id),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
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

class _DiscoverServerCard extends StatelessWidget {
  const _DiscoverServerCard({required this.server, required this.onJoin});

  final YapinServer server;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final iconUrl = YapinMediaUrlBuilder.resolve('icons', server.iconPath);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(PikoRadii.lg),
      ),
      child: Row(
        children: <Widget>[
          PikoServerIcon(
            initials: server.initials,
            imageUrl: iconUrl,
            size: 54,
            borderRadius: PikoRadii.md,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  server.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  server.description.isEmpty
                      ? 'A public Yapin’ community.'
                      : server.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.textSecondary, fontSize: 12.5),
                ),
                const SizedBox(height: 8),
                Text(
                  '${server.memberCount} members',
                  style: TextStyle(color: colors.textMuted, fontSize: 11.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          PikoButton(label: 'Join', size: PikoButtonSize.sm, onPressed: onJoin),
        ],
      ),
    );
  }
}
