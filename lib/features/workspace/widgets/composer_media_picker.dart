import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';

import '../../../core/models/emoji.dart';
import '../../../core/models/media_picker.dart';
import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../ui/piko_ui.dart';

enum MediaPickerTab { gifs, favorites, stickers, emojis }

/// Compact Discord-style picker shared by the composer and reaction popovers.
class ComposerMediaPicker extends StatefulWidget {
  const ComposerMediaPicker({
    super.key,
    required this.userId,
    required this.initialTab,
    required this.emojis,
    required this.onLoadStickers,
    required this.onSearchGifs,
    required this.onInsertText,
    required this.onSendMedia,
    required this.onClose,
    this.onOpenExternalLink,
    this.emojisOnly = false,
    this.servers = const <YapinServer>[],
    this.superReaction = false,
    this.showSuperReactionToggle = false,
    this.onSuperReactionChanged,
  });

  final String userId;
  final MediaPickerTab initialTab;
  final Map<String, YapinEmoji> emojis;
  final Future<List<YapinSticker>> Function() onLoadStickers;
  final Future<List<YapinGif>> Function(String query) onSearchGifs;
  final ValueChanged<String> onInsertText;
  final ValueChanged<String> onSendMedia;
  final VoidCallback onClose;
  final ValueChanged<String>? onOpenExternalLink;
  final bool emojisOnly;
  final List<YapinServer> servers;
  final bool superReaction;
  final bool showSuperReactionToggle;
  final ValueChanged<bool>? onSuperReactionChanged;

  @override
  State<ComposerMediaPicker> createState() => ComposerMediaPickerState();
}

class ComposerMediaPickerState extends State<ComposerMediaPicker> {
  static const List<String> _gifCategories = <String>[
    'Trending',
    'Reactions',
    'Animals',
    'Celebration',
    'Love',
    'Work',
  ];

  static const double _railWidth = 46;
  static const double _sectionHeaderHeight = 30;
  static const double _sectionBottomGap = 8;
  static const double _gridHorizontalPadding = 10;
  static const double _emojiCell = 40;
  static const double _emojiGap = 4;
  static const double _stickerCell = 88;
  static const double _stickerGap = 6;
  static const double _favoriteCell = 96;
  static const double _favoriteGap = 8;
  static const List<String> _fallbackFrequentEmojis = <String>[
    '👍',
    '❤️',
    '😂',
    '🔥',
    '🎉',
    '😢',
    '🥰',
    '👀',
  ];
  static const List<MediaPickerTab> _tabOrder = <MediaPickerTab>[
    MediaPickerTab.emojis,
    MediaPickerTab.stickers,
    MediaPickerTab.gifs,
    MediaPickerTab.favorites,
  ];

  static Iterable<(String, String)> get emojiAutocompleteCatalog =>
      kPikoEmojiSections.expand((section) => section.$2);

  late MediaPickerTab _tab;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final ScrollController _scrollController = ScrollController();
  final ValueNotifier<_PickerEntry?> _hoveredEntry =
      ValueNotifier<_PickerEntry?>(null);
  final ValueNotifier<String?> _selectedRailNotifier = ValueNotifier<String?>(
    null,
  );
  final List<_PickerEntry> _favorites = <_PickerEntry>[];
  final Map<String, _UsageRecord> _usage = <String, _UsageRecord>{};
  final Map<String, YapinGif> _gifCategoryPreviews = <String, YapinGif>{};
  final Set<String> _collapsedSections = <String>{};
  late List<YapinEmoji> _emojiList;
  late Map<String, YapinEmoji> _emojiById;
  List<_PickerSection>? _sectionsCache;
  MediaPickerTab? _sectionsCacheTab;
  List<YapinSticker> _stickers = const <YapinSticker>[];
  List<YapinGif> _gifs = const <YapinGif>[];
  Timer? _searchDebounce;
  Future<void>? _favoritesLoad;
  int _gifSearchSerial = 0;
  bool _favoritesLoaded = false;
  bool _usageLoaded = false;
  bool _stickersLoading = false;
  bool _gifLoading = false;
  String? _gifError;
  Map<String, double> _sectionOffsets = const <String, double>{};
  bool _suppressScrollSync = false;

  String get _favoriteKey => 'piko_media_favorites_${widget.userId}';
  String get _legacyPinnedKey => 'piko_media_pinned_emojis_${widget.userId}';
  String get _usageKey => 'piko_media_usage_${widget.userId}';

