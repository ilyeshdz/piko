import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../ui/piko_ui.dart';

class ServerDiscoveryPane extends StatefulWidget {
  const ServerDiscoveryPane({
    super.key,
    required this.servers,
    required this.loading,
    required this.query,
    required this.onQueryChanged,
    required this.onJoin,
    required this.onRefresh,
  });

  final List<YapinServer> servers;
  final bool loading;
  final String query;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<String> onJoin;
  final VoidCallback onRefresh;

  @override
  State<ServerDiscoveryPane> createState() => _ServerDiscoveryPaneState();
}

class _ServerDiscoveryPaneState extends State<ServerDiscoveryPane> {
  static const List<String> _categories = <String>[
    'All',
    'Gaming',
    'Music',
    'Entertainment',
    'Education',
    'Science & technology',
    'Streamers, video makers and more',
  ];

  String _activeCategory = 'All';

  @override
  void dispose() {
    PikoImageCache.scheduleTrimKeepAlive();
    super.dispose();
  }

  List<YapinServer> get _visibleServers {
    if (_activeCategory == 'All') return widget.servers;
    final terms = switch (_activeCategory) {
      'Gaming' => const <String>['game', 'gaming', 'gamer', 'esport', 'coop'],
      'Music' => const <String>['music', 'song', 'audio', 'band', 'artist'],
      'Entertainment' => const <String>[
        'entertainment',
        'anime',
        'movie',
        'show',
        'fun',
      ],
      'Education' => const <String>[
        'education',
        'study',
        'school',
        'learn',
        'class',
      ],
      'Science & technology' => const <String>[
        'science',
        'technology',
        'tech',
        'code',
        'programming',
        'linux',
      ],
      _ => const <String>['stream', 'creator', 'video', 'twitch', 'youtube'],
    };
    return widget.servers.where((server) {
      final searchable =
          '${server.tag ?? ''} ${server.name} ${server.description}'
              .toLowerCase()
              .replaceAll(RegExp(r'[^a-z0-9]'), '');
      return terms.any(searchable.contains);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final servers = _visibleServers;
    return ColoredBox(
      color: colors.chatBg,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(26, 18, 26, 24),
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        for (final category in _categories) ...<Widget>[
                          if (category != _categories.first)
                            const SizedBox(width: 8),
                          _CategoryButton(
                            label: category,
                            selected: _activeCategory == category,
                            onPressed: () =>
                                setState(() => _activeCategory = category),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                SizedBox(
                  width: 280,
                  child: PikoInput(
                    hintText: 'Search communities',
                    prefixIcon: LucideIcons.search,
                    onChanged: widget.onQueryChanged,
                    onSubmitted: (_) => widget.onRefresh(),
                  ),
                ),
                const SizedBox(width: 6),
                PikoIconButton(
                  icon: LucideIcons.languages,
                  tooltip: 'Language filters unavailable',
                  onPressed: null,
                  size: 36,
                  iconSize: 20,
                ),
              ],
            ),
            const SizedBox(height: 22),
            Expanded(
              child: widget.loading
                  ? const Center(child: PikoSpinner())
                  : servers.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            LucideIcons.compass,
                            size: 34,
                            color: colors.textMuted,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            widget.query.isNotEmpty
                                ? 'No communities match your search'
                                : 'No communities in this category yet',
                            style: TextStyle(color: colors.textSecondary),
                          ),
                        ],
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final columns = constraints.maxWidth >= 1220
                            ? 3
                            : constraints.maxWidth >= 790
                            ? 2
                            : 1;
                        const gap = 16.0;
                        return GridView.builder(
                          addAutomaticKeepAlives: false,
                          scrollCacheExtent: const ScrollCacheExtent.pixels(
                            260,
                          ),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: columns,
                                mainAxisSpacing: gap,
                                crossAxisSpacing: gap,
                                mainAxisExtent: 356,
                              ),
                          itemCount: servers.length,
                          itemBuilder: (context, index) {
                            final server = servers[index];
                            return _DiscoverServerCard(
                              server: server,
                              onJoin: () => widget.onJoin(server.id),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryButton extends StatelessWidget {
  const _CategoryButton({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: PikoButton(
      label: label,
      size: PikoButtonSize.sm,
      variant: selected ? PikoButtonVariant.secondary : PikoButtonVariant.ghost,
      onPressed: onPressed,
    ),
  );
}

class _DiscoverServerCard extends StatelessWidget {
  const _DiscoverServerCard({required this.server, required this.onJoin});

  final YapinServer server;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final iconUrl = YapinMediaUrlBuilder.resolve('icons', server.iconPath);
    final bannerUrl = YapinMediaUrlBuilder.resolve(
      'banners',
      server.bannerPath,
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.chatBg,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(PikoRadii.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              SizedBox(
                width: double.infinity,
                height: 150,
                child: bannerUrl == null
                    ? DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: <Color>[
                              colors.accent.withValues(alpha: 0.42),
                              colors.activeItemBg,
                              colors.surfaceElevated,
                            ],
                          ),
                        ),
                        child: Icon(
                          LucideIcons.sparkles,
                          color: colors.textPrimary.withValues(alpha: 0.65),
                          size: 36,
                        ),
                      )
                    : PikoMediaImage(
                        url: bannerUrl,
                        width: double.infinity,
                        height: 150,
                        fit: BoxFit.cover,
                        cacheWidth: 512,
                        cacheHeight: 256,
                        errorWidget: DecoratedBox(
                          decoration: BoxDecoration(color: colors.activeItemBg),
                        ),
                      ),
              ),
              Positioned(
                left: 16,
                bottom: -27,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: colors.chatBg,
                    shape: BoxShape.circle,
                  ),
                  child: PikoServerIcon(
                    initials: server.initials,
                    imageUrl: iconUrl,
                    size: 58,
                    borderRadius: 29,
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 36, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        server.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (server.isPartner) ...<Widget>[
                      const SizedBox(width: 8),
                      const PartnerHomeBadge(),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 60,
                  child: Text(
                    server.description.isEmpty
                        ? 'A public Yapin’ community.'
                        : server.description,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: 13.5,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: colors.border),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
            child: Row(
              children: <Widget>[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: colors.accent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    server.discoverable ? 'Discoverable' : 'Community',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: colors.textSecondary, fontSize: 12),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(LucideIcons.users, size: 13, color: colors.textMuted),
                const SizedBox(width: 5),
                Text(
                  '${server.memberCount} members',
                  style: TextStyle(color: colors.textSecondary, fontSize: 12),
                ),
                const SizedBox(width: 10),
                PikoButton(
                  label: 'Join',
                  size: PikoButtonSize.sm,
                  onPressed: onJoin,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
