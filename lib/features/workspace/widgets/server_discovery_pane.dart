import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/bot.dart';
import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../ui/piko_ui.dart';
import '../workspace_state.dart';

class ServerDiscoveryPane extends StatefulWidget {
  const ServerDiscoveryPane({
    super.key,
    required this.servers,
    required this.loading,
    required this.query,
    required this.onQueryChanged,
    required this.onJoin,
    required this.onRefresh,
    this.section = WorkspaceExploreSection.communities,
    this.bots = const <YapinCommunityBot>[],
    this.loadingBots = false,
    this.onLoadBots,
    this.onBotQueryChanged,
    this.onLoadBotTargets,
    this.onAddBot,
  });

  final List<YapinServer> servers;
  final bool loading;
  final String query;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<String> onJoin;
  final VoidCallback onRefresh;
  final WorkspaceExploreSection section;
  final List<YapinCommunityBot> bots;
  final bool loadingBots;
  final void Function(String query, String category, String sort)? onLoadBots;
  final void Function(String query, String category, String sort)?
  onBotQueryChanged;
  final Future<List<YapinBotServerTarget>> Function(String botId)?
  onLoadBotTargets;
  final Future<String?> Function({
    required String botId,
    required String serverId,
  })?
  onAddBot;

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
  String _botQuery = '';
  String _botCategory = 'All';
  String _botSort = 'popular';
  late final TextEditingController _serverSearchController;
  late final TextEditingController _botSearchController;

  bool get _showBots => widget.section == WorkspaceExploreSection.bots;

  static const List<String> _botCategories = <String>[
    'All',
    'Moderation',
    'Fun',
    'Games',
    'Utility',
    'Music',
    'Economy',
    'Social',
    'AI',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    _serverSearchController = TextEditingController(text: widget.query);
    _botSearchController = TextEditingController();
  }

