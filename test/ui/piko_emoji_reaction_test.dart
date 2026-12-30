import 'package:flutter/gestures.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/features/workspace/widgets/rich_text_renderer.dart';
import 'package:piko/ui/piko_ui.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: PikoTheme.forPreset(PikoThemePreset.obsidian),
    home: Scaffold(body: Center(child: child)),
  );
}

Future<TestGesture> _hover(WidgetTester tester, Finder target) async {
  final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await gesture.addPointer(location: Offset.zero);
  addTearDown(gesture.removePointer);
  await gesture.moveTo(tester.getCenter(target));
  await tester.pump();
  return gesture;
}

void main() {
  test('emoji catalog exposes Discord-style categories and Fluent assets', () {
    expect(kPikoEmojiCategories.map((category) => category.label), <String>[
      'Smileys & people',
      'Animals & nature',
      'Food & drink',
      'Activities',
      'Travel & places',
      'Objects',
      'Symbols',
      'Flags',
    ]);
    expect(kPikoEmojiCatalog.length, greaterThan(500));
    expect(pikoEmojiName('🚀'), 'rocket');
    expect(pikoEmojiSearchText('🚀'), contains('rocket'));
    expect(PikoFluentEmoji.hasAsset('🚀'), isTrue);
    expect(
      PikoFluentEmoji.assetPathFor('🚀'),
      'assets/emojis/fluent/1f680.svg',
    );
    expect(PikoFluentEmoji.hasAsset('X'), isFalse);
    expect(PikoFluentEmoji.hasTwemojiAsset('🚀'), isTrue);
    expect(
      PikoFluentEmoji.twemojiAssetPathFor('🚀'),
      'assets/emojis/twemoji/1f680.svg',
    );
  });

  test('pikoSplitEmojiText keeps multi-codepoint emoji intact', () {
    final runs = pikoSplitEmojiText('Hi ❤️‍🔥 and 🚀!').toList();
    expect(runs.map((run) => run.text), <String>[
      'Hi ',
      '❤️‍🔥',
      ' and ',
      '🚀',
      '!',
    ]);
    expect(runs.map((run) => run.isEmoji), <bool>[
      false,
      true,
      false,
      true,
      false,
    ]);
  });

  testWidgets(
    'PikoFluentEmoji renders bundled SVGs and falls back for unknown',
    (tester) async {
      await tester.pumpWidget(_wrap(const PikoFluentEmoji(value: '🚀')));
      await tester.pumpAndSettle();
      expect(find.byType(SvgPicture), findsOneWidget);

      await tester.pumpWidget(_wrap(const PikoFluentEmoji(value: 'X')));
      await tester.pumpAndSettle();
      expect(find.byType(SvgPicture), findsNothing);
      expect(find.text('X'), findsOneWidget);
    },
  );

  testWidgets('PikoFluentEmoji follows the selected emoji set', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const PikoEmojiSetScope(
          emojiSet: PikoEmojiSet.system,
          child: PikoFluentEmoji(value: '🚀'),
        ),
      ),
    );
    expect(find.byType(SvgPicture), findsNothing);
    expect(find.text('🚀'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        const PikoEmojiSetScope(
          emojiSet: PikoEmojiSet.fluent,
          child: PikoFluentEmoji(value: '🚀'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SvgPicture), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        const PikoEmojiSetScope(
          emojiSet: PikoEmojiSet.twemoji,
          child: PikoFluentEmoji(value: '🚀'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final twemoji = tester.widget<SvgPicture>(find.byType(SvgPicture));
    expect(twemoji.bytesLoader, isA<SvgAssetLoader>());
    expect(
      (twemoji.bytesLoader as SvgAssetLoader).assetName,
      'assets/emojis/twemoji/1f680.svg',
    );
  });

  testWidgets('PikoRichText renders standard emoji with Fluent artwork', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const PikoRichText(text: 'Launch 🚀 now', interactive: false)),
    );
    await tester.pumpAndSettle();

    final emoji = find.byWidgetPredicate(
      (widget) => widget is PikoFluentEmoji && widget.value == '🚀',
    );
    expect(emoji, findsOneWidget);
    expect(find.textContaining('Launch', findRichText: true), findsOneWidget);
  });

  testWidgets('PikoSuperReactionToggle animates, toggles and shows tooltip', (
    tester,
  ) async {
    var selected = false;
    final changes = <bool>[];

    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => PikoSuperReactionToggle(
            selected: selected,
            onChanged: (value) {
              changes.add(value);
              setState(() => selected = value);
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PikoSuperStar), findsOneWidget);
    expect(
      tester
          .widget<PikoSuperReactionToggle>(find.byType(PikoSuperReactionToggle))
          .selected,
      isFalse,
    );

    final gesture = await _hover(tester, find.byType(PikoSuperReactionToggle));
    expect(find.text('Super reaction'), findsOneWidget);
    expect(find.text('Off · click to send a super reaction'), findsOneWidget);

    await tester.tap(find.byType(PikoSuperReactionToggle));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(changes, <bool>[true]);
    expect(
      tester
          .widget<PikoSuperReactionToggle>(find.byType(PikoSuperReactionToggle))
          .selected,
      isTrue,
    );
    // The switch animates its thumb and replays a golden shimmer when turned on.
    expect(
      find.descendant(
        of: find.byType(PikoSuperReactionToggle),
        matching: find.byType(AnimatedAlign),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(PikoSuperReactionToggle),
        matching: find.byType(PikoSuperShimmer),
      ),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
    final tooltip = tester.widget<PikoTooltip>(
      find.descendant(
        of: find.byType(PikoSuperReactionToggle),
        matching: find.byType(PikoTooltip),
      ),
    );
    expect(tooltip.description, 'On · pick an emoji to send a super reaction');
    await gesture.moveTo(Offset.zero);
    await tester.pumpAndSettle();
  });

  testWidgets('PikoReactionPill renders standard and golden super variants', (
    tester,
  ) async {
    var taps = 0;

    await tester.pumpWidget(
      _wrap(
        PikoReactionPill(
          emoji: const PikoFluentEmoji(value: '👍', size: 17),
          count: 3,
          reacted: true,
          tooltipLabel: 'thumbs up',
          tooltipDescription: 'Click to remove reaction',
          onTap: () => taps++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('3'), findsOneWidget);
    expect(find.byType(PikoSuperStar), findsNothing);
    await tester.tap(find.byType(PikoReactionPill));
    expect(taps, 1);
    final mouseRegions = tester.widgetList<MouseRegion>(
      find.descendant(
        of: find.byType(PikoReactionPill),
        matching: find.byType(MouseRegion),
      ),
    );
    expect(
      mouseRegions.any((region) => region.cursor == SystemMouseCursors.click),
      isTrue,
    );

    await tester.pumpWidget(
      _wrap(
        PikoReactionPill(
          emoji: const PikoFluentEmoji(value: '🔥', size: 17),
          count: 5,
          reacted: true,
          isSuper: true,
          onTap: () {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('5'), findsOneWidget);
    expect(find.byIcon(LucideIcons.sparkles), findsNothing);

    await _hover(tester, find.byType(PikoReactionPill));
    expect(find.text('Super reaction'), findsOneWidget);
    expect(
      find.text('Super reactions add golden shimmer to this message.'),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
  });

  testWidgets('PikoReactionPill replays shimmer every hover', (tester) async {
    await tester.pumpWidget(
      _wrap(
        PikoReactionPill(
          emoji: const PikoFluentEmoji(value: '🔥', size: 17),
          count: 5,
          reacted: true,
          isSuper: true,
          onTap: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    Iterable<double> pillScales() => tester
        .widgetList<Transform>(
          find.descendant(
            of: find.byType(PikoReactionPill),
            matching: find.byType(Transform),
          ),
        )
        .map((transform) => transform.transform.storage[0]);
    expect(pillScales().any((scale) => scale > 1.05), isFalse);

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);

    for (var replay = 0; replay < 2; replay++) {
      await gesture.moveTo(tester.getCenter(find.byType(PikoReactionPill)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(pillScales().any((scale) => scale > 1.05), isTrue);
      await tester.pumpAndSettle();
      expect(pillScales().any((scale) => scale > 1.05), isFalse);
      await gesture.moveTo(Offset.zero);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('PikoReactionPill shimmers when upgraded to a super reaction', (
    tester,
  ) async {
    var isSuper = false;
    var count = 1;

    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              PikoReactionPill(
                emoji: const PikoFluentEmoji(value: '🔥', size: 17),
                count: count,
                isSuper: isSuper,
                onTap: () {},
              ),
              TextButton(
                onPressed: () => setState(() {
                  isSuper = true;
                  count = 2;
                }),
                child: const Text('Upgrade'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(LucideIcons.sparkles), findsNothing);

    await tester.tap(find.text('Upgrade'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final scales = tester
        .widgetList<Transform>(
          find.descendant(
            of: find.byType(PikoReactionPill),
            matching: find.byType(Transform),
          ),
        )
        .map((transform) => transform.transform.storage[0]);
    expect(scales.any((scale) => scale > 1.05), isTrue);
    expect(find.text('2'), findsOneWidget);

    await tester.pumpAndSettle();
    final settledScales = tester
        .widgetList<Transform>(
          find.descendant(
            of: find.byType(PikoReactionPill),
            matching: find.byType(Transform),
          ),
        )
        .map((transform) => transform.transform.storage[0]);
    expect(settledScales.any((scale) => scale > 1.05), isFalse);
  });
}