  @override
  void initState() {
    super.initState();
    _emojiList = widget.emojis.values.toList(growable: false);
    _emojiById = widget.emojis;
    _tab = widget.emojisOnly ? MediaPickerTab.emojis : widget.initialTab;
    _scrollController.addListener(_onScroll);
    _favoritesLoad = _loadFavorites();
    _loadUsage();
    if (_tab == MediaPickerTab.stickers) _loadStickers();
    if (_tab == MediaPickerTab.gifs) {
      unawaited(_loadGifCategoryPreviews());
    }
    if ((widget.emojisOnly && _tab == MediaPickerTab.emojis) ||
        _tab == MediaPickerTab.gifs) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocus.requestFocus();
      });
    }
  }

  @override
  void didUpdateWidget(covariant ComposerMediaPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    final emojisChanged =
        !identical(oldWidget.emojis, widget.emojis) ||
        oldWidget.emojis.length != widget.emojis.length;
    if (emojisChanged) {
      _emojiList = widget.emojis.values.toList(growable: false);
      _emojiById = widget.emojis;
    }
    if (emojisChanged || !identical(oldWidget.servers, widget.servers)) {
      _invalidateSections();
    }
  }

  void _invalidateSections() {
    _sectionsCache = null;
    _sectionsCacheTab = null;
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    _hoveredEntry.dispose();
    _selectedRailNotifier.dispose();
    PikoImageCache.scheduleTrimKeepAlive();
    super.dispose();
  }

  Future<void> selectTab(MediaPickerTab tab) async {
    if (!mounted) return;
    if (widget.emojisOnly && tab != MediaPickerTab.emojis) return;
    if (tab == MediaPickerTab.favorites && !_favoritesLoaded) {
      await _favoritesLoad;
      if (!mounted) return;
    }
    setState(() {
      _tab = tab;
      _searchController.clear();
      _gifs = const <YapinGif>[];
      _gifError = null;
      _gifLoading = false;
      _selectedRailNotifier.value = null;
      _sectionOffsets = const <String, double>{};
      _invalidateSections();
    });
    _searchDebounce?.cancel();
    _gifSearchSerial++;
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    if (tab == MediaPickerTab.stickers) unawaited(_loadStickers());
    if (tab == MediaPickerTab.gifs) {
      _searchFocus.requestFocus();
      unawaited(_loadGifCategoryPreviews());
    }
  }

  Future<void> _loadGifCategoryPreviews() async {
    final missing = _gifCategories
        .where((category) => !_gifCategoryPreviews.containsKey(category))
        .toList();
    await Future.wait(
      missing.map((category) async {
        try {
          final gifs = await widget.onSearchGifs(
            category == 'Trending' ? 'trending' : category,
          );
          if (mounted && gifs.isNotEmpty) {
            setState(() => _gifCategoryPreviews[category] = gifs.first);
          }
        } on Object {
          // Category cards remain selectable when preview lookup is unavailable.
        }
      }),
    );
  }

  Future<void> _loadFavorites() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rows = prefs.getStringList(_favoriteKey) ?? const <String>[];
      final parsed = <_PickerEntry>[];
      for (final row in rows) {
        final value = jsonDecode(row);
        if (value is Map) {
          parsed.add(_PickerEntry.fromJson(Map<String, dynamic>.from(value)));
        }
      }
      // Keep favorites users previously pinned in the emoji-only picker.
      final legacyRows =
          prefs.getStringList(_legacyPinnedKey) ?? const <String>[];
      for (final row in legacyRows) {
        final value = jsonDecode(row);
        if (value is! Map) continue;
        final entry = _PickerEntry.fromJson(Map<String, dynamic>.from(value));
        if (!parsed.any((item) => item.key == entry.key)) parsed.add(entry);
      }
      if (legacyRows.isNotEmpty) {
        await prefs.setStringList(
          _favoriteKey,
          parsed.map((item) => jsonEncode(item.toJson())).toList(),
        );
        await prefs.remove(_legacyPinnedKey);
      }
      if (mounted) {
        setState(() {
          _favorites
            ..clear()
            ..addAll(parsed);
          _favoritesLoaded = true;
          _invalidateSections();
        });
      }
    } on Object {
      if (mounted) {
        setState(() {
          _favoritesLoaded = true;
        });
      }
    }
  }

  Future<void> _loadUsage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rows = prefs.getStringList(_usageKey) ?? const <String>[];
      final parsed = <String, _UsageRecord>{};
      for (final row in rows) {
        final value = jsonDecode(row);
        if (value is Map) {
          final record = _UsageRecord.fromJson(
            Map<String, dynamic>.from(value),
          );
          if (record.entry.key.isNotEmpty) {
            parsed[record.entry.key] = record;
          }
        }
      }
      if (mounted) {
        setState(() {
          _usage
            ..clear()
            ..addAll(parsed);
          _usageLoaded = true;
          _invalidateSections();
        });
      }
    } on Object {
      if (mounted) setState(() => _usageLoaded = true);
    }
  }

  Future<void> _toggleFavoriteEntry(_PickerEntry entry) async {
    if (!_favoritesLoaded) await _favoritesLoad;
    if (!mounted) return;

    setState(() {
      final index = _favorites.indexWhere((item) => item.key == entry.key);
      if (index >= 0) {
        _favorites.removeAt(index);
      } else {
        _favorites.insert(0, entry);
      }
      _invalidateSections();
    });
    final favoriteRows = _favorites
        .map((item) => jsonEncode(item.toJson()))
        .toList(growable: false);
    unawaited(
      SharedPreferences.getInstance()
          .then((prefs) => prefs.setStringList(_favoriteKey, favoriteRows))
          .catchError((_) => false),
    );
  }

  Future<void> _saveUsage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _usageKey,
        _usage.values
            .map((record) => jsonEncode(record.toJson()))
            .toList(growable: false),
      );
    } on Object {
      // The picker remains usable when local preference storage is unavailable.
    }
  }

  void _recordUsage(_PickerEntry entry) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final existing = _usage[entry.key];
    _usage[entry.key] = _UsageRecord(
      entry: entry,
      count: (existing?.count ?? 0) + 1,
      lastUsed: now,
    );
    if (_usage.length > 80) {
      final sorted = _usage.values.toList()
        ..sort((a, b) => a.lastUsed.compareTo(b.lastUsed));
      for (final stale in sorted.take(_usage.length - 80)) {
        _usage.remove(stale.entry.key);
      }
    }
    _invalidateSections();
    unawaited(_saveUsage());
  }

  List<_PickerEntry> _frequentEntries(Set<String> types) {
    final records =
        _usage.values
            .where((record) => types.contains(record.entry.type))
            .toList()
          ..sort((a, b) {
            final byCount = b.count.compareTo(a.count);
            if (byCount != 0) return byCount;
            return b.lastUsed.compareTo(a.lastUsed);
          });
    return records.take(24).map((record) => record.entry).toList();
  }

  Future<void> _loadStickers() async {
    if (_stickersLoading || _stickers.isNotEmpty) return;
    if (mounted) setState(() => _stickersLoading = true);
    try {
      final fetched = await widget.onLoadStickers();
      if (mounted) {
        setState(() {
          _stickers = fetched;
          _invalidateSections();
        });
      }
    } on Object {
      if (mounted) {
        setState(() {
          _stickers = const <YapinSticker>[];
          _invalidateSections();
        });
      }
    } finally {
      if (mounted) setState(() => _stickersLoading = false);
    }
  }

  void _onSearchChanged(String value) {
    setState(() {});
    if (_tab != MediaPickerTab.gifs) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
      return;
    }
    _searchDebounce?.cancel();
    final query = value.trim();
    if (query.isEmpty) {
      _gifSearchSerial++;
      setState(() {
        _gifs = const <YapinGif>[];
        _gifError = null;
        _gifLoading = false;
      });
      return;
    }
    _searchGifs(query);
  }

  void _searchGifs(String query, {bool immediate = false}) {
    _searchDebounce?.cancel();
    final serial = ++_gifSearchSerial;
    Future<void> runSearch() async {
      if (!mounted) return;
      setState(() {
        _gifLoading = true;
        _gifError = null;
      });
      try {
        final results = await widget.onSearchGifs(query);
        if (!mounted || serial != _gifSearchSerial) return;
        setState(() => _gifs = results);
      } on Object {
        if (!mounted || serial != _gifSearchSerial) return;
        setState(() {
          _gifs = const <YapinGif>[];
          _gifError = 'GIF search could not load. Try again.';
        });
      } finally {
        if (mounted && serial == _gifSearchSerial) {
          setState(() => _gifLoading = false);
        }
      }
    }

    if (immediate) {
      unawaited(runSearch());
    } else {
      _searchDebounce = Timer(const Duration(milliseconds: 320), runSearch);
    }
  }

  void _pick(_PickerEntry entry) {
    _recordUsage(entry);
    if (entry.isEmoji) {
      widget.onInsertText(entry.value);
    } else {
      widget.onSendMedia(entry.value);
    }
    widget.onClose();
  }

  _PickerEntry _standardEmojiEntry(String name, String value) =>
      _PickerEntry(type: 'emoji', id: value, label: name, value: value);

  _PickerEntry _customEmojiEntry(YapinEmoji emoji) => _PickerEntry(
    type: 'customEmoji',
    id: emoji.id,
    label: emoji.name,
    value: emoji.token,
    imageUrl: YapinMediaUrlBuilder.resolve('emojis', emoji.path),
    serverId: emoji.serverId,
  );

  _PickerEntry _stickerEntry(YapinSticker sticker) => _PickerEntry(
    type: 'sticker',
    id: sticker.id,
    label: sticker.name,
    value: '<sticker:${sticker.id}>',
    imageUrl: YapinMediaUrlBuilder.resolve('stickers', sticker.path),
    serverId: sticker.serverId,
  );

  _PickerEntry _gifEntry(YapinGif gif) => _PickerEntry(
    type: 'gif',
    id: gif.id,
    label: gif.title,
    value: gif.url,
    imageUrl: gif.previewUrl,
  );

  List<_PickerEntry> _searchEntries(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty && _tab != MediaPickerTab.favorites) {
      return const <_PickerEntry>[];
    }
    switch (_tab) {
      case MediaPickerTab.emojis:
        final entries = <_PickerEntry>[];
        final seen = <String>{};
        for (final category in kPikoEmojiCategories) {
          for (final emoji in category.emojis) {
            if (!seen.add(emoji.value)) continue;
            if (pikoEmojiSearchText(emoji.value).contains(normalized) ||
                emoji.name.contains(normalized)) {
              entries.add(_standardEmojiEntry(emoji.name, emoji.value));
            }
          }
        }
        final custom = _emojiList.toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
        for (final emoji in custom) {
          if (emoji.name.toLowerCase().contains(normalized)) {
            entries.add(_customEmojiEntry(emoji));
          }
        }
        return entries;
      case MediaPickerTab.stickers:
        return _stickers
            .where((sticker) => sticker.name.toLowerCase().contains(normalized))
            .map(_stickerEntry)
            .toList();
      case MediaPickerTab.gifs:
        return _gifs.map(_gifEntry).toList();
      case MediaPickerTab.favorites:
        return _favorites
            .where(
              (entry) =>
                  entry.label.toLowerCase().contains(normalized) ||
                  entry.value.toLowerCase().contains(normalized),
            )
            .toList();
    }
  }

  IconData _categoryIcon(String id) {
    return switch (id) {
      'smileys' => LucideIcons.smile,
      'nature' => LucideIcons.leaf,
      'food' => LucideIcons.utensils,
      'activities' => LucideIcons.gamepad2,
      'travel' => LucideIcons.car,
      'objects' => LucideIcons.lamp,
      'symbols' => LucideIcons.heart,
      'flags' => LucideIcons.flag,
      _ => LucideIcons.smile,
    };
  }

  List<_PickerEntry> _frequentEmojiEntries() {
    final frequent = _frequentEntries(const <String>{'emoji', 'customEmoji'});
    if (frequent.isNotEmpty) return frequent;
    // New users still get a useful Frequently Used row with popular reactions.
    return _fallbackFrequentEmojis
        .map((value) => _standardEmojiEntry(pikoEmojiName(value), value))
        .toList(growable: false);
  }

  List<_PickerSection> _buildSections() {
    final cached = _sectionsCache;
    if (cached != null && _sectionsCacheTab == _tab) return cached;
    final sections = <_PickerSection>[];
    if (_tab == MediaPickerTab.emojis) {
      final emojiFavorites = _favorites
          .where((entry) => entry.isEmoji)
          .toList(growable: false);
      if (emojiFavorites.isNotEmpty) {
        sections.add(
          _PickerSection(
            id: 'favorite-emojis',
            label: 'Favorite emojis',
            entries: emojiFavorites,
            railIcon: LucideIcons.heart,
          ),
        );
      }
      final frequent = _frequentEmojiEntries();
      if (frequent.isNotEmpty) {
        sections.add(
          _PickerSection(
            id: 'frequent-emojis',
            label: 'Frequently Used',
            entries: frequent,
            railIcon: LucideIcons.history,
          ),
        );
      }
      // Server groups come first so custom server emojis are easy to reach.
      final groups = _groupEmojisByServer();
      for (final group in groups) {
        final server = group.server;
        sections.add(
          _PickerSection(
            id: 'emoji-server-${group.key}',
            label:
                server?.name ??
                (group.key.isEmpty ? 'Other emojis' : 'Server emojis'),
            entries: group.entries,
            serverId: group.key.isEmpty ? null : group.key,
            serverInitials: server?.initials ?? 'S',
            serverImageUrl: YapinMediaUrlBuilder.resolve(
              'icons',
              server?.iconPath,
            ),
            collapsible: true,
            isServer: true,
          ),
        );
      }
      // Built-in categories stay last.
      for (final category in kPikoEmojiCategories) {
        final seen = <String>{};
        final entries = <_PickerEntry>[];
        for (final emoji in category.emojis) {
          if (!seen.add(emoji.value)) continue;
          entries.add(_standardEmojiEntry(emoji.name, emoji.value));
        }
        if (entries.isEmpty) continue;
        sections.add(
          _PickerSection(
            id: 'emoji-category-${category.id}',
            label: category.label,
            entries: entries,
            railIcon: _categoryIcon(category.id),
          ),
        );
      }
      _sectionsCache = sections;
      _sectionsCacheTab = _tab;
      return sections;
    }
    if (_tab == MediaPickerTab.stickers) {
      final frequent = _frequentEntries(const <String>{'sticker'});
      if (frequent.isNotEmpty) {
        sections.add(
          _PickerSection(
            id: 'frequent-stickers',
            label: 'Frequently Used',
            entries: frequent,
            railIcon: LucideIcons.history,
          ),
        );
      }
      final groups = _groupStickersByServer();
      for (final group in groups) {
        final server = group.server;
        sections.add(
          _PickerSection(
            id: 'sticker-server-${group.key}',
            label:
                server?.name ??
                (group.key.isEmpty ? 'Other stickers' : 'Server stickers'),
            entries: group.entries,
            serverId: group.key.isEmpty ? null : group.key,
            serverInitials: server?.initials ?? 'S',
            serverImageUrl: YapinMediaUrlBuilder.resolve(
              'icons',
              server?.iconPath,
            ),
            collapsible: true,
            isServer: true,
          ),
        );
      }
      _sectionsCache = sections;
      _sectionsCacheTab = _tab;
      return sections;
    }
    _sectionsCache = sections;
    _sectionsCacheTab = _tab;
    return sections;
  }

  List<_ServerEntryGroup> _groupEmojisByServer() {
    final byServer = <String, List<_PickerEntry>>{};
    for (final emoji in widget.emojis.values) {
      byServer
          .putIfAbsent(emoji.serverId ?? '', () => <_PickerEntry>[])
          .add(_customEmojiEntry(emoji));
    }
    return _orderServerGroups(byServer, widget.servers);
  }

  List<_ServerEntryGroup> _groupStickersByServer() {
    final byServer = <String, List<_PickerEntry>>{};
    for (final sticker in _stickers) {
      byServer
          .putIfAbsent(sticker.serverId ?? '', () => <_PickerEntry>[])
          .add(_stickerEntry(sticker));
    }
    return _orderServerGroups(byServer, widget.servers);
  }

  List<_ServerEntryGroup> _orderServerGroups(
    Map<String, List<_PickerEntry>> byServer,
    List<YapinServer> servers,
  ) {
    final groups = <_ServerEntryGroup>[];
    final seenKeys = <String>{};
    for (final server in servers) {
      final entries = byServer[server.id];
      if (entries == null || entries.isEmpty) continue;
      groups.add(
        _ServerEntryGroup(key: server.id, server: server, entries: entries),
      );
      seenKeys.add(server.id);
    }
    for (final entry in byServer.entries) {
      if (seenKeys.contains(entry.key)) continue;
      YapinServer? server;
      for (final candidate in servers) {
        if (candidate.id == entry.key) {
          server = candidate;
          break;
        }
      }
      groups.add(
        _ServerEntryGroup(key: entry.key, server: server, entries: entry.value),
      );
    }
    return groups;
  }

  void _onScroll() {
    if (_suppressScrollSync || _sectionOffsets.isEmpty) return;
    final position = _scrollController.offset + 22;
    String? current;
    for (final entry in _sectionOffsets.entries) {
      if (entry.value <= position) {
        current = entry.key;
      } else {
        break;
      }
    }
    if (current != null && current != _selectedRailNotifier.value) {
      _selectedRailNotifier.value = current;
    }
  }

  Future<void> _jumpToSection(_PickerSection section) async {
    final wasCollapsed =
        section.collapsible && _collapsedSections.contains(section.id);
    _selectedRailNotifier.value = section.id;
    if (wasCollapsed) {
      setState(() => _collapsedSections.remove(section.id));
    }
    if (wasCollapsed) {
      // Recompute offsets after expanding before scrolling.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    final offset = _sectionOffsets[section.id];
    if (offset == null || !_scrollController.hasClients) return;
    final maxExtent = _scrollController.position.maxScrollExtent;
    final target = offset.clamp(0.0, math.max(0.0, maxExtent)).toDouble();
    _suppressScrollSync = true;
    try {
      await _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 180),
        curve: PikoMotion.curve,
      );
    } finally {
      _suppressScrollSync = false;
    }
  }

  double _gridHeightFor(int count, int columns, double cell, double gap) {
    if (count <= 0) return 0;
    final rows = (count / columns).ceil();
    return rows * cell + math.max(0, rows - 1) * gap;
  }

  int _columnsFor(double width, double cell, double gap) {
    final usable = width - _gridHorizontalPadding * 2;
    if (usable <= 0) return 1;
    return math.max(1, ((usable + gap) / (cell + gap)).floor());
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final query = _searchController.text.trim();
    final hintText = switch (_tab) {
      MediaPickerTab.emojis => 'Search emoji',
      MediaPickerTab.stickers => 'Search stickers',
      MediaPickerTab.gifs => 'Search GIFs',
      MediaPickerTab.favorites => 'Search favorites',
    };

    return PikoPopoverSurface(
      padding: EdgeInsets.zero,
      borderRadius: PikoRadii.xl,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 7, 8, 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SizedBox(
                  height: 30,
                  child: Row(
                    children: <Widget>[
                      if (widget.emojisOnly) ...[
                        if (widget.showSuperReactionToggle) ...[
                          PikoSuperReactionToggle(
                            selected: widget.superReaction,
                            size: 26,
                            onChanged: widget.onSuperReactionChanged ?? (_) {},
                          ),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          widget.superReaction
                              ? 'Super reaction'
                              : 'Add reaction',
                          style: TextStyle(
                            color: widget.superReaction
                                ? PikoSuperReactionColors.of(context).text
                                : colors.textSecondary,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ] else
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: <Widget>[
                                for (final tab in _tabOrder)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 4),
                                    child: _PickerTabButton(
                                      key: ValueKey<String>(
                                        'picker-tab-${tab.name}',
                                      ),
                                      label: switch (tab) {
                                        MediaPickerTab.gifs => 'GIFs',
                                        MediaPickerTab.favorites => 'Favorites',
                                        MediaPickerTab.stickers => 'Stickers',
                                        MediaPickerTab.emojis => 'Emojis',
                                      },
                                      icon: switch (tab) {
                                        MediaPickerTab.gifs => LucideIcons.film,
                                        MediaPickerTab.favorites =>
                                          LucideIcons.star,
                                        MediaPickerTab.stickers =>
                                          LucideIcons.sticker,
                                        MediaPickerTab.emojis =>
                                          LucideIcons.smile,
                                      },
                                      selected: _tab == tab,
                                      onTap: () => unawaited(selectTab(tab)),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      if (widget.emojisOnly) const Spacer(),
                      PikoIconButton(
                        icon: LucideIcons.x,
                        tooltip: 'Close picker',
                        size: 26,
                        iconSize: 15,
                        tooltipDirection: PikoTooltipDirection.bottom,
                        onPressed: widget.onClose,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                PikoInput(
                  controller: _searchController,
                  focusNode: _searchFocus,
                  hintText: hintText,
                  prefixIcon: LucideIcons.search,
                  isDense: true,
                  fontSize: 12.5,
                  fillColor: colors.searchBg,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  onChanged: _onSearchChanged,
                  suffix: _searchController.text.isNotEmpty
                      ? PikoIconButton(
                          icon: LucideIcons.x,
                          tooltip: 'Clear search',
                          size: 22,
                          iconSize: 12,
                          onPressed: () {
                            _searchController.clear();
                            _onSearchChanged('');
                          },
                        )
                      : null,
                ),
              ],
            ),
          ),
          Divider(height: 1, color: colors.border),
          Expanded(child: _buildBody(colors, query)),
          if (_tab != MediaPickerTab.gifs) ...[
            Divider(height: 1, color: colors.border),
            ValueListenableBuilder<_PickerEntry?>(
              valueListenable: _hoveredEntry,
              builder: (context, entry, _) => _PickerDetailsFooter(
                entry: entry,
                tab: _tab,
                emojis: _emojiList,
                emojiById: _emojiById,
                servers: widget.servers,
                usageCount: entry == null ? 0 : (_usage[entry.key]?.count ?? 0),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBody(PikoColors colors, String query) {
    switch (_tab) {
      case MediaPickerTab.gifs:
        return _buildGifBody(colors, query);
      case MediaPickerTab.favorites:
        if (!_favoritesLoaded) {
          return const Center(child: PikoSpinner(size: 20));
        }
        final entries = _searchEntries(query);
        if (entries.isEmpty) {
          return _EmptyPickerState(
            message: query.isEmpty
                ? 'Save emojis, stickers, or GIFs here.'
                : 'No favorites match that search.',
          );
        }
        return _buildFavoritesGrid(entries);
      case MediaPickerTab.emojis:
      case MediaPickerTab.stickers:
        if (query.isNotEmpty) {
          if (_tab == MediaPickerTab.stickers && _stickersLoading) {
            return const Center(child: PikoSpinner(size: 20));
          }
          final entries = _searchEntries(query);
          if (entries.isEmpty) {
            return _EmptyPickerState(
              message: _tab == MediaPickerTab.stickers
                  ? 'No stickers match that search.'
                  : 'No emojis match that search.',
            );
          }
          return _buildEntryGrid(
            entries: entries,
            tab: _tab,
            cell: _tab == MediaPickerTab.stickers ? _stickerCell : _emojiCell,
            gap: _tab == MediaPickerTab.stickers ? _stickerGap : _emojiGap,
          );
        }
        if (_tab == MediaPickerTab.stickers && _stickersLoading) {
          return const Center(child: PikoSpinner(size: 20));
        }
        final sections = _buildSections();
        if (sections.isEmpty) {
          return _EmptyPickerState(
            message: _tab == MediaPickerTab.stickers
                ? 'No stickers are available yet.'
                : 'No emojis are available yet.',
          );
        }
        return _buildSectionedBody(colors, sections);
    }
  }

  Widget _buildSectionedBody(PikoColors colors, List<_PickerSection> sections) {
    final isSticker = _tab == MediaPickerTab.stickers;
    final cell = isSticker ? _stickerCell : _emojiCell;
    final gap = isSticker ? _stickerGap : _emojiGap;
    return Row(
      children: <Widget>[
        SizedBox(width: _railWidth, child: _buildRail(colors, sections)),
        Container(width: 1, color: colors.border),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final paneWidth = constraints.maxWidth;
              final columns = _columnsFor(paneWidth, cell, gap);
              final offsets = <String, double>{};
              var cursor = 0.0;
              for (final section in sections) {
                offsets[section.id] = cursor;
                final collapsed =
                    section.collapsible &&
                    _collapsedSections.contains(section.id);
                if (collapsed) {
                  cursor += _sectionHeaderHeight;
                  continue;
                }
                final gridHeight = _gridHeightFor(
                  section.entries.length,
                  columns,
                  cell,
                  gap,
                );
                cursor += _sectionHeaderHeight + gridHeight + _sectionBottomGap;
              }
              _sectionOffsets = offsets;

              return CustomScrollView(
                controller: _scrollController,
                slivers: <Widget>[
                  for (final section in sections) ...<Widget>[
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: ComposerMediaPickerState._sectionHeaderHeight,
                        child: _SectionHeader(
                          section: section,
                          collapsed: _collapsedSections.contains(section.id),
                          onToggle: section.collapsible
                              ? () {
                                  setState(() {
                                    if (!_collapsedSections.add(section.id)) {
                                      _collapsedSections.remove(section.id);
                                    }
                                  });
                                }
                              : null,
                        ),
                      ),
                    ),
                    if (!(_collapsedSections.contains(section.id) &&
                        section.collapsible))
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          _gridHorizontalPadding,
                          0,
                          _gridHorizontalPadding,
                          _sectionBottomGap,
                        ),
                        sliver: SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: columns,
                                mainAxisExtent: cell,
                                mainAxisSpacing: gap,
                                crossAxisSpacing: gap,
                              ),
                          delegate: SliverChildBuilderDelegate((
                            context,
                            index,
                          ) {
                            final entry = section.entries[index];
                            return _PickerTile(
                              key: ValueKey<String>(
                                '${section.id}:${entry.key}',
                              ),
                              entry: entry,
                              tab: _tab,
                              favorite: _favorites.any(
                                (item) => item.key == entry.key,
                              ),
                              emojis: _emojiList,
                              emojiById: _emojiById,
                              onOpenExternalLink: widget.onOpenExternalLink,
                              onPick: () => _pick(entry),
                              onToggleFavorite: () =>
                                  _toggleFavoriteEntry(entry),
                              onHover: (hovered) =>
                                  _hoveredEntry.value = hovered ? entry : null,
                            );
                          }, childCount: section.entries.length),
                        ),
                      ),
                  ],
                  const SliverToBoxAdapter(child: SizedBox(height: 4)),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRail(PikoColors colors, List<_PickerSection> sections) {
    return ValueListenableBuilder<String?>(
      valueListenable: _selectedRailNotifier,
      builder: (context, selectedId, _) {
        final activeId = sections.any((section) => section.id == selectedId)
            ? selectedId
            : sections.first.id;
        return ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 5),
          itemCount: sections.length,
          itemBuilder: (context, index) {
            final section = sections[index];
            final selected = section.id == activeId;
            final Widget icon;
            if (section.isServer) {
              icon = PikoServerIcon(
                initials: section.serverInitials,
                imageUrl: section.serverImageUrl,
                size: 25,
                borderRadius: PikoRadii.sm,
                backgroundColor: selected
                    ? colors.activeItemBg
                    : colors.composerBg,
                borderColor: selected ? colors.accent : colors.border,
              );
            } else {
              icon = Icon(
                section.railIcon ?? LucideIcons.smile,
                size: 17,
                color: selected ? colors.textPrimary : colors.textSecondary,
              );
            }
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 1.5, horizontal: 5),
              child: _RailButton(
                key: ValueKey<String>('rail-${section.id}'),
                label: section.label,
                selected: selected,
                onTap: () => _jumpToSection(section),
                child: icon,
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildEntryGrid({
    required List<_PickerEntry> entries,
    required MediaPickerTab tab,
    required double cell,
    required double gap,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = _columnsFor(constraints.maxWidth, cell, gap);
        return GridView.builder(
          padding: const EdgeInsets.all(_gridHorizontalPadding),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisExtent: cell,
            mainAxisSpacing: gap,
            crossAxisSpacing: gap,
          ),
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final entry = entries[index];
            return _PickerTile(
              key: ValueKey<String>('search-${entry.key}'),
              entry: entry,
              tab: tab,
              favorite: _favorites.any((item) => item.key == entry.key),
              emojis: _emojiList,
              emojiById: _emojiById,
              onOpenExternalLink: widget.onOpenExternalLink,
              onPick: () => _pick(entry),
              onToggleFavorite: () => _toggleFavoriteEntry(entry),
              onHover: (hovered) =>
                  _hoveredEntry.value = hovered ? entry : null,
            );
          },
        );
      },
    );
  }

  Widget _buildFavoritesGrid(List<_PickerEntry> entries) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = _columnsFor(
          constraints.maxWidth,
          _favoriteCell,
          _favoriteGap,
        );
        return GridView.builder(
          padding: const EdgeInsets.all(_gridHorizontalPadding),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisExtent: _favoriteCell,
            mainAxisSpacing: _favoriteGap,
            crossAxisSpacing: _favoriteGap,
          ),
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final entry = entries[index];
            return _PickerTile(
              key: ValueKey<String>('favorite-${entry.key}'),
              entry: entry,
              tab: entry.isEmoji
                  ? MediaPickerTab.emojis
                  : MediaPickerTab.stickers,
              favorite: _favorites.any((item) => item.key == entry.key),
              emojis: _emojiList,
              emojiById: _emojiById,
              onOpenExternalLink: widget.onOpenExternalLink,
              onPick: () => _pick(entry),
              onToggleFavorite: () => _toggleFavoriteEntry(entry),
              onHover: (hovered) =>
                  _hoveredEntry.value = hovered ? entry : null,
            );
          },
        );
      },
    );
  }

  Widget _buildGifBody(PikoColors colors, String query) {
    if (query.isEmpty && _gifs.isEmpty && !_gifLoading) {
      return GridView.builder(
        padding: const EdgeInsets.all(10),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          mainAxisExtent: 78,
        ),
        itemCount: _gifCategories.length,
        itemBuilder: (context, index) {
          final suggestion = _gifCategories[index];
          return _SuggestionTile(
            key: ValueKey<String>('gif-suggestion-$suggestion'),
            label: suggestion,
            imageUrl: _gifCategoryPreviews[suggestion]?.previewUrl,
            onTap: () {
              final query = suggestion == 'Trending' ? 'trending' : suggestion;
              _searchController.text = query;
              _onSearchChanged(query);
            },
          );
        },
      );
    }
    if (_gifLoading) {
      return const Center(child: PikoSpinner(size: 20));
    }
    if (_gifError != null) return _EmptyPickerState(message: _gifError!);
    final entries = _searchEntries(query);
    if (entries.isEmpty) {
      return _EmptyPickerState(
        message: query.isEmpty
            ? 'Choose a category or search for a GIF.'
            : 'No GIFs found. Try another search.',
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        // Keep GIF previews large: two wide tiles in compact/reaction pickers.
        final columns = constraints.maxWidth < 500 ? 2 : 3;
        return GridView.builder(
          padding: const EdgeInsets.all(10),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.08,
          ),
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final entry = entries[index];
            return _PickerTile(
              key: ValueKey<String>('gif-${entry.key}'),
              entry: entry,
              tab: MediaPickerTab.gifs,
              favorite: _favorites.any((item) => item.key == entry.key),
              emojis: _emojiList,
              emojiById: _emojiById,
              onOpenExternalLink: widget.onOpenExternalLink,
              onPick: () => _pick(entry),
              onToggleFavorite: () => _toggleFavoriteEntry(entry),
              onHover: (hovered) =>
                  _hoveredEntry.value = hovered ? entry : null,
            );
          },
        );
      },
    );
  }

  /// Exposed for tests and callers that want to know when persisted data is
  /// ready to render.
  bool get isUsageLoaded => _usageLoaded;

  Future<void> get favoritesReady => _favoritesLoad ?? Future<void>.value();
}

