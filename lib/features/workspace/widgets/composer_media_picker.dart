import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/models/emoji.dart';
import '../../../core/models/media_picker.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../ui/piko_ui.dart';

enum MediaPickerTab { gifs, favorites, stickers, emojis }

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
    this.emojisOnly = false,
  });

  final String userId;
  final MediaPickerTab initialTab;
  final Map<String, YapinEmoji> emojis;
  final Future<List<YapinSticker>> Function() onLoadStickers;
  final Future<List<YapinGif>> Function(String query) onSearchGifs;
  final ValueChanged<String> onInsertText;
  final ValueChanged<String> onSendMedia;
  final VoidCallback onClose;
  final bool emojisOnly;

  @override
  State<ComposerMediaPicker> createState() => ComposerMediaPickerState();
}

class ComposerMediaPickerState extends State<ComposerMediaPicker> {
  static const List<(String, List<(String, String)>)> _emojiSections =
      <(String, List<(String, String)>)>[
        (
          'Frequently used',
          <(String, String)>[
            ('grinning face', '😀'),
            ('smiling face', '😄'),
            ('joy', '😂'),
            ('rolling on the floor laughing', '🤣'),
            ('smiling with hearts', '🥰'),
            ('heart eyes', '😍'),
            ('thinking face', '🤔'),
            ('crying', '😢'),
            ('fire', '🔥'),
            ('thumbs up', '👍'),
            ('heart', '❤️'),
            ('sparkles', '✨'),
          ],
        ),
        (
          'Smileys & people',
          <(String, String)>[
            ('grinning face', '😀'),
            ('grinning squinting face', '😆'),
            ('laughing', '😅'),
            ('winking face', '😉'),
            ('smiling face with halo', '😇'),
            ('smiling face with sunglasses', '😎'),
            ('face with hand over mouth', '🤭'),
            ('shushing face', '🤫'),
            ('face with raised eyebrow', '🤨'),
            ('neutral face', '😐'),
            ('unamused face', '😒'),
            ('sobbing', '😭'),
            ('angry face', '😠'),
            ('face screaming', '😱'),
            ('nerd face', '🤓'),
            ('clown face', '🤡'),
            ('skull', '💀'),
            ('ghost', '👻'),
            ('robot', '🤖'),
            ('wave', '👋'),
            ('clap', '👏'),
            ('handshake', '🤝'),
            ('pray', '🙏'),
            ('muscle', '💪'),
            ('eyes', '👀'),
            ('brain', '🧠'),
            ('person shrugging', '🤷'),
          ],
        ),
        (
          'Animals & nature',
          <(String, String)>[
            ('dog', '🐶'),
            ('cat', '🐱'),
            ('fox', '🦊'),
            ('bear', '🐻'),
            ('panda', '🐼'),
            ('unicorn', '🦄'),
            ('frog', '🐸'),
            ('monkey', '🐵'),
            ('penguin', '🐧'),
            ('butterfly', '🦋'),
            ('bee', '🐝'),
            ('lady beetle', '🐞'),
            ('rose', '🌹'),
            ('sunflower', '🌻'),
            ('four leaf clover', '🍀'),
            ('tree', '🌳'),
            ('rainbow', '🌈'),
            ('sun', '☀️'),
            ('moon', '🌙'),
            ('cloud', '☁️'),
            ('snowflake', '❄️'),
            ('lightning', '⚡'),
          ],
        ),
        (
          'Food & drink',
          <(String, String)>[
            ('apple', '🍎'),
            ('avocado', '🥑'),
            ('pizza', '🍕'),
            ('burger', '🍔'),
            ('fries', '🍟'),
            ('sushi', '🍣'),
            ('taco', '🌮'),
            ('cake', '🎂'),
            ('cookie', '🍪'),
            ('donut', '🍩'),
            ('coffee', '☕'),
            ('tea', '🍵'),
            ('beer', '🍺'),
            ('cheers', '🥂'),
            ('watermelon', '🍉'),
          ],
        ),
        (
          'Activities & travel',
          <(String, String)>[
            ('soccer ball', '⚽'),
            ('basketball', '🏀'),
            ('video game', '🎮'),
            ('guitar', '🎸'),
            ('trophy', '🏆'),
            ('rocket', '🚀'),
            ('airplane', '✈️'),
            ('car', '🚗'),
            ('train', '🚆'),
            ('earth', '🌍'),
            ('tent', '⛺'),
            ('party popper', '🎉'),
            ('confetti ball', '🎊'),
            ('gift', '🎁'),
          ],
        ),
        (
          'Symbols',
          <(String, String)>[
            ('red heart', '❤️'),
            ('orange heart', '🧡'),
            ('yellow heart', '💛'),
            ('green heart', '💚'),
            ('blue heart', '💙'),
            ('purple heart', '💜'),
            ('black heart', '🖤'),
            ('white heart', '🤍'),
            ('star', '⭐'),
            ('check mark', '✅'),
            ('cross mark', '❌'),
            ('warning', '⚠️'),
            ('information', 'ℹ️'),
            ('question mark', '❓'),
            ('100', '💯'),
            ('infinity', '♾️'),
            ('peace', '☮️'),
            ('recycle', '♻️'),
          ],
        ),
      ];

