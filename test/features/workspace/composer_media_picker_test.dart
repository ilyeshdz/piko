import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/emoji.dart';
import 'package:piko/core/models/media_picker.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/features/workspace/widgets/composer_media_picker.dart';
import 'package:piko/ui/piko_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _host(Widget child, {double width = 420, double height = 460}) {
  return MaterialApp(
    theme: PikoTheme.forPreset(PikoThemePreset.obsidian),
    home: Scaffold(
      body: Center(
        child: SizedBox(width: width, height: height, child: child),
      ),
    ),
  );
}

const _servers = <YapinServer>[
  YapinServer(id: 's-1', name: 'Piko HQ', ownerId: 'u-me'),
  YapinServer(id: 's-2', name: 'Second Space', ownerId: 'u-me'),
];

const _emojis = <String, YapinEmoji>{
  'e-1': YapinEmoji(
    id: 'e-1',
    name: 'party',
    path: '/emojis/party.svg',
    serverId: 's-1',
  ),
  'e-2': YapinEmoji(
    id: 'e-2',
    name: 'party-cat',
    path: '/emojis/party-cat.svg',
    serverId: 's-2',
  ),
};

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    'renders compact tabs, rail categories and server groups, and searches all emojis',
    (tester) async {
      String? inserted;
      var closed = false;

      await tester.pumpWidget(
        _host(
          ComposerMediaPicker(
            userId: 'u-me',
            initialTab: MediaPickerTab.emojis,
            emojis: _emojis,
            servers: _servers,
            onLoadStickers: () async => const <YapinSticker>[],
            onSearchGifs: (_) async => const <YapinGif>[],
            onInsertText: (value) => inserted = value,
            onSendMedia: (_) {},
            onClose: () => closed = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PikoPopoverSurface), findsOneWidget);
      // Tabs use readable labels instead of icon-only buttons.
      for (final tab in const <(String, String)>[
        ('Emojis', 'emojis'),
        ('Stickers', 'stickers'),
        ('GIFs', 'gifs'),
        ('Favorites', 'favorites'),
      ]) {
        expect(
          find.byKey(ValueKey<String>('picker-tab-${tab.$2}')),
          findsOneWidget,
        );
        expect(find.text(tab.$1), findsOneWidget);
      }
      expect(
        find.byWidgetPredicate(
          (widget) => widget is PikoIconButton && widget.tooltip == 'Emojis',
        ),
        findsNothing,
      );
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is PikoIconButton && widget.tooltip == 'Close picker',
        ),
        findsOneWidget,
      );
      expect(find.text('Frequently Used'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('rail-frequent-emojis')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('frequent-emojis:emoji:👍')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('rail-emoji-category-smileys')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('rail-emoji-server-s-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('rail-emoji-server-s-2')),
        findsOneWidget,
      );
      // Order: Frequently Used, then server groups, built-in categories last.
      final frequentY = tester
          .getTopLeft(
            find.byKey(const ValueKey<String>('rail-frequent-emojis')),
          )
          .dy;
      final serverY = tester
          .getTopLeft(
            find.byKey(const ValueKey<String>('rail-emoji-server-s-1')),
          )
          .dy;
      final categoryY = tester
          .getTopLeft(
            find.byKey(const ValueKey<String>('rail-emoji-category-smileys')),
          )
          .dy;
      expect(frequentY, lessThan(serverY));
      expect(serverY, lessThan(categoryY));
      expect(find.text('Piko HQ'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('rail-emoji-category-smileys')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Smileys & people'), findsOneWidget);

      // Search spans built-in emojis and custom emojis from every server.
      await tester.enterText(find.byType(TextField), 'rocket');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('search-emoji:🚀')),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField), 'party');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('search-customEmoji:e-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('search-customEmoji:e-2')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('search-customEmoji:e-2')),
      );
      await tester.pumpAndSettle();

      expect(inserted, '<:party-cat:e-2>');
      expect(closed, isTrue);
    },
  );

  testWidgets('persists frequently used entries per user and restores them', (
    tester,
  ) async {
    String? inserted;
    var closed = false;

    await tester.pumpWidget(
      _host(
        ComposerMediaPicker(
          key: const ValueKey<String>('picker-initial'),
          userId: 'u-me',
          initialTab: MediaPickerTab.emojis,
          emojis: _emojis,
          servers: _servers,
          onLoadStickers: () async => const <YapinSticker>[],
          onSearchGifs: (_) async => const <YapinGif>[],
          onInsertText: (value) => inserted = value,
          onSendMedia: (_) {},
          onClose: () => closed = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'party-cat');
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('search-customEmoji:e-2')),
    );
    await tester.pumpAndSettle();

    expect(inserted, '<:party-cat:e-2>');
    expect(closed, isTrue);

    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList('piko_media_usage_u-me');
    expect(saved, isNotNull);
    expect(saved, hasLength(1));
    final record = jsonDecode(saved!.single) as Map<String, dynamic>;
    final entry = record['entry'] as Map<String, dynamic>;
    expect(entry['id'], 'e-2');
    expect(entry['value'], '<:party-cat:e-2>');
    expect(record['count'], 1);

    // A fresh picker for the same user restores the Frequently Used section.
    await tester.pumpWidget(
      _host(
        ComposerMediaPicker(
          key: const ValueKey<String>('picker-restore'),
          userId: 'u-me',
          initialTab: MediaPickerTab.emojis,
          emojis: _emojis,
          servers: _servers,
          onLoadStickers: () async => const <YapinSticker>[],
          onSearchGifs: (_) async => const <YapinGif>[],
          onInsertText: (_) {},
          onSendMedia: (_) {},
          onClose: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Frequently Used'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('rail-frequent-emojis')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('frequent-emojis:customEmoji:e-2')),
      findsOneWidget,
    );

    // Frequent entries are isolated per user.
    await tester.pumpWidget(
      _host(
        ComposerMediaPicker(
          key: const ValueKey<String>('picker-other'),
          userId: 'u-other',
          initialTab: MediaPickerTab.emojis,
          emojis: _emojis,
          servers: _servers,
          onLoadStickers: () async => const <YapinSticker>[],
          onSearchGifs: (_) async => const <YapinGif>[],
          onInsertText: (_) {},
          onSendMedia: (_) {},
          onClose: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Other users still get the fallback Frequently Used row, but never see
    // another user's usage history.
    expect(find.text('Frequently Used'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('rail-frequent-emojis')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('frequent-emojis:customEmoji:e-2')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('frequent-emojis:emoji:👍')),
      findsOneWidget,
    );
  });

  testWidgets('server rail jumps to groups and collapses server sections', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        ComposerMediaPicker(
          userId: 'u-me',
          initialTab: MediaPickerTab.emojis,
          emojis: _emojis,
          servers: _servers,
          onLoadStickers: () async => const <YapinSticker>[],
          onSearchGifs: (_) async => const <YapinGif>[],
          onInsertText: (_) {},
          onSendMedia: (_) {},
          onClose: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Server groups are shown first and are immediately reachable.
    expect(find.text('Piko HQ'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('emoji-server-s-1:customEmoji:e-1')),
      findsOneWidget,
    );

    await tester.tap(find.text('Piko HQ'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('emoji-server-s-1:customEmoji:e-1')),
      findsNothing,
    );
    expect(find.text('Piko HQ'), findsOneWidget);

    await tester.tap(find.text('Piko HQ'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('emoji-server-s-1:customEmoji:e-1')),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const ValueKey<String>('rail-emoji-server-s-2')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('emoji-server-s-2:customEmoji:e-2')),
      findsOneWidget,
    );
  });

  testWidgets(
    'stickers use server sections, frequent stickers, and cross-server search',
    (tester) async {
      String? sent;
      var closed = false;
      var loadCount = 0;

      await tester.pumpWidget(
        _host(
          ComposerMediaPicker(
            userId: 'u-me',
            initialTab: MediaPickerTab.stickers,
            emojis: _emojis,
            servers: _servers,
            onLoadStickers: () async {
              loadCount++;
              return const <YapinSticker>[
                YapinSticker(
                  id: 'st-1',
                  name: 'party cat',
                  path: '/stickers/cat.png',
                  serverId: 's-1',
                ),
                YapinSticker(
                  id: 'st-2',
                  name: 'party dog',
                  path: '/stickers/dog.png',
                  serverId: 's-2',
                ),
              ];
            },
            onSearchGifs: (_) async => const <YapinGif>[],
            onInsertText: (_) {},
            onSendMedia: (value) => sent = value,
            onClose: () => closed = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(loadCount, 1);
      expect(find.text('Piko HQ'), findsOneWidget);
      expect(find.text('Second Space'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('rail-sticker-server-s-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('rail-sticker-server-s-2')),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField), 'dog');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('search-sticker:st-2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('search-sticker:st-1')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('search-sticker:st-2')),
      );
      await tester.pumpAndSettle();
      expect(sent, '<sticker:st-2>');
      expect(closed, isTrue);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('piko_media_usage_u-me'), isNotEmpty);
    },
  );

  testWidgets('sticker context menu saves to the shared favorites tab', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        ComposerMediaPicker(
          userId: 'u-me',
          initialTab: MediaPickerTab.stickers,
          emojis: _emojis,
          servers: _servers,
          onLoadStickers: () async => const <YapinSticker>[
            YapinSticker(
              id: 'st-favorite',
              name: 'Favorite sticker',
              path: '/stickers/favorite.png',
              serverId: 's-1',
            ),
          ],
          onSearchGifs: (_) async => const <YapinGif>[],
          onInsertText: (_) {},
          onSendMedia: (_) {},
          onClose: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    final sticker = find.byKey(
      const ValueKey<String>('sticker-server-s-1:sticker:st-favorite'),
    );
    expect(sticker, findsOneWidget);
    await tester.tap(sticker, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.text('Add to favorites'), findsOneWidget);

    await tester.tap(find.text('Add to favorites'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    final favorites = prefs.getStringList('piko_media_favorites_u-me');
    expect(favorites, isNotEmpty);
    final favoritesPickerKey = GlobalKey<ComposerMediaPickerState>();
    await tester.pumpWidget(
      _host(
        ComposerMediaPicker(
          key: favoritesPickerKey,
          userId: 'u-me',
          initialTab: MediaPickerTab.favorites,
          emojis: _emojis,
          servers: _servers,
          onLoadStickers: () async => const <YapinSticker>[],
          onSearchGifs: (_) async => const <YapinGif>[],
          onInsertText: (_) {},
          onSendMedia: (_) {},
          onClose: () {},
        ),
      ),
    );
    await favoritesPickerKey.currentState!.favoritesReady;
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('favorite-sticker:st-favorite')),
      findsOneWidget,
    );
    expect(favorites!.single, contains('st-favorite'));
  });

  testWidgets('favorites tab renders saved emoji, sticker and GIF entries', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'piko_media_favorites_u-me': <String>[
        jsonEncode(<String, String>{
          'type': 'emoji',
          'id': '👍',
          'label': 'thumbs up',
          'value': '👍',
        }),
        jsonEncode(<String, String>{
          'type': 'sticker',
          'id': 'st-1',
          'label': 'party sticker',
          'value': '<sticker:st-1>',
          'image_url': 'https://example.com/sticker.png',
        }),
        jsonEncode(<String, String>{
          'type': 'gif',
          'id': 'g-1',
          'label': 'party GIF',
          'value': 'https://example.com/party.gif',
          'image_url': 'https://example.com/party.png',
        }),
      ],
    });
    final pickerKey = GlobalKey<ComposerMediaPickerState>();
    await tester.pumpWidget(
      _host(
        ComposerMediaPicker(
          key: pickerKey,
          userId: 'u-me',
          initialTab: MediaPickerTab.favorites,
          emojis: _emojis,
          servers: _servers,
          onLoadStickers: () async => const <YapinSticker>[],
          onSearchGifs: (_) async => const <YapinGif>[],
          onInsertText: (_) {},
          onSendMedia: (_) {},
          onClose: () {},
        ),
      ),
    );
    await pickerKey.currentState!.favoritesReady;
    await tester.pumpAndSettle();

    expect(find.text('Save emojis, stickers, or GIFs here.'), findsNothing);
    expect(find.byType(GridView), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('favorite-emoji:👍')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('favorite-sticker:st-1')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('favorite-gif:g-1')),
      findsOneWidget,
    );
  });

  testWidgets('GIF tab shows suggestions, searches, and sends a selected GIF', (
    tester,
  ) async {
    final queries = <String>[];
    String? sent;
    var closed = false;

    await tester.pumpWidget(
      _host(
        ComposerMediaPicker(
          userId: 'u-me',
          initialTab: MediaPickerTab.gifs,
          emojis: _emojis,
          servers: _servers,
          onLoadStickers: () async => const <YapinSticker>[],
          onSearchGifs: (query) async {
            queries.add(query);
            if (query == 'cats') {
              return const <YapinGif>[
                YapinGif(
                  id: 'g-1',
                  url: 'https://example.com/cat.gif',
                  previewUrl: 'https://example.com/cat.png',
                  title: 'Cat dance',
                ),
              ];
            }
            return const <YapinGif>[];
          },
          onInsertText: (_) {},
          onSendMedia: (value) => sent = value,
          onClose: () => closed = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Trending'), findsOneWidget);
    expect(find.text('Reactions'), findsOneWidget);
    final suggestionSize = tester.getSize(
      find.byKey(const ValueKey<String>('gif-suggestion-Trending')),
    );
    expect(suggestionSize.height, greaterThanOrEqualTo(70));

    await tester.enterText(find.byType(TextField), 'cats');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    expect(queries, contains('cats'));
    expect(find.byKey(const ValueKey<String>('gif-gif:g-1')), findsOneWidget);
    final gifSize = tester.getSize(
      find.byKey(const ValueKey<String>('gif-gif:g-1')),
    );
    expect(gifSize.width, greaterThan(150));
    expect(gifSize.height, greaterThan(140));

    await tester.tap(find.byKey(const ValueKey<String>('gif-gif:g-1')));
    await tester.pumpAndSettle();
    expect(sent, 'https://example.com/cat.gif');
    expect(closed, isTrue);
  });

  testWidgets('GIF search surfaces a recoverable error state', (tester) async {
    await tester.pumpWidget(
      _host(
        ComposerMediaPicker(
          userId: 'u-me',
          initialTab: MediaPickerTab.gifs,
          emojis: _emojis,
          servers: _servers,
          onLoadStickers: () async => const <YapinSticker>[],
          onSearchGifs: (query) async {
            if (query == 'oops') throw StateError('network down');
            return const <YapinGif>[];
          },
          onInsertText: (_) {},
          onSendMedia: (_) {},
          onClose: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'oops');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    expect(find.text('GIF search could not load. Try again.'), findsOneWidget);
  });

  testWidgets(
    'reaction mode hides tabs, toggles super reaction, and picks immediately',
    (tester) async {
      var selected = false;
      final changed = <bool>[];
      String? inserted;
      var closed = false;

      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (context, setState) => ComposerMediaPicker(
              userId: 'u-me',
              initialTab: MediaPickerTab.gifs,
              emojisOnly: true,
              emojis: _emojis,
              servers: _servers,
              superReaction: selected,
              showSuperReactionToggle: true,
              onSuperReactionChanged: (value) {
                changed.add(value);
                setState(() => selected = value);
              },
              onLoadStickers: () async => const <YapinSticker>[],
              onSearchGifs: (_) async => const <YapinGif>[],
              onInsertText: (value) => inserted = value,
              onSendMedia: (_) {},
              onClose: () => closed = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PikoSuperReactionToggle), findsOneWidget);
      expect(find.text('Add reaction'), findsOneWidget);
      expect(find.text('Search emoji'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is PikoIconButton && widget.tooltip == 'GIFs',
        ),
        findsNothing,
      );

      await tester.tap(find.byType(PikoSuperReactionToggle));
      await tester.pumpAndSettle();
      expect(changed, <bool>[true]);
      expect(find.text('Super reaction'), findsOneWidget);
      expect(
        tester
            .widget<PikoSuperReactionToggle>(
              find.byType(PikoSuperReactionToggle),
            )
            .selected,
        isTrue,
      );

      final emojiTile = find.byKey(
        const ValueKey<String>('emoji-category-smileys:emoji:😀'),
      );
      expect(emojiTile, findsOneWidget);
      final tileSize = tester.getSize(emojiTile);
      expect(tileSize.width, greaterThanOrEqualTo(40));
      expect(tileSize.height, greaterThanOrEqualTo(40));

      await tester.tap(emojiTile);
      await tester.pumpAndSettle();
      expect(inserted, '😀');
      expect(closed, isTrue);
    },
  );
}