  @override
  void didUpdateWidget(covariant ServerDiscoveryPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query &&
        _serverSearchController.text != widget.query) {
      _serverSearchController.text = widget.query;
    }
  }

  @override
  void dispose() {
    _serverSearchController.dispose();
    _botSearchController.dispose();
    PikoImageCache.scheduleTrimKeepAlive();
    super.dispose();
  }

  void _loadBots() => widget.onLoadBots?.call(
    _botQuery,
    _botCategory == 'All' ? '' : _botCategory,
    _botSort,
  );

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

  Future<void> _openAddBot(YapinCommunityBot bot) async {
    final loadTargets = widget.onLoadBotTargets;
    final addBot = widget.onAddBot;
    if (loadTargets == null || addBot == null) return;
    List<YapinBotServerTarget> targets = const <YapinBotServerTarget>[];
    String? loadError;
    try {
      targets = await loadTargets(bot.id);
    } on Object catch (error) {
      loadError = error.toString();
    }
    if (!mounted) return;
    await showPikoDialog<void>(
      context: context,
      barrierLabel: 'Add bot to server',
      builder: (dialogContext) => _BotServerPicker(
        bot: bot,
        targets: targets,
        loadError: loadError,
        onAdd: (serverId) => addBot(botId: bot.id, serverId: serverId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final servers = _visibleServers;
    final visibleBots = widget.bots.where((bot) {
      final categoryMatch =
          _botCategory == 'All' || bot.category == _botCategory;
      final query = _botQuery.trim().toLowerCase();
      final queryMatch =
          query.isEmpty ||
          '${bot.name} ${bot.description} ${bot.ownerName} ${bot.category}'
              .toLowerCase()
              .contains(query);
      return categoryMatch && queryMatch;
    }).toList();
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
                        for (final category
                            in (_showBots
                                ? _botCategories
                                : _categories)) ...<Widget>[
                          if (category != _categories.first)
                            const SizedBox(width: 8),
                          _CategoryButton(
                            label: category,
                            selected: _showBots
                                ? _botCategory == category
                                : _activeCategory == category,
                            onPressed: () {
                              setState(() {
                                if (_showBots) {
                                  _botCategory = category;
                                } else {
                                  _activeCategory = category;
                                }
                              });
                              if (_showBots) {
                                _loadBots();
                              }
                            },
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
                    key: ValueKey<bool>(_showBots),
                    controller: _showBots
                        ? _botSearchController
                        : _serverSearchController,
                    hintText: _showBots ? 'Search bots' : 'Search communities',
                    prefixIcon: LucideIcons.search,
                    onChanged: (value) {
                      if (_showBots) {
                        setState(() => _botQuery = value);
                        widget.onBotQueryChanged?.call(
                          value,
                          _botCategory == 'All' ? '' : _botCategory,
                          _botSort,
                        );
                      } else {
                        widget.onQueryChanged(value);
                      }
                    },
                    onSubmitted: (_) =>
                        _showBots ? _loadBots() : widget.onRefresh(),
                  ),
                ),
                if (_showBots) ...<Widget>[
                  const SizedBox(width: 8),
                  PikoDropdown<String>(
                    value: _botSort,
                    items: const <String>['popular', 'new', 'name'],
                    width: 130,
                    labelBuilder: (value) => switch (value) {
                      'new' => 'Newest',
                      'name' => 'A to Z',
                      _ => 'Most used',
                    },
                    onChanged: (value) {
                      setState(() => _botSort = value);
                      _loadBots();
                    },
                  ),
                ] else ...<Widget>[
                  const SizedBox(width: 6),
                  PikoIconButton(
                    icon: LucideIcons.languages,
                    tooltip: 'Language filters unavailable',
                    onPressed: null,
                    size: 36,
                    iconSize: 20,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 22),
            Expanded(
              child: _showBots
                  ? widget.loadingBots
                        ? const Center(child: PikoSpinner())
                        : visibleBots.isEmpty
                        ? Center(
                            child: Text(
                              'No bots match this search.',
                              style: TextStyle(color: colors.textSecondary),
                            ),
                          )
                        : LayoutBuilder(
                            builder: (context, constraints) {
                              final columns = constraints.maxWidth >= 1220
                                  ? 3
                                  : constraints.maxWidth >= 790
                                  ? 2
                                  : 1;
                              return GridView.builder(
                                addAutomaticKeepAlives: false,
                                scrollCacheExtent:
                                    const ScrollCacheExtent.pixels(220),
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: columns,
                                      mainAxisSpacing: 12,
                                      crossAxisSpacing: 12,
                                      mainAxisExtent: 220,
                                    ),
                                itemCount: visibleBots.length,
                                itemBuilder: (context, index) =>
                                    _DiscoverBotCard(
                                      bot: visibleBots[index],
                                      onAdd: () =>
                                          _openAddBot(visibleBots[index]),
                                    ),
                              );
                            },
                          )
                  : widget.loading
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

class _DiscoverBotCard extends StatelessWidget {
  const _DiscoverBotCard({required this.bot, required this.onAdd});

  final YapinCommunityBot bot;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final avatarUrl = YapinMediaUrlBuilder.resolve('avatars', bot.avatarPath);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(PikoRadii.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              PikoServerIcon(
                initials: bot.name.isEmpty ? 'B' : bot.name[0].toUpperCase(),
                imageUrl: avatarUrl,
                size: 44,
                borderRadius: PikoRadii.md,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      bot.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'by ${bot.ownerName.isEmpty ? 'Yapin’ creator' : bot.ownerName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.textMuted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              PikoBadgePill(label: 'BOT'),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Text(
              bot.description.isEmpty ? 'No description yet.' : bot.description,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '${bot.category} · ${bot.serverCount} servers',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.textMuted, fontSize: 11),
                ),
              ),
              PikoButton(
                label: 'Add',
                size: PikoButtonSize.sm,
                variant: PikoButtonVariant.primary,
                onPressed: onAdd,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BotServerPicker extends StatefulWidget {
  const _BotServerPicker({
    required this.bot,
    required this.targets,
    required this.loadError,
    required this.onAdd,
  });

  final YapinCommunityBot bot;
  final List<YapinBotServerTarget> targets;
  final String? loadError;
  final Future<String?> Function(String serverId) onAdd;

  @override
  State<_BotServerPicker> createState() => _BotServerPickerState();
}

class _BotServerPickerState extends State<_BotServerPicker> {
  String? _addingServerId;
  String? _error;

  Future<void> _add(YapinBotServerTarget target) async {
    if (target.added || _addingServerId != null) return;
    setState(() {
      _addingServerId = target.id;
      _error = null;
    });
    final error = await widget.onAdd(target.id);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
      showPikoToast(
        context: context,
        message: '${widget.bot.name} added to ${target.name}.',
        variant: PikoToastVariant.success,
      );
      return;
    }
    setState(() {
      _addingServerId = null;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return PikoDialog(
      title: 'Add ${widget.bot.name}',
      subtitle: 'Choose a server you manage.',
      maxWidth: 520,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (widget.targets.isEmpty)
            widget.loadError == null
                ? Text(
                    'No servers are available. You need Manage Server permission to add a bot.',
                    style: TextStyle(color: colors.textSecondary, fontSize: 13),
                  )
                : PikoBanner(
                    variant: PikoBannerVariant.danger,
                    message: widget.loadError!,
                  )
          else
            for (final target in widget.targets)
              PikoSettingTile(
                title: target.name,
                description: target.added ? 'Already added' : null,
                trailing: target.added
                    ? PikoBadgePill(label: 'ADDED')
                    : PikoButton(
                        label: _addingServerId == target.id ? 'Adding…' : 'Add',
                        size: PikoButtonSize.sm,
                        onPressed: _addingServerId == null
                            ? () => _add(target)
                            : null,
                      ),
              ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 8),
            PikoBanner(variant: PikoBannerVariant.danger, message: _error!),
          ],
        ],
      ),
      actions: <Widget>[
        PikoButton(
          label: 'Close',
          variant: PikoButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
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