  static const List<String> _gifCategories = <String>[
    'Trending',
    'Reactions',
    'Animals',
    'Celebration',
    'Love',
    'Work',
  ];

  static Iterable<(String, String)> get emojiAutocompleteCatalog =>
      _emojiSections.expand((section) => section.$2);

  late MediaPickerTab _tab;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final List<_PickerEntry> _favorites = <_PickerEntry>[];
  final Map<String, YapinGif> _gifCategoryPreviews = <String, YapinGif>{};
  List<YapinSticker> _stickers = const <YapinSticker>[];
  List<YapinGif> _gifs = const <YapinGif>[];
  Timer? _searchDebounce;
  int _gifSearchSerial = 0;
  bool _favoritesLoaded = false;
  bool _stickersLoading = false;
  bool _gifLoading = false;
  String? _gifError;

  String get _favoriteKey => 'piko_media_favorites_${widget.userId}';

  @override
  void initState() {
    super.initState();
    _tab = widget.emojisOnly ? MediaPickerTab.emojis : widget.initialTab;
    _loadFavorites();
    if (_tab == MediaPickerTab.stickers) _loadStickers();
    if (_tab == MediaPickerTab.gifs) {
      unawaited(_loadGifCategoryPreviews());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _searchFocus.dispose();
    PikoImageCache.scheduleTrimKeepAlive();
    super.dispose();
  }

  void selectTab(MediaPickerTab tab) {
    if (!mounted) return;
    setState(() {
      _tab = tab;
      _searchController.clear();
      _gifs = const <YapinGif>[];
      _gifError = null;
    });
    if (tab == MediaPickerTab.stickers) _loadStickers();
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
      if (mounted) {
        setState(() {
          _favorites
            ..clear()
            ..addAll(parsed);
          _favoritesLoaded = true;
        });
      }
    } on Object {
      if (mounted) setState(() => _favoritesLoaded = true);
    }
  }