class _PickerEntry {
  const _PickerEntry({
    required this.type,
    required this.id,
    required this.label,
    required this.value,
    this.imageUrl,
    this.serverId,
  });

  final String type;
  final String id;
  final String label;
  final String value;
  final String? imageUrl;
  final String? serverId;

  bool get isEmoji => type == 'emoji' || type == 'customEmoji';
  String get key => '$type:$id';

  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': type,
    'id': id,
    'label': label,
    'value': value,
    if (imageUrl != null) 'image_url': imageUrl,
    if (serverId != null) 'server_id': serverId,
  };

  factory _PickerEntry.fromJson(Map<String, dynamic> json) => _PickerEntry(
    type: (json['type'] ?? 'emoji').toString(),
    id: (json['id'] ?? '').toString(),
    label: (json['label'] ?? '').toString(),
    value: (json['value'] ?? '').toString(),
    imageUrl: json['image_url'] is String ? json['image_url'] as String : null,
    serverId: json['server_id'] is String ? json['server_id'] as String : null,
  );
}

class _PickerDetailsFooter extends StatelessWidget {
  const _PickerDetailsFooter({
    required this.entry,
    required this.tab,
    required this.emojis,
    required this.emojiById,
    required this.servers,
    required this.usageCount,
  });

  final _PickerEntry? entry;
  final MediaPickerTab tab;
  final List<YapinEmoji> emojis;
  final Map<String, YapinEmoji> emojiById;
  final List<YapinServer> servers;
  final int usageCount;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final current = entry;
    final server = current?.serverId == null
        ? null
        : servers.where((item) => item.id == current!.serverId).firstOrNull;
    Widget icon = Icon(
      tab == MediaPickerTab.stickers ? LucideIcons.sticker : LucideIcons.smile,
      size: 26,
      color: colors.textMuted,
    );
    if (current != null && current.isEmoji) {
      icon = current.type == 'emoji'
          ? PikoFluentEmoji(value: current.value, size: 40)
          : PikoEmojiDisplay(
              value: current.value,
              emojis: emojis,
              emojiById: emojiById,
              size: 40,
            );
    } else if (current?.imageUrl case final url?) {
      icon = PikoMediaImage(
        url: url,
        width: 40,
        height: 40,
        cacheWidth: 128,
        cacheHeight: 128,
        fit: BoxFit.contain,
        errorWidget: Icon(LucideIcons.sticker, color: colors.textMuted),
      );
    }
    final title =
        current?.label ??
        switch (tab) {
          MediaPickerTab.stickers => 'Choose a sticker',
          MediaPickerTab.favorites => 'Choose a favorite',
          _ => 'Choose an emoji',
        };
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      color: colors.railBg,
      child: Row(
        children: <Widget>[
          SizedBox(width: 46, child: Center(child: icon)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  server?.name ?? (current == null ? 'Hover to preview' : ' '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.textMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          if (current != null && usageCount >= 3) ...[
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: colors.accentSoft,
                borderRadius: BorderRadius.circular(PikoRadii.sm),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(LucideIcons.flame, size: 15, color: colors.accent),
                  const SizedBox(width: 5),
                  Text(
                    'POPULAR',
                    style: TextStyle(
                      color: colors.accent,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _UsageRecord {
  const _UsageRecord({
    required this.entry,
    required this.count,
    required this.lastUsed,
  });

  final _PickerEntry entry;
  final int count;
  final int lastUsed;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'entry': entry.toJson(),
    'count': count,
    'last_used': lastUsed,
  };

  factory _UsageRecord.fromJson(Map<String, dynamic> json) {
    final rawEntry = json['entry'];
    return _UsageRecord(
      entry: rawEntry is Map
          ? _PickerEntry.fromJson(Map<String, dynamic>.from(rawEntry))
          : const _PickerEntry(type: '', id: '', label: '', value: ''),
      count: json['count'] is num ? (json['count'] as num).toInt() : 1,
      lastUsed: json['last_used'] is num
          ? (json['last_used'] as num).toInt()
          : 0,
    );
  }
}

class _ServerEntryGroup {
  const _ServerEntryGroup({
    required this.key,
    required this.entries,
    this.server,
  });

  final String key;
  final YapinServer? server;
  final List<_PickerEntry> entries;
}

class _PickerSection {
  const _PickerSection({
    required this.id,
    required this.label,
    required this.entries,
    this.railIcon,
    this.serverId,
    this.serverInitials = 'S',
    this.serverImageUrl,
    this.collapsible = false,
    this.isServer = false,
  });

  final String id;
  final String label;
  final List<_PickerEntry> entries;
  final IconData? railIcon;
  final String? serverId;
  final String serverInitials;
  final String? serverImageUrl;
  final bool collapsible;
  final bool isServer;
}

class _PickerTabButton extends StatefulWidget {
  const _PickerTabButton({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_PickerTabButton> createState() => _PickerTabButtonState();
}

class _PickerTabButtonState extends State<_PickerTabButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final foreground = widget.selected
        ? colors.textPrimary
        : (_hovered ? colors.textPrimary : colors.textSecondary);
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          child: AnimatedScale(
            scale: _pressed ? 0.96 : 1.0,
            duration: PikoMotion.instant,
            curve: PikoMotion.curve,
            child: AnimatedContainer(
              duration: PikoMotion.fast,
              curve: PikoMotion.curve,
              height: 28,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: widget.selected
                    ? colors.activeItemBg
                    : (_hovered ? colors.hoverBg : Colors.transparent),
                borderRadius: BorderRadius.circular(PikoRadii.sm),
                border: widget.selected
                    ? Border.all(color: colors.borderStrong)
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(widget.icon, size: 14, color: foreground),
                  const SizedBox(width: 5),
                  Text(
                    widget.label,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 12,
                      fontWeight: widget.selected
                          ? FontWeight.w700
                          : FontWeight.w600,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RailButton extends StatefulWidget {
  const _RailButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_RailButton> createState() => _RailButtonState();
}

class _RailButtonState extends State<_RailButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return PikoTooltip(
      label: widget.label,
      direction: PikoTooltipDirection.right,
      child: Semantics(
        button: true,
        selected: widget.selected,
        label: widget.label,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() {
            _hovered = false;
            _pressed = false;
          }),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            onTapDown: (_) => setState(() => _pressed = true),
            onTapUp: (_) => setState(() => _pressed = false),
            onTapCancel: () => setState(() => _pressed = false),
            child: AnimatedScale(
              scale: _pressed ? 0.92 : 1.0,
              duration: PikoMotion.instant,
              curve: PikoMotion.curve,
              child: AnimatedContainer(
                duration: PikoMotion.fast,
                curve: PikoMotion.curve,
                width: 34,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: widget.selected
                      ? colors.activeItemBg
                      : (_hovered ? colors.hoverBg : Colors.transparent),
                  borderRadius: BorderRadius.circular(PikoRadii.sm),
                  border: widget.selected
                      ? Border.all(color: colors.borderStrong, width: 1)
                      : null,
                ),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.section,
    required this.collapsed,
    this.onToggle,
  });

  final _PickerSection section;
  final bool collapsed;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: ComposerMediaPickerState._gridHorizontalPadding,
      ),
      child: Row(
        children: <Widget>[
          if (section.isServer) ...<Widget>[
            PikoServerIcon(
              initials: section.serverInitials,
              imageUrl: section.serverImageUrl,
              size: 16,
              borderRadius: PikoRadii.xs,
              backgroundColor: colors.composerBg,
              borderColor: colors.border,
            ),
            const SizedBox(width: 5),
          ] else if (section.railIcon == LucideIcons.history) ...<Widget>[
            Icon(LucideIcons.history, size: 12, color: colors.textMuted),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Text(
              section.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.1,
              ),
            ),
          ),
          if (section.collapsible)
            AnimatedRotation(
              turns: collapsed ? -0.25 : 0,
              duration: PikoMotion.fast,
              curve: PikoMotion.curve,
              child: Icon(
                LucideIcons.chevronDown,
                size: 13,
                color: colors.textMuted,
              ),
            ),
        ],
      ),
    );
    if (onToggle == null) return content;
    return Semantics(
      button: true,
      label: '${section.label}, ${collapsed ? 'collapsed' : 'expanded'}',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onToggle,
          hoverColor: colors.hoverBg,
          child: SizedBox(
            height: ComposerMediaPickerState._sectionHeaderHeight,
            child: content,
          ),
        ),
      ),
    );
  }
}

class _PickerTile extends StatefulWidget {
  const _PickerTile({
    super.key,
    required this.entry,
    required this.tab,
    required this.favorite,
    required this.emojis,
    required this.emojiById,
    this.onOpenExternalLink,
    required this.onPick,
    required this.onToggleFavorite,
    required this.onHover,
  });

  final _PickerEntry entry;
  final MediaPickerTab tab;
  final bool favorite;
  final List<YapinEmoji> emojis;
  final Map<String, YapinEmoji> emojiById;
  final ValueChanged<String>? onOpenExternalLink;
  final VoidCallback onPick;
  final VoidCallback onToggleFavorite;
  final ValueChanged<bool> onHover;

  @override
  State<_PickerTile> createState() => _PickerTileState();
}

class _PickerTileState extends State<_PickerTile> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final entry = widget.entry;
    final isStandardEmoji = entry.type == 'emoji';
    final isEmoji = entry.isEmoji;
    final isGif = entry.type == 'gif';
    final isSticker = entry.type == 'sticker';
    final isFavoriteTab = widget.tab == MediaPickerTab.favorites;
    final emojiSize = isFavoriteTab ? 36.0 : 32.0;
    final stickerSize = isFavoriteTab ? 84.0 : 76.0;

    final Widget visual;
    if (isStandardEmoji) {
      visual = PikoFluentEmoji(value: entry.value, size: emojiSize);
    } else if (isEmoji) {
      visual = PikoEmojiDisplay(
        value: entry.value,
        emojis: widget.emojis,
        emojiById: widget.emojiById,
        size: emojiSize,
      );
    } else if (entry.imageUrl == null) {
      visual = Icon(
        LucideIcons.imageOff,
        size: isGif ? 24 : 26,
        color: colors.textMuted,
      );
    } else if (isGif) {
      visual = PikoMediaImage(
        url: entry.imageUrl!,
        width: double.infinity,
        height: double.infinity,
        cacheWidth: 256,
        cacheHeight: 256,
        fit: BoxFit.cover,
        errorWidget: Icon(
          LucideIcons.imageOff,
          size: 24,
          color: colors.textMuted,
        ),
      );
    } else {
      visual = PikoMediaImage(
        url: entry.imageUrl!,
        width: isSticker ? stickerSize : emojiSize,
        height: isSticker ? stickerSize : emojiSize,
        cacheWidth: isSticker ? 192 : 128,
        cacheHeight: isSticker ? 192 : 128,
        fit: BoxFit.contain,
        errorWidget: Icon(
          LucideIcons.imageOff,
          size: 24,
          color: colors.textMuted,
        ),
      );
    }

    final tile = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        setState(() => _hovered = true);
        widget.onHover(true);
      },
      onExit: (_) {
        setState(() {
          _hovered = false;
          _pressed = false;
        });
        widget.onHover(false);
      },
      child: AnimatedScale(
        scale: _pressed ? 0.94 : (_hovered ? 1.035 : 1.0),
        duration: PikoMotion.instant,
        curve: PikoMotion.curve,
        child: Material(
          color: _hovered ? colors.hoverBg : Colors.transparent,
          borderRadius: BorderRadius.circular(isGif ? 7 : PikoRadii.sm),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onPick,
            onTapDown: (_) => setState(() => _pressed = true),
            onTapUp: (_) => setState(() => _pressed = false),
            onTapCancel: () => setState(() => _pressed = false),
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                Center(child: visual),
                if (isGif && entry.label.isNotEmpty)
                  Positioned(
                    left: 4,
                    right: 4,
                    bottom: 4,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          entry.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    final wrappedTile = Semantics(
      button: true,
      label: entry.label,
      child: GestureDetector(
        onSecondaryTapDown: (event) =>
            _showContextMenu(context, event.globalPosition),
        child: tile,
      ),
    );

    return wrappedTile;
  }

  void _showContextMenu(BuildContext context, Offset position) {
    final entry = widget.entry;
    final imageUrl = entry.imageUrl;
    final isEmoji = entry.isEmoji;
    final type = isEmoji
        ? 'emoji'
        : (entry.type == 'sticker' ? 'sticker' : 'GIF');
    final browserUrl =
        imageUrl ??
        'https://emojipedia.org/${Uri.encodeComponent(entry.value)}';
    showPikoPopoverMenu(
      context: context,
      position: position,
      width: 246,
      entries: <PikoMenuEntry>[
        PikoMenuEntry(
          label: widget.favorite ? 'Remove from favorites' : 'Add to favorites',
          icon: widget.favorite ? LucideIcons.heartOff : LucideIcons.heart,
          onTap: widget.onToggleFavorite,
        ),
        if (isEmoji && entry.type != 'emoji')
          PikoMenuEntry(
            label: 'Copy emoji ID',
            icon: LucideIcons.copy,
            onTap: () => Clipboard.setData(ClipboardData(text: entry.id)),
          ),
        if (imageUrl != null) ...<PikoMenuEntry>[
          const PikoMenuEntry.divider(),
          PikoMenuEntry(
            label: 'Copy $type URL',
            icon: LucideIcons.link,
            onTap: () => Clipboard.setData(ClipboardData(text: imageUrl)),
          ),
        ],
        if (widget.onOpenExternalLink != null)
          PikoMenuEntry(
            label: 'Open $type in browser',
            icon: LucideIcons.externalLink,
            onTap: () => widget.onOpenExternalLink!(browserUrl),
          ),
      ],
    );
  }
}

class _SuggestionTile extends StatefulWidget {
  const _SuggestionTile({
    super.key,
    required this.label,
    required this.onTap,
    this.imageUrl,
  });

  final String label;
  final VoidCallback onTap;
  final String? imageUrl;

  @override
  State<_SuggestionTile> createState() => _SuggestionTileState();
}

class _SuggestionTileState extends State<_SuggestionTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: PikoMotion.fast,
        curve: PikoMotion.curve,
        decoration: BoxDecoration(
          color: _hovered ? colors.hoverBg : colors.composerBg,
          borderRadius: BorderRadius.circular(PikoRadii.md),
          border: Border.all(
            color: _hovered ? colors.borderStrong : colors.border,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (widget.imageUrl != null)
                  PikoMediaImage(
                    url: widget.imageUrl!,
                    fit: BoxFit.cover,
                    cacheWidth: 384,
                    cacheHeight: 192,
                    errorWidget: const SizedBox.shrink(),
                  ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[
                        Colors.black.withValues(alpha: 0.05),
                        Colors.black.withValues(alpha: 0.68),
                      ],
                    ),
                  ),
                ),
                Center(
                  child: Text(
                    widget.label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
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

class _EmptyPickerState extends StatelessWidget {
  const _EmptyPickerState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(color: colors.textMuted, fontSize: 12),
        ),
      ),
    );
  }
}