  Future<void> _saveFavorites() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _favoriteKey,
        _favorites.map((entry) => jsonEncode(entry.toJson())).toList(),
      );
    } on Object {
      // The picker remains usable when local preference storage is unavailable.
    }
  }

  Future<void> _loadStickers() async {
    if (_stickersLoading || _stickers.isNotEmpty) return;
    setState(() => _stickersLoading = true);
    try {
      final fetched = await widget.onLoadStickers();
      if (mounted) setState(() => _stickers = fetched);
    } on Object {
      if (mounted) setState(() => _stickers = const <YapinSticker>[]);
    } finally {
      if (mounted) setState(() => _stickersLoading = false);
    }
  }

  void _onSearchChanged(String value) {
    setState(() {});
    if (_tab != MediaPickerTab.gifs) return;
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

  void _toggleFavorite(_PickerEntry entry) {
    final index = _favorites.indexWhere((item) => item.key == entry.key);
    setState(() {
      if (index >= 0) {
        _favorites.removeAt(index);
      } else {
        _favorites.insert(0, entry);
      }
    });
    unawaited(_saveFavorites());
  }

  bool _isFavorite(_PickerEntry entry) =>
      _favorites.any((item) => item.key == entry.key);

  List<_PickerEntry> _visibleEntries() {
    final query = _searchController.text.trim().toLowerCase();
    switch (_tab) {
      case MediaPickerTab.emojis:
        final entries = <_PickerEntry>[];
        for (final section in _emojiSections) {
          for (final (name, value) in section.$2) {
            if (query.isEmpty ||
                name.contains(query) ||
                value.contains(query)) {
              entries.add(
                _PickerEntry(
                  type: 'emoji',
                  id: value,
                  label: name,
                  value: value,
                ),
              );
            }
          }
        }
        for (final emoji in widget.emojis.values) {
          if (query.isNotEmpty && !emoji.name.toLowerCase().contains(query)) {
            continue;
          }
          entries.add(
            _PickerEntry(
              type: 'customEmoji',
              id: emoji.id,
              label: emoji.name,
              value: emoji.token,
              imageUrl: YapinMediaUrlBuilder.resolve('emojis', emoji.path),
            ),
          );
        }
        return entries;
      case MediaPickerTab.stickers:
        return _stickers
            .where(
              (sticker) =>
                  query.isEmpty || sticker.name.toLowerCase().contains(query),
            )
            .map(
              (sticker) => _PickerEntry(
                type: 'sticker',
                id: sticker.id,
                label: sticker.name,
                value: '<sticker:${sticker.id}>',
                imageUrl: YapinMediaUrlBuilder.resolve(
                  'stickers',
                  sticker.path,
                ),
              ),
            )
            .toList();
      case MediaPickerTab.gifs:
        return _gifs
            .map(
              (gif) => _PickerEntry(
                type: 'gif',
                id: gif.id,
                label: gif.title,
                value: gif.url,
                imageUrl: gif.previewUrl,
              ),
            )
            .toList();
      case MediaPickerTab.favorites:
        return _favorites
            .where(
              (entry) =>
                  query.isEmpty ||
                  entry.label.toLowerCase().contains(query) ||
                  entry.value.toLowerCase().contains(query),
            )
            .toList();
    }
  }

  void _pick(_PickerEntry entry) {
    if (entry.type == 'emoji' || entry.type == 'customEmoji') {
      widget.onInsertText(entry.value);
    } else {
      widget.onSendMedia(entry.value);
    }
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final entries = _visibleEntries();
    final tabLabel = switch (_tab) {
      MediaPickerTab.gifs => 'Search Klipy',
      MediaPickerTab.favorites => 'Search favorites',
      MediaPickerTab.stickers => 'Search stickers',
      MediaPickerTab.emojis => 'Search emojis',
    };

    return PikoPopoverSurface(
      padding: EdgeInsets.zero,
      borderRadius: 16,
      clipBehavior: Clip.antiAlias,
      child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Column(
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      if (widget.emojisOnly)
                        Text(
                          'Add reaction',
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        )
                      else
                        for (final tab in MediaPickerTab.values)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _TabButton(
                              label: switch (tab) {
                                MediaPickerTab.gifs => 'GIFs',
                                MediaPickerTab.favorites => 'Favorites',
                                MediaPickerTab.stickers => 'Stickers',
                                MediaPickerTab.emojis => 'Emojis',
                              },
                              selected: _tab == tab,
                              onTap: () => selectTab(tab),
                            ),
                          ),
                      const Spacer(),
                      PikoIconButton(
                        icon: LucideIcons.x,
                        tooltip: 'Close picker',
                        size: 30,
                        iconSize: 17,
                        onPressed: widget.onClose,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  PikoInput(
                    controller: _searchController,
                    focusNode: _searchFocus,
                    hintText: tabLabel,
                    prefixIcon: LucideIcons.search,
                    fillColor: colors.composerBg,
                    onChanged: _onSearchChanged,
                    suffix: _searchController.text.isNotEmpty
                        ? PikoIconButton(
                            icon: LucideIcons.x,
                            tooltip: 'Clear search',
                            size: 24,
                            iconSize: 14,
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
            Expanded(
              child: _buildResults(
                colors,
                entries,
                query: _searchController.text,
              ),
            ),
            if (_tab == MediaPickerTab.gifs)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 7),
                decoration: BoxDecoration(
                  color: colors.railBg,
                  border: Border(top: BorderSide(color: colors.border)),
                ),
                child: Text(
                  'Powered by Klipy',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
      ),
    );
  }

  Widget _buildResults(
    PikoColors colors,
    List<_PickerEntry> entries, {
    required String query,
  }) {
    if (_tab == MediaPickerTab.emojis && query.trim().isEmpty) {
      final sections = <(String, List<_PickerEntry>)>[
        for (final section in _emojiSections)
          (
            section.$1,
            <_PickerEntry>[
              for (final (name, value) in section.$2)
                _PickerEntry(
                  type: 'emoji',
                  id: value,
                  label: name,
                  value: value,
                ),
            ],
          ),
        if (widget.emojis.isNotEmpty)
          (
            'Server emojis',
            widget.emojis.values
                .map(
                  (emoji) => _PickerEntry(
                    type: 'customEmoji',
                    id: emoji.id,
                    label: emoji.name,
                    value: emoji.token,
                    imageUrl: YapinMediaUrlBuilder.resolve(
                      'emojis',
                      emoji.path,
                    ),
                  ),
                )
                .toList(),
          ),
      ];
      return CustomScrollView(
        slivers: <Widget>[
          for (final section in sections) ...<Widget>[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 5),
                child: Text(
                  section.$1,
                  style: TextStyle(
                    color: colors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              sliver: SliverGrid(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final entry = section.$2[index];
                  return _PickerTile(
                    entry: entry,
                    favorite: _isFavorite(entry),
                    tab: MediaPickerTab.emojis,
                    onPick: () => _pick(entry),
                    onToggleFavorite: () => _toggleFavorite(entry),
                  );
                }, childCount: section.$2.length),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 52,
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                ),
              ),
            ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 12)),
        ],
      );
    }
    if (_tab == MediaPickerTab.gifs &&
        query.trim().isEmpty &&
        _gifs.isEmpty &&
        !_gifLoading) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Find the right GIF',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              'Choose a category or search for a GIF.',
              style: TextStyle(color: colors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 14),
            Expanded(
              child: GridView.count(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 2.45,
                children: <Widget>[
                  for (final suggestion in _gifCategories)
                    _SuggestionTile(
                      label: suggestion,
                      imageUrl: _gifCategoryPreviews[suggestion]?.previewUrl,
                      onTap: () {
                        final query = suggestion == 'Trending'
                            ? 'trending'
                            : suggestion;
                        _searchController.text = query;
                        _onSearchChanged(query);
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (_gifLoading || (_tab == MediaPickerTab.stickers && _stickersLoading)) {
      return const Center(child: PikoSpinner());
    }
    if (_gifError != null) return _EmptyPickerState(message: _gifError!);
    if (_tab == MediaPickerTab.favorites && !_favoritesLoaded) {
      return const Center(child: PikoSpinner());
    }
    if (entries.isEmpty) {
      final message = switch (_tab) {
        MediaPickerTab.gifs => 'No GIFs found. Try another search.',
        MediaPickerTab.favorites => 'Save emojis, stickers, or GIFs here.',
        MediaPickerTab.stickers => 'No stickers are available in this server.',
        MediaPickerTab.emojis => 'No emojis match that search.',
      };
      return _EmptyPickerState(message: message);
    }

    final gridCount = switch (_tab) {
      MediaPickerTab.gifs => 3,
      MediaPickerTab.stickers => 5,
      MediaPickerTab.emojis => 9,
      MediaPickerTab.favorites => 7,
    };
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: gridCount,
        mainAxisSpacing: _tab == MediaPickerTab.emojis ? 5 : 10,
        crossAxisSpacing: _tab == MediaPickerTab.emojis ? 5 : 10,
        childAspectRatio: _tab == MediaPickerTab.gifs ? 1.22 : 1,
      ),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        return _PickerTile(
          entry: entry,
          favorite: _isFavorite(entry),
          tab: _tab,
          onPick: () => _pick(entry),
          onToggleFavorite: () => _toggleFavorite(entry),
        );
      },
    );
  }
}

class _PickerEntry {
  const _PickerEntry({
    required this.type,
    required this.id,
    required this.label,
    required this.value,
    this.imageUrl,
  });

  final String type;
  final String id;
  final String label;
  final String value;
  final String? imageUrl;

  String get key => '$type:$id';

  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': type,
    'id': id,
    'label': label,
    'value': value,
    if (imageUrl != null) 'image_url': imageUrl,
  };

  factory _PickerEntry.fromJson(Map<String, dynamic> json) => _PickerEntry(
    type: (json['type'] ?? 'emoji').toString(),
    id: (json['id'] ?? '').toString(),
    label: (json['label'] ?? '').toString(),
    value: (json['value'] ?? '').toString(),
    imageUrl: json['image_url'] is String ? json['image_url'] as String : null,
  );
}

class _TabButton extends StatefulWidget {
  const _TabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_TabButton> createState() => _TabButtonState();
}

class _TabButtonState extends State<_TabButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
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
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
            decoration: BoxDecoration(
              color: widget.selected
                  ? colors.activeItemBg
                  : (_hovered ? colors.hoverBg : Colors.transparent),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(
              widget.label,
              style: TextStyle(
                color: widget.selected
                    ? colors.textPrimary
                    : colors.textSecondary,
                fontSize: 13,
                fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PickerTile extends StatefulWidget {
  const _PickerTile({
    required this.entry,
    required this.favorite,
    required this.tab,
    required this.onPick,
    required this.onToggleFavorite,
  });

  final _PickerEntry entry;
  final bool favorite;
  final MediaPickerTab tab;
  final VoidCallback onPick;
  final VoidCallback onToggleFavorite;

  @override
  State<_PickerTile> createState() => _PickerTileState();
}

class _PickerTileState extends State<_PickerTile> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final isEmoji = widget.entry.type == 'emoji';
    final isGif = widget.entry.type == 'gif';
    final size = widget.tab == MediaPickerTab.emojis ? 42.0 : 78.0;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: PikoTooltip(
              label: widget.entry.label,
              child: AnimatedScale(
                scale: _pressed ? 0.96 : 1.0,
                duration: PikoMotion.instant,
                curve: PikoMotion.curve,
                child: Material(
                  color: _hovered ? colors.hoverBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: widget.onPick,
                    onTapDown: (_) => setState(() => _pressed = true),
                    onTapUp: (_) => setState(() => _pressed = false),
                    onTapCancel: () => setState(() => _pressed = false),
                    child: Center(
                      child: isEmoji
                          ? Text(
                              widget.entry.value,
                              style: const TextStyle(fontSize: 27),
                            )
                          : widget.entry.imageUrl == null
                          ? Icon(
                              LucideIcons.imageOff,
                              size: 22,
                              color: colors.textMuted,
                            )
                          : PikoMediaImage(
                              url: widget.entry.imageUrl!,
                              width: isGif ? double.infinity : size,
                              height: isGif ? double.infinity : size,
                              cacheWidth: isGif ? 256 : 128,
                              cacheHeight: isGif ? 256 : 128,
                              fit: BoxFit.contain,
                              errorWidget: Icon(
                                LucideIcons.imageOff,
                                size: 22,
                                color: colors.textMuted,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (_hovered || widget.favorite)
            Positioned(
              top: 1,
              right: 1,
              child: PikoTooltip(
                label: widget.favorite ? 'Remove favorite' : 'Add favorite',
                child: Material(
                  color: colors.surfaceElevated,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: widget.onToggleFavorite,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        LucideIcons.star,
                        size: 15,
                        color: widget.favorite
                            ? colors.accent
                            : colors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (isGif && widget.entry.label.isNotEmpty)
            Positioned(
              left: 4,
              right: 4,
              bottom: 4,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    widget.entry.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 10),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SuggestionTile extends StatefulWidget {
  const _SuggestionTile({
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
      child: Material(
        color: _hovered ? colors.hoverBg : colors.composerBg,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(9),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              if (widget.imageUrl != null)
                PikoMediaImage(
                  url: widget.imageUrl!,
                  fit: BoxFit.cover,
                  cacheWidth: 384,
                  cacheHeight: 256,
                ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      Colors.black.withValues(alpha: .1),
                      Colors.black.withValues(alpha: .72),
                    ],
                  ),
                ),
              ),
              Center(
                child: Text(
                  widget.label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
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

class _EmptyPickerState extends StatelessWidget {
  const _EmptyPickerState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(color: colors.textMuted, fontSize: 13),
        ),
      ),
    );
  }
}
