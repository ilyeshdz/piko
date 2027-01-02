import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'dart:ui' as ui show Image;

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/services.dart';
import 'package:piko/core/network/yapin_media_url.dart';
import 'package:piko/core/platform/memory_budget.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/profile.dart';
import 'package:piko/ui/piko_ui.dart';

Widget _wrap(Widget child, {PikoThemePreset preset = PikoThemePreset.oled}) {
  return MaterialApp(
    theme: PikoTheme.forPreset(preset),
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  test(
    'paused artwork preserves signed URLs and uses separate playback keys',
    () {
      ImageProvider<Object> provider(String url, {bool paused = true}) =>
          PikoImageCache.decorativeProvider(
            url,
            paused: paused,
            maxWidth: 96,
            maxHeight: 48,
          );
      const url = 'https://example.com/overlay.GIF?signature=example';
      final still = provider(url) as PikoStillImage;
      expect(still.source, const NetworkImage(url));
      expect(still, provider(url));
      expect(still, isNot(PikoStillImage(still.source, width: 48, height: 48)));
      expect(provider(url, paused: false), isA<ResizeImage>());
      expect(
        provider('https://example.com/a.deco.webp'),
        isA<PikoStillImage>(),
      );
      expect(provider('https://example.com/a.still.webp'), isA<ResizeImage>());
      expect(
        provider('https://example.com/p.png?file=a.gif'),
        isA<ResizeImage>(),
      );
    },
  );

  testWidgets('paused decorations cache only one fitted GIF frame', (
    tester,
  ) async {
    // Two 4×2 frames, red followed by blue.
    final source = MemoryImage(
      base64Decode(
        'R0lGODlhBAACAIAAAP8AAAAA/yH5BAAKAAAALAAAAAAEAAIAAAIHBEEQBEEQBQAh+QQACgAAACwAAAAABAACAAACBwzDMAzDMAUAOw==',
      ),
    );
    final still = PikoStillImage(source, width: 2, height: 2);
    await tester.pumpWidget(_wrap(Image(image: still)));
    for (var i = 0; i < 50; i++) {
      if (tester.widget<RawImage>(find.byType(RawImage)).image != null) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    final image = tester.widget<RawImage>(find.byType(RawImage)).image!;
    expect(image.width, 2);
    expect(image.height, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.widget<RawImage>(find.byType(RawImage)).image, same(image));
    expect(PaintingBinding.instance.imageCache.containsKey(source), isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    await still.evict();
  });

  testWidgets(
    'decorative GIFs use a still until hovered and respect reduced motion',
    (tester) async {
      const url = 'https://files.yapper.website/icons/test.gif';
      expect(YapinMediaUrlBuilder.decorativeStill(url), '$url.still.webp');
      expect(
        YapinMediaUrlBuilder.decorativeStill('$url?signature=example'),
        isNull,
      );
      expect(
        YapinMediaUrlBuilder.decorativeStill(
          'https://example.com/icons/test.gif',
        ),
        isNull,
      );
      Widget app(PikoCosmeticsConfig config) => _wrap(
        PikoCosmeticsScope(
          config: config,
          child: const PikoServerIcon(initials: 'P', imageUrl: url),
        ),
      );
      bool ticking() =>
          TickerMode.valuesOf(tester.element(find.byType(PikoDecorativeImage)))
              .enabled;
      String source() {
        final image = tester.widget<Image>(find.byType(Image).first);
        final provider = (image.image as ResizeImage).imageProvider;
        if (provider is PikoFallbackNetworkImage) {
          expect(provider.fallbackSingleFrame, isTrue);
          return provider.primaryUrl;
        }
        return (provider as NetworkImage).url;
      }

      await tester.pumpWidget(app(const PikoCosmeticsConfig()));
      expect(ticking(), isFalse);
      expect(source(), '$url.still.webp');
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(find.byType(PikoServerIcon)));
      await tester.pump();
      expect(ticking(), isTrue);
      expect(source(), url);
      await tester.pumpWidget(
        app(
          const PikoCosmeticsConfig(
            reduceMotion: true,
            autoplayDecorations: true,
          ),
        ),
      );
      expect(ticking(), isFalse);
      await mouse.moveTo(Offset.zero);
      await tester.pumpWidget(
        app(const PikoCosmeticsConfig(autoplayDecorations: true)),
      );
      expect(ticking(), isTrue);
      await mouse.removePointer();
    },
  );

  testWidgets(
    'PikoFallbackNetworkImage does not leak image handles when disposed',
    (tester) async {
      final bytes = base64Decode(
        'R0lGODlhBAACAIAAAP8AAAAA/yH5BAAKAAAALAAAAAAEAAIAAAIHBEEQBEEQBQAh+QQACgAAACwAAAAABAACAAACBwzDMAzDMAUAOw==',
      );
      final provider = PikoFallbackNetworkImage(
        primaryUrl: 'https://files.yapper.website/avatars/leak-check.png.w96.webp',
        fallbackUrl: 'https://files.yapper.website/avatars/leak-check.png',
        primaryProviderOverride: MemoryImage(bytes),
      );
      final key = await provider.obtainKey(ImageConfiguration.empty);
      final completer = provider.loadImage(
        key,
        PaintingBinding.instance.instantiateImageCodecWithSize,
      );
      final received = Completer<ImageInfo>();
      final listener = ImageStreamListener(
        (info, _) {
          if (!received.isCompleted) {
            received.complete(info);
          } else {
            info.dispose();
          }
        },
        onError: (e, s) {
          if (!received.isCompleted) received.completeError(e, s);
        },
      );
      completer.addListener(listener);
      for (var i = 0; i < 50 && !received.isCompleted; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(received.isCompleted, isTrue);
      final info = await received.future;
      completer.removeListener(listener);
      final openBeforeDispose = info.image.debugGetOpenHandleStackTraces();
      expect(openBeforeDispose, hasLength(1));
      info.dispose();
      expect(info.image.debugDisposed, isTrue);
      PikoImageCache.resetFailedVariantsForTest();
    },
  );

  testWidgets(
    'PikoFallbackNetworkImage falls back to a single frame when still fails',
    (tester) async {
      PikoImageCache.resetFailedVariantsForTest();
      final gifBytes = base64Decode(
        'R0lGODlhBAACAIAAAP8AAAAA/yH5BAAKAAAALAAAAAAEAAIAAAIHBEEQBEEQBQAh+QQACgAAACwAAAAABAACAAACBwzDMAzDMAUAOw==',
      );
      const stillUrl =
          'https://files.yapper.website/avatars/missing-still.gif.still.webp';
      const origUrl = 'https://files.yapper.website/avatars/missing-still.gif';
      final provider = PikoFallbackNetworkImage(
        primaryUrl: stillUrl,
        fallbackUrl: origUrl,
        fallbackSingleFrame: true,
        fallbackWidth: 2,
        fallbackHeight: 2,
        primaryProviderOverride: const _FailingImageProvider(),
        fallbackProviderOverride: MemoryImage(gifBytes),
      );
      await tester.pumpWidget(_wrap(Image(image: provider)));
      for (var i = 0; i < 50; i++) {
        if (tester.widget<RawImage>(find.byType(RawImage)).image != null) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(PikoImageCache.isKnownFailedVariant(stillUrl), isTrue);
      final image = tester.widget<RawImage>(find.byType(RawImage)).image!;
      expect(image.width, 2);
      expect(image.height, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.widget<RawImage>(find.byType(RawImage)).image, same(image));
      await tester.pumpWidget(const SizedBox.shrink());
      await provider.evict();
      PikoImageCache.resetFailedVariantsForTest();
    },
  );

  testWidgets(
    'PikoFallbackNetworkImage forwards TickerMode pause to inner stream',
    (tester) async {
      final gifBytes = base64Decode(
        'R0lGODlhBAACAIAAAP8AAAAA/yH5BAAKAAAALAAAAAAEAAIAAAIHBEEQBEEQBQAh+QQACgAAACwAAAAABAACAAACBwzDMAzDMAUAOw==',
      );
      final provider = PikoFallbackNetworkImage(
        primaryUrl: 'https://files.yapper.website/avatars/paused-inner.gif',
        fallbackUrl: 'https://files.yapper.website/avatars/paused-inner.gif',
        primaryProviderOverride: MemoryImage(gifBytes),
      );
      await tester.pumpWidget(
        _wrap(TickerMode(enabled: false, child: Image(image: provider))),
      );
      for (var i = 0; i < 50; i++) {
        if (tester.widget<RawImage>(find.byType(RawImage)).image != null) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      final firstFrame = tester.widget<RawImage>(find.byType(RawImage)).image!;
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        tester.widget<RawImage>(find.byType(RawImage)).image,
        same(firstFrame),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await provider.evict();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'PikoStillImage cancels cleanly without throwing when disposed early',
    (tester) async {
      final slow = _DelayedImageProvider();
      final still = PikoStillImage(slow, width: 32, height: 32);
      await tester.pumpWidget(_wrap(Image(image: still)));
      await tester.pump();
      // Unmount before the underlying decode finishes.
      await tester.pumpWidget(const SizedBox.shrink());
      final codec = await tester.runAsync(
        () => instantiateImageCodec(
          base64Decode(
            'R0lGODlhBAACAIAAAP8AAAAA/yH5BAAKAAAALAAAAAAEAAIAAAIHBEEQBEEQBQAh+QQACgAAACwAAAAABAACAAACBwzDMAzDMAUAOw==',
          ),
        ),
      );
      final frame = await tester.runAsync(() => codec!.getNextFrame());
      codec!.dispose();
      slow.complete(ImageInfo(image: frame!.image));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      expect(slow.lastCompletedImage?.debugDisposed, isTrue);
      await still.evict();
    },
  );

  testWidgets('PikoTimePicker opens the themed 24-hour time dialog', (
    tester,
  ) async {
    TimeOfDay? selected;
    await tester.pumpWidget(
      _wrap(
        PikoTimePicker(
          value: const TimeOfDay(hour: 22, minute: 30),
          semanticLabel: 'Quiet hours start time',
          onChanged: (value) => selected = value,
        ),
      ),
    );

    expect(find.text('22:30'), findsOneWidget);
    await tester.tap(find.text('22:30'));
    await tester.pumpAndSettle();
    expect(find.byType(TimePickerDialog), findsOneWidget);
    expect(find.text('Quiet hours start time'), findsOneWidget);
    expect(selected, isNull);
  });

  testWidgets('PikoRadioGroup matches the descriptive radio choice pattern', (
    tester,
  ) async {
    var selected = 'all';
    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => PikoRadioGroup<String>(
            heading: 'Who can see your full profile',
            label: 'Profile audience',
            value: selected,
            options: const <PikoRadioOption<String>>[
              PikoRadioOption(
                value: 'all',
                title: 'Friends and all communities',
                description: 'Your full profile is visible to friends and to anyone in your communities',
              ),
              PikoRadioOption(
                value: 'small',
                title: 'Friends and small communities only',
                description: 'Your full profile is visible to friends and members of your communities with 200 or fewer members',
              ),
              PikoRadioOption(
                value: 'friends',
                title: 'Friends only',
                description:
                    'Your full profile is only visible to your friends',
              ),
            ],
            onChanged: (value) => setState(() => selected = value),
          ),
        ),
      ),
    );

    expect(find.text('Who can see your full profile'), findsOneWidget);
    expect(find.text('Friends and all communities'), findsOneWidget);
    expect(
      find.text('Your full profile is only visible to your friends'),
      findsOneWidget,
    );
    expect(
      tester
          .widgetList<Semantics>(find.byType(Semantics))
          .any((node) => node.properties.checked == true),
      isTrue,
    );
    await tester.tap(find.text('Friends only'));
    await tester.pumpAndSettle();
    expect(selected, 'friends');
  });

  testWidgets('PikoMenuList renders notification descriptions and selection', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const PikoMenuList(
          entries: <PikoMenuEntry>[
            PikoMenuEntry(
              label: 'Only @mentions',
              description: 'Pings for @you, your roles and replies',
              checked: true,
            ),
          ],
        ),
      ),
    );

    expect(find.text('Only @mentions'), findsOneWidget);
    expect(find.text('Pings for @you, your roles and replies'), findsOneWidget);
    expect(
      tester
          .widgetList<Semantics>(find.byType(Semantics))
          .any((node) => node.properties.checked == true),
      isTrue,
    );
  });

  testWidgets('PikoButton handles variants, loading, and disabled states', (
    tester,
  ) async {
    var tapped = 0;

    await tester.pumpWidget(
      _wrap(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            PikoButton(label: 'Primary', onPressed: () => tapped++),
            const PikoButton(
              label: 'Secondary',
              variant: PikoButtonVariant.secondary,
            ),
            const PikoButton(label: 'Loading', loading: true, onPressed: null),
          ],
        ),
      ),
    );

    await tester.tap(find.text('Primary'));
    expect(tapped, 1);

    await tester.tap(find.text('Secondary'));
    expect(tapped, 1);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('PikoSettingsSection has a clear section heading and divider', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const PikoSettingsSection(
          title: 'Your themes',
          description: 'Manage your custom themes.',
          child: Text('Theme controls'),
        ),
      ),
    );

    final title = tester.widget<Text>(find.text('Your themes'));
    expect(title.style?.fontSize, 18);
    expect(find.byType(Divider), findsOneWidget);
    expect(find.text('Manage your custom themes.'), findsOneWidget);
  });

  testWidgets('PikoColorField keeps alpha values when editing theme colors', (
    tester,
  ) async {
    String? selected;
    await tester.pumpWidget(
      _wrap(
        PikoColorField(
          label: 'Soft accent',
          value: '#80112233',
          allowAlpha: true,
          onChanged: (value) => selected = value,
        ),
      ),
    );

    await tester.tap(find.text('#80112233'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use color'));
    await tester.pumpAndSettle();
    expect(selected, '#80112233');
  });

  testWidgets('PikoColorField keeps its custom picker below preset swatches', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        PikoColorField(
          label: 'Group color',
          value: '#9B59B6',
          swatches: <String>[
            '#5865F2',
            '#ED4245',
            '#F47B67',
            '#FAA61A',
            '#57F287',
            '#3BA55C',
            '#00AFF4',
            '#EB459E',
            '#9B59B6',
            '#747F8D',
          ],
          onChanged: (_) {},
        ),
      ),
    );

    final swatches = tester.getRect(find.byType(PikoColorSwatchPicker));
    final customButton = tester.getRect(find.byType(PikoButton));
    expect(customButton.top, greaterThan(swatches.bottom));
    final label = tester.getRect(find.text('Group color'));
    expect(swatches.left, closeTo(label.left, 0.1));
    expect(customButton.left, closeTo(label.left, 0.1));
  });

  testWidgets('unsaved changes bar stays inside its local modal layout', (
    tester,
  ) async {
    var resetCount = 0;
    var saveCount = 0;
    await tester.pumpWidget(
      _wrap(
        Container(
          key: const ValueKey<String>('modal-content'),
          width: 420,
          padding: const EdgeInsets.all(12),
          child: PikoUnsavedChangesBar(
            message: 'Profile changes are not saved',
            saveLabel: 'Save',
            onReset: () => resetCount++,
            onSave: () => saveCount++,
          ),
        ),
      ),
    );

    final modal = find.byKey(const ValueKey<String>('modal-content'));
    expect(
      find.descendant(
        of: modal,
        matching: find.text('Profile changes are not saved'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Reset'));
    await tester.tap(find.text('Save'));
    expect(resetCount, 1);
    expect(saveCount, 1);
  });

  testWidgets('PikoSettingsSectionRegistry follows rendered section widgets', (
    tester,
  ) async {
    final registry = PikoSettingsSectionRegistry();
    addTearDown(registry.dispose);

    await tester.pumpWidget(
      _wrap(
        PikoSettingsSectionScope(
          registry: registry,
          child: const Column(
            children: [
              PikoSettingsSection(title: 'Base theme', child: Text('Palette')),
              PikoSettingsSection(
                title: 'Colors and fonts',
                child: Text('Editor'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(registry.targets.map((target) => target.title), [
      'Base theme',
      'Colors and fonts',
    ]);
  });

  testWidgets('PikoButton sizes keep a compact but consistent hit area', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PikoButton(label: 'Regular'),
            SizedBox(width: 8),
            PikoButton(label: 'Compact', size: PikoButtonSize.sm),
          ],
        ),
      ),
    );

    final regularFrame = find.descendant(
      of: find.byType(PikoButton).at(0),
      matching: find.byType(AnimatedContainer),
    );
    final compactFrame = find.descendant(
      of: find.byType(PikoButton).at(1),
      matching: find.byType(AnimatedContainer),
    );
    final regularHeight = tester.getSize(regularFrame.first).height;
    final compactHeight = tester.getSize(compactFrame.first).height;
    expect(regularHeight, inInclusiveRange(36, 38));
    expect(compactHeight, inInclusiveRange(31, 33));
  });

  testWidgets('PikoNavigationRow exposes selection and handles taps', (
    tester,
  ) async {
    var tapped = 0;
    await tester.pumpWidget(
      _wrap(
        SizedBox(
          width: 240,
          child: PikoNavigationRow(
            label: 'Bots',
            icon: LucideIcons.bot,
            selected: true,
            onPressed: () => tapped++,
          ),
        ),
      ),
    );
    expect(
      tester
          .getSemantics(find.byType(PikoNavigationRow))
          .flagsCollection
          .isSelected,
      Tristate.isTrue,
    );
    await tester.tap(find.text('Bots'));
    expect(tapped, 1);
  });

  testWidgets('PikoButton can render as an accessible icon-only button', (
    tester,
  ) async {
    var tapped = 0;
    await tester.pumpWidget(
      _wrap(
        PikoButton(
          label: 'Allow permission',
          icon: LucideIcons.check,
          iconOnly: true,
          onPressed: () => tapped++,
        ),
      ),
    );

    expect(find.text('Allow permission'), findsNothing);
    expect(
      tester.getSemantics(find.byType(PikoButton)).label,
      'Allow permission',
    );
    await tester.tap(find.byType(PikoButton));
    expect(tapped, 1);
  });

  testWidgets('PikoSettingsNavItem supports destructive settings actions', (
    tester,
  ) async {
    var tapped = 0;
    await tester.pumpWidget(
      _wrap(
        SizedBox(
          width: 240,
          child: PikoSettingsNavItem(
            label: 'Delete Channel',
            icon: LucideIcons.trash2,
            selected: false,
            danger: true,
            onTap: () => tapped++,
          ),
        ),
      ),
    );
    expect(find.text('Delete Channel'), findsOneWidget);
    await tester.tap(find.text('Delete Channel'));
    expect(tapped, 1);
  });

  testWidgets('Name preview can switch between animations and close', (
    tester,
  ) async {
    for (final animation in ['flow', 'rainbow', null, 'glow']) {
      await tester.pumpWidget(
        _wrap(
          PikoStyledName(
            text: 'Kari',
            nameStyle: YapinNameStyle(animation: animation, color: '#A8AFFF'),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(_wrap(const SizedBox()));
    expect(tester.takeException(), isNull);
  });

  test('SVG effect preview brings SMIL-only content onto the canvas', () {
    final frame = yapinEffectPreviewFrame(
      '<svg><g><animateTransform attributeName="transform" type="translate" '
      'values="0 0;0 -400"/><animate attributeName="opacity" values="0;1;0"/>'
      '<circle r="3"/></g></svg>',
    );
    expect(frame, contains('transform="translate(0 -400)"'));
    expect(frame, contains('opacity="1"'));
    expect(frame, isNot(contains('animate')));
  });

  testWidgets('Shared color field applies the exact RGB choice', (
    tester,
  ) async {
    String? applied;
    await tester.pumpWidget(
      _wrap(
        PikoColorField(
          label: 'Profile color',
          value: '#4E5CF6',
          onChanged: (value) => applied = value,
        ),
      ),
    );
    await tester.tap(find.text('#4E5CF6'));
    await tester.pumpAndSettle();
    final hexField = find.descendant(
      of: find.widgetWithText(PikoInput, 'Hex color'),
      matching: find.byType(TextField),
    );
    await tester.enterText(hexField, 'ef4444');
    expect(applied, isNull);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use color'));
    await tester.pumpAndSettle();
    expect(applied, '#EF4444');
  });

  testWidgets('PikoUnsavedChangesBar exposes reset and save actions', (
    tester,
  ) async {
    var reset = false;
    var saved = false;
    await tester.pumpWidget(
      _wrap(
        PikoUnsavedChangesBar(
          onReset: () => reset = true,
          onSave: () => saved = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('You have unsaved changes'), findsOneWidget);
    await tester.tap(find.text('Reset'));
    await tester.tap(find.text('Save changes'));
    expect(reset, isTrue);
    expect(saved, isTrue);
  });

  testWidgets('Profile badge hover shows enlarged artwork and details', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const PikoProfileBadgeChip(
          label: 'Staff',
          icon: LucideIcons.shield,
          color: Color(0xFF818CF8),
        ),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(PikoProfileBadgeChip)));
    await tester.pump();
    expect(find.text('Yapin staff member.'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Icon &&
            widget.icon == LucideIcons.shield &&
            widget.size == 44,
      ),
      findsOneWidget,
    );
    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(find.text('Member of the Yapin team'), findsNothing);
  });

  testWidgets('maps Yapin bot_dev key to the Bot Developer artwork', (
    tester,
  ) async {
    const profile = YapinProfile(
      id: 'user-1',
      username: 'builder',
      badges: <String>['bot_dev'],
    );
    await tester.pumpWidget(_wrap(PikoProfileBadgeStrip(profile: profile)));

    final chip = tester.widget<PikoProfileBadgeChip>(
      find.byType(PikoProfileBadgeChip),
    );
    expect(chip.label, 'Bot Developer');
    expect(chip.assetPath, 'assets/badges/bot_dev.png');
    expect(
      tester.getSize(find.byType(PikoProfileBadgeChip)),
      const Size(18, 18),
    );
  });

  testWidgets('loads supplied artwork for Yapin badge IDs', (tester) async {
    const profile = YapinProfile(
      id: 'user-2',
      username: 'badge-check',
      badges: <String>[
        'bot',
        'official_bot',
        'verified_bot',
        'bot_dev',
        'developer',
        'verified',
        'partner',
        'early',
        'og',
        'bug_hunter',
        'community_helper',
        'community_manager',
        'lead_community_manager',
        'artist',
        'translator',
        'event_winner',
        'staff',
        'staff_t1',
        'staff_t3',
        'staff_t6',
        'staff_t12',
        'former_staff',
        'mod',
        'head_mod',
        'management',
        'lead_manager',
        'art_manager',
        'dev_manager',
        'head_art_manager',
        'lead_artist',
        'art_moderator',
        'creator_1',
        'creator_2',
        'creator_3',
        'gifter_1',
        'gifter_2',
        'gifter_3',
        'gifter_4',
        'streak_7',
        'streak_14',
        'streak_30',
        'streak_90',
        'streak_180',
        'streak_365',
        'advent_2026',
        'advent_complete',
        'santa_2026',
        'santa_2026_2',
        'santa_2026_3',
        'santa_2026_4',
      ],
    );
    await tester.pumpWidget(_wrap(PikoProfileBadgeStrip(profile: profile)));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(PikoProfileBadgeChip), findsNWidgets(47));
    expect(
      tester
          .widgetList<Padding>(
            find.descendant(
              of: find.byType(PikoProfileBadgeStrip),
              matching: find.byType(Padding),
            ),
          )
          .any(
            (padding) =>
                padding.padding ==
                const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          ),
      isTrue,
    );
  });

  testWidgets('hides unknown badge IDs such as unsupported stream badges', (
    tester,
  ) async {
    const profile = YapinProfile(
      id: 'user-3',
      username: 'unknown-badges',
      badges: <String>['stream', 'streamer', 'stream_1', 'future_badge'],
    );
    await tester.pumpWidget(_wrap(PikoProfileBadgeStrip(profile: profile)));

    expect(find.byType(PikoProfileBadgeChip), findsNothing);
    expect(find.byType(DecoratedBox), findsNothing);
  });

  testWidgets(
    'PikoTooltip renders compact bounded bubble on hover for all directions and dismisses',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);

      for (final direction in PikoTooltipDirection.values) {
        await tester.pumpWidget(
          _wrap(
            PikoTooltip(
              label: 'Mute microphone',
              shortcuts: const <String>['⌘', '⇧', 'M'],
              direction: direction,
              child: const SizedBox(
                width: 40,
                height: 40,
                child: Icon(LucideIcons.mic),
              ),
            ),
          ),
        );

        expect(find.text('Mute microphone'), findsNothing);
        await gesture.moveTo(tester.getCenter(find.byIcon(LucideIcons.mic)));
        await tester.pumpAndSettle();

        final labelFinder = find.text('Mute microphone');
        expect(labelFinder, findsOneWidget);
        expect(find.byType(PikoKeycap), findsNWidgets(3));

        // Ensure the tooltip bubble itself stays compact (never fullscreen).
        final containerFinder = find
            .ancestor(of: labelFinder, matching: find.byType(Container))
            .first;
        final size = tester.getSize(containerFinder);
        expect(size.width, lessThan(280));
        expect(size.height, lessThan(90));

        final rect = tester.getRect(containerFinder);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(900));
        expect(rect.bottom, lessThanOrEqualTo(600));

        await gesture.moveTo(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(find.text('Mute microphone'), findsNothing);
      }

      // Dismisses immediately on pointer down
      await tester.pumpWidget(
        _wrap(
          const PikoTooltip(
            label: 'Pinned messages',
            direction: PikoTooltipDirection.bottom,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(LucideIcons.pin),
            ),
          ),
        ),
      );
      await gesture.moveTo(tester.getCenter(find.byIcon(LucideIcons.pin)));
      await tester.pumpAndSettle();
      expect(find.text('Pinned messages'), findsOneWidget);
      await tester.tap(find.byIcon(LucideIcons.pin));
      await tester.pumpAndSettle();
      expect(find.text('Pinned messages'), findsNothing);
    },
  );

  testWidgets(
    'PikoTooltip clamps inside viewport when target sits near top-right edge',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: const Scaffold(
            body: Align(
              alignment: Alignment.topRight,
              child: PikoTooltip(
                label: 'Pinned messages',
                direction: PikoTooltipDirection.top,
                child: SizedBox(
                  width: 32,
                  height: 32,
                  child: Icon(LucideIcons.pin),
                ),
              ),
            ),
          ),
        ),
      );

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);

      await gesture.moveTo(tester.getCenter(find.byIcon(LucideIcons.pin)));
      await tester.pumpAndSettle();

      final rect = tester.getRect(find.text('Pinned messages'));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(600));
    },
  );

  testWidgets('Badges, PikoSwitch, and PikoAvatar render expected content', (
    tester,
  ) async {
    var switchValue = false;

    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const PikoBotBadge(),
              const PikoRolePill(name: 'Staff', color: Color(0xFF10B981)),
              const PikoUnreadBadge(count: 142),
              const PikoUnreadBadge(count: 7),
              const PikoNewBadge(),
              const PikoAvatar(
                initials: 'PK',
                presenceStatus: 'online',
                showRing: true,
              ),
              PikoSwitch(
                value: switchValue,
                onChanged: (v) => setState(() => switchValue = v),
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('BOT'), findsOneWidget);
    expect(find.text('Staff'), findsOneWidget);
    expect(find.text('99+'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('NEW'), findsOneWidget);
    expect(find.text('PK'), findsOneWidget);

    final singleBadgeSize = tester.getSize(find.byType(PikoUnreadBadge).last);
    expect(singleBadgeSize.width, 18);
    expect(singleBadgeSize.height, 18);
    final multiBadgeSize = tester.getSize(find.byType(PikoUnreadBadge).first);
    expect(multiBadgeSize.height, 18);
    expect(multiBadgeSize.width, greaterThan(18));

    await tester.tap(find.byType(PikoSwitch));
    await tester.pumpAndSettle();
    expect(switchValue, isTrue);
  });

  test('PikoChannelIcon maps distinct icons for each channel type', () {
    expect(
      PikoChannelIcon.iconFor(
        const YapinChannel(id: '1', kind: 'text', name: 'rules'),
      ),
      LucideIcons.gavel,
    );
    expect(
      PikoChannelIcon.iconFor(
        const YapinChannel(id: '2', kind: 'voice', name: 'stage', stage: true),
      ),
      LucideIcons.radio,
    );
    expect(
      PikoChannelIcon.iconFor(
        const YapinChannel(id: '3', kind: 'voice', name: 'lounge'),
      ),
      LucideIcons.volume2,
    );
    expect(
      PikoChannelIcon.iconFor(
        const YapinChannel(id: '4', kind: 'forum', name: 'help'),
      ),
      LucideIcons.messagesSquare,
    );
    expect(
      PikoChannelIcon.iconFor(
        const YapinChannel(id: '5', kind: 'thread', name: 'bug'),
      ),
      LucideIcons.cornerDownRight,
    );
    expect(
      PikoChannelIcon.iconFor(
        const YapinChannel(
          id: '6',
          kind: 'text',
          name: 'ticket-1',
          ticketBy: 'u1',
        ),
      ),
      LucideIcons.ticket,
    );
    expect(
      PikoChannelIcon.iconFor(
        const YapinChannel(id: '7', kind: 'text', name: 'announcements'),
      ),
      LucideIcons.megaphone,
    );
    expect(
      PikoChannelIcon.iconFor(
        const YapinChannel(
          id: '8',
          kind: 'text',
          name: 'guide',
          readOnly: true,
        ),
      ),
      LucideIcons.bookOpen,
    );
    expect(
      PikoChannelIcon.iconFor(
        const YapinChannel(
          id: '9',
          kind: 'text',
          name: 'staff',
          isPrivate: true,
        ),
      ),
      LucideIcons.lock,
    );
    expect(
      PikoChannelIcon.iconFor(
        const YapinChannel(id: '10', kind: 'text', name: 'general'),
      ),
      LucideIcons.tag,
    );
  });

  testWidgets('PikoDialog opens via showPikoDialog and closes cleanly', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        Builder(
          builder: (context) => PikoButton(
            label: 'Open',
            onPressed: () => showPikoDialog<void>(
              context: context,
              builder: (ctx) => PikoDialog(
                title: 'Sample dialog',
                subtitle: 'Helpful subtitle',
                content: const Text('Dialog body'),
                actions: <Widget>[
                  PikoButton(
                    label: 'Done',
                    size: PikoButtonSize.sm,
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Sample dialog'), findsOneWidget);
    expect(find.text('Helpful subtitle'), findsOneWidget);
    expect(find.text('Dialog body'), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Sample dialog'), findsNothing);
  });

  testWidgets('PikoDropdown opens custom popover menu and selects item', (
    tester,
  ) async {
    var selected = 'Alpha';
    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => PikoDropdown<String>(
            value: selected,
            items: const <String>['Alpha', 'Beta', 'Gamma'],
            labelBuilder: (v) => v,
            onChanged: (v) => setState(() => selected = v),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    expect(find.byType(PikoPopoverSurface), findsOneWidget);

    await tester.tap(find.text('Beta'));
    await tester.pumpAndSettle();
    expect(selected, 'Beta');
    expect(find.text('Beta'), findsOneWidget);
  });

  testWidgets('searchable PikoDropdown filters and selects options', (
    tester,
  ) async {
    var selected = 'Default';
    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => PikoDropdown<String>(
            value: selected,
            items: const <String>['Default', 'Lato', 'Merriweather', 'Roboto'],
            labelBuilder: (value) =>
                value == 'Default' ? 'System default' : value,
            searchable: true,
            searchLabel: 'Search fonts',
            searchHintText: 'Type a font name',
            semanticLabel: 'Interface font',
            onChanged: (value) => setState(() => selected = value),
          ),
        ),
      ),
    );

    await tester.tap(find.text('System default'));
    await tester.pumpAndSettle();
    final popover = find.byType(PikoPopoverSurface);
    expect(popover, findsOneWidget);
    expect(find.text('Search fonts'), findsOneWidget);
    await tester.enterText(
      find.descendant(of: popover, matching: find.byType(PikoInput)),
      'merri',
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: popover, matching: find.text('Merriweather')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: popover, matching: find.text('Lato')),
      findsNothing,
    );

    await tester.tap(
      find.descendant(of: popover, matching: find.text('Merriweather')),
    );
    await tester.pumpAndSettle();
    expect(selected, 'Merriweather');
    expect(find.text('Merriweather'), findsOneWidget);
  });

  testWidgets(
    'PikoBanner, showPikoToast, and disabled PikoSwitch behave cleanly',
    (tester) async {
      var dismissed = false;
      var switched = false;

      await tester.pumpWidget(
        _wrap(
          Builder(
            builder: (context) => Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                PikoBanner(
                  message: 'Heads up!',
                  variant: PikoBannerVariant.danger,
                  onDismiss: () => dismissed = true,
                ),
                PikoSwitch(value: switched, onChanged: null),
                PikoButton(
                  label: 'Toast',
                  onPressed: () => showPikoToast(
                    context: context,
                    message: 'Saved cleanly',
                    variant: PikoToastVariant.success,
                    duration: const Duration(seconds: 5),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Heads up!'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Dismiss'));
      expect(dismissed, isTrue);

      await tester.tap(find.byType(PikoSwitch));
      expect(switched, isFalse);

      await tester.tap(find.text('Toast'));
      await tester.pumpAndSettle();
      expect(find.text('Saved cleanly'), findsOneWidget);

      // Dismissing replaces / cancels timer cleanly.
      await tester.tap(find.bySemanticsLabel('Dismiss').last);
      await tester.pumpAndSettle();
      expect(find.text('Saved cleanly'), findsNothing);
    },
  );

  testWidgets(
    'PikoInput, PikoColorSwatchPicker, PikoSpinner, PikoProgressBar, and PikoServerIcon render properly',
    (tester) async {
      String? pickedHex;
      await tester.pumpWidget(
        _wrap(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const PikoInput(
                hintText: 'Borderless',
                borderless: true,
                prefix: Text('#'),
                maxLength: 20,
                showCounter: true,
              ),
              PikoColorSwatchPicker(
                swatches: const <String>['#4E5CF6', '#10B981'],
                selectedHex: '#4E5CF6',
                onSelected: (hex) => pickedHex = hex,
              ),
              const PikoSpinner(size: 16),
              const PikoProgressBar(value: 0.6),
              const PikoServerIcon(initials: 'PK', size: 42),
            ],
          ),
        ),
      );

      expect(find.text('#'), findsOneWidget);
      expect(find.text('PK'), findsOneWidget);
      expect(find.byType(PikoSpinner), findsOneWidget);
      expect(find.byType(PikoProgressBar), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Color #10B981'));
      expect(pickedHex, '#10B981');
    },
  );

  testWidgets('PikoLogo renders the branded mark at the requested size', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(const PikoLogo(size: 92)));
    await tester.pumpAndSettle();

    expect(find.byType(PikoLogo), findsOneWidget);
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.bySemanticsLabel('Piko logo'), findsOneWidget);
    expect(tester.getSize(find.byType(SvgPicture)).height, 92);
  });

  testWidgets('PikoMediaImage handles SVG, raster, and GIF assets cleanly', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            PikoMediaImage(
              url: 'https://www.yapin.gg/premade/emojis/star.svg?v=1',
              width: 24,
              height: 24,
              cacheWidth: 64,
            ),
            PikoMediaImage(
              url: 'https://files.yapper.website/emojis/smile.png',
              width: 24,
              height: 24,
              cacheWidth: 64,
            ),
            PikoMediaImage(
              url: 'https://files.yapper.website/emojis/dance.gif',
              width: 24,
              height: 24,
              cacheWidth: 64,
            ),
          ],
        ),
      ),
    );

    expect(find.byType(SvgPicture), findsOneWidget);
    final images = tester.widgetList<Image>(find.byType(Image)).toList();
    expect(images, hasLength(2));
    final pngResized = images.first.image as ResizeImage;
    expect(pngResized.policy, ResizeImagePolicy.fit);
    expect(pngResized.allowUpscaling, isFalse);
    expect(pngResized.width, 64);
    expect(pngResized.height, 64);
    // Small GIF emojis pause onto a single-frame still at rest by default.
    expect(images.last.image, isA<PikoStillImage>());
  });

  test(
    'PikoImageCache quantizes buckets, configures caps, and clears caches',
    () {
      expect(PikoImageCache.avatarBucket(7), 64);
      expect(PikoImageCache.avatarBucket(13), 64);
      expect(PikoImageCache.avatarBucket(17), 64);
      expect(PikoImageCache.avatarBucket(21), 128);
      expect(PikoImageCache.avatarBucket(34), 128);
      expect(PikoImageCache.avatarBucket(44), 256);

      expect(PikoImageCache.quantize(40), 64);
      expect(PikoImageCache.quantize(192), 192);
      expect(PikoImageCache.quantize(200), 256);
      expect(PikoImageCache.quantize(520), 768);
      expect(PikoImageCache.quantize(2000, max: 1024), 1024);

      expect(PikoImageCache.defaultMaxEntries, 56);
      expect(PikoImageCache.defaultMaxBytes, 8 << 20);
      expect(PikoImageCache.activeSkiaResourceCacheBytes, 12 << 20);
      expect(PikoImageCache.backgroundSkiaResourceCacheBytes, 3 << 20);

      PikoImageCache.configureCaches(budget: PikoMemoryBudget.low);
      expect(PaintingBinding.instance.imageCache.maximumSize, 32);
      expect(PaintingBinding.instance.imageCache.maximumSizeBytes, 5 << 20);
      expect(svg.cache.maximumSize, 48);
      expect(svg.cache.maximumByteSize, 2 << 20);

      PikoImageCache.configureCaches(budget: PikoMemoryBudget.standard);
      expect(
        PaintingBinding.instance.imageCache.maximumSize,
        PikoImageCache.defaultMaxEntries,
      );
      expect(
        PaintingBinding.instance.imageCache.maximumSizeBytes,
        PikoImageCache.defaultMaxBytes,
      );
      expect(svg.cache.maximumSize, PikoImageCache.defaultSvgMaxEntries);
      expect(svg.cache.maximumByteSize, PikoImageCache.defaultSvgMaxBytes);
      expect(PikoImageCache.defaultSvgMaxEntries, 80);
      expect(PikoImageCache.defaultSvgMaxBytes, 3 << 20);

      PikoImageCache.setSkiaResourceCacheLimit(8 << 20);
      PikoImageCache.restoreForegroundCaches();
      PikoImageCache.trimTransientCaches(clearSvg: true, aggressive: true);
      expect(PaintingBinding.instance.imageCache.currentSize, 0);
      expect(svg.cache.count, 0);

      PikoImageCache.trimBackgroundCaches();
      expect(PaintingBinding.instance.imageCache.currentSize, 0);
      expect(svg.cache.count, 0);

      PikoImageCache.clearAll(includeLive: true);
      expect(PaintingBinding.instance.imageCache.currentSize, 0);
      expect(svg.cache.count, 0);
    },
  );

  testWidgets(
    'PikoMediaImage pauses small animated emoji GIFs at rest and respects autoplay',
    (tester) async {
      const gifUrl = 'https://files.yapper.website/emojis/e1/wave.gif';
      await tester.pumpWidget(
        _wrap(
          const PikoCosmeticsScope(
            config: PikoCosmeticsConfig(autoplayDecorations: false),
            child: PikoMediaImage(
              url: gifUrl,
              width: 24,
              height: 24,
              cacheWidth: 64,
            ),
          ),
        ),
      );
      expect(find.byType(PikoDecorativeMotion), findsOneWidget);
      final pausedImg = tester.widget<Image>(find.byType(Image));
      expect(pausedImg.image, isA<PikoStillImage>());

      await tester.pumpWidget(
        _wrap(
          const PikoCosmeticsScope(
            config: PikoCosmeticsConfig(autoplayDecorations: true),
            child: PikoMediaImage(
              url: gifUrl,
              width: 24,
              height: 24,
              cacheWidth: 64,
            ),
          ),
        ),
      );
      expect(find.byType(PikoDecorativeMotion), findsNothing);
      final playingImg = tester.widget<Image>(find.byType(Image));
      expect(playingImg.image, isA<ResizeImage>());
    },
  );

  test(
    'PikoImageCache previewProvider and failed-variant memoization stay bounded',
    () {
      PikoImageCache.resetFailedVariantsForTest();
      const url = 'https://files.yapper.website/attachments/c1/big.png';
      final preview =
          PikoImageCache.previewProvider(
                url,
                displayWidth: 440,
                displayHeight: 320,
              )
              as ResizeImage;
      expect(preview.width, 320);
      expect(preview.height, 256);
      expect(preview.imageProvider, isA<PikoFallbackNetworkImage>());
      final fb = preview.imageProvider as PikoFallbackNetworkImage;
      expect(fb.primaryUrl, '$url.w400.webp');
      expect(fb.fallbackUrl, url);

      PikoImageCache.markVariantFailed(fb.primaryUrl);
      expect(PikoImageCache.isKnownFailedVariant(fb.primaryUrl), isTrue);
      final afterFail =
          PikoImageCache.boundedNetworkProvider(
                url,
                maxWidth: 320,
                maxHeight: 256,
              )
              as ResizeImage;
      expect(afterFail.imageProvider, isA<NetworkImage>());

      final pausedGif = PikoImageCache.previewProvider(
        'https://files.yapper.website/avatars/u1/a.gif',
        displayWidth: 400,
        displayHeight: 400,
        paused: true,
      );
      expect(pausedGif, isA<ResizeImage>());
      expect(
        (pausedGif as ResizeImage).imageProvider,
        isA<PikoFallbackNetworkImage>(),
      );
      final pausedFb = pausedGif.imageProvider as PikoFallbackNetworkImage;
      expect(
        pausedFb.primaryUrl,
        'https://files.yapper.website/avatars/u1/a.gif.still.webp',
      );
      PikoImageCache.resetFailedVariantsForTest();
    },
  );

  testWidgets('PikoMediaImage caps default height tightly when omitted', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const PikoMediaImage(
          url: 'https://cdn.example.com/banners/hero.png',
          cacheWidth: 320,
        ),
      ),
    );
    final img = tester.widget<Image>(find.byType(Image));
    final resized = img.image as ResizeImage;
    expect(resized.width, 320);
    expect(resized.height, 320);
  });

  testWidgets('PikoNameplate passes through none and paints built-in scrim', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            PikoNameplate(value: 'none', child: Text('Plain row')),
            PikoNameplate(value: 'ocean', child: Text('Ocean row')),
          ],
        ),
      ),
    );

    expect(find.text('Plain row'), findsOneWidget);
    expect(find.text('Ocean row'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(PikoNameplate).first,
        matching: find.byType(ClipRRect),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(PikoNameplate).last,
        matching: find.byType(ClipRRect),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'PikoNameplate pauses both GIF and WebP nameplates at rest and plays on hover',
    (tester) async {
      for (final ext in const <String>['gif', 'webp']) {
        final path = 'c:users/u1/plate.$ext';
        await tester.pumpWidget(
          _wrap(
            PikoCosmeticsScope(
              config: const PikoCosmeticsConfig(autoplayDecorations: false),
              child: PikoNameplate(
                value: path,
                child: const Text('Plate row'),
              ),
            ),
          ),
        );
        final pausedImg = tester.widget<Image>(find.byType(Image));
        final pausedResized = pausedImg.image as ResizeImage;
        expect(pausedResized.imageProvider, isA<PikoFallbackNetworkImage>());
        final fb = pausedResized.imageProvider as PikoFallbackNetworkImage;
        expect(fb.fallbackSingleFrame, isTrue);
        expect(fb.primaryUrl, endsWith('plate.$ext.still.webp'));

        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        await mouse.moveTo(tester.getCenter(find.byType(PikoNameplate)));
        await tester.pump();
        final hoveredImg = tester.widget<Image>(find.byType(Image));
        final hoveredResized = hoveredImg.image as ResizeImage;
        if (ext == 'gif') {
          expect(hoveredResized.imageProvider, isA<NetworkImage>());
          expect(
            (hoveredResized.imageProvider as NetworkImage).url,
            endsWith('plate.gif'),
          );
        } else {
          expect(hoveredResized.imageProvider, isA<PikoFallbackNetworkImage>());
          final hoveredFb =
              hoveredResized.imageProvider as PikoFallbackNetworkImage;
          expect(hoveredFb.fallbackUrl, endsWith('plate.webp'));
          expect(hoveredFb.fallbackSingleFrame, isFalse);
        }
        await mouse.removePointer();
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  testWidgets(
    'PikoTooltip rapid enter/exit without frame does not corrupt MouseTracker',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          const PikoTooltip(
            label: 'Quick tip',
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(LucideIcons.info),
            ),
          ),
        ),
      );

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);

      final center = tester.getCenter(find.byIcon(LucideIcons.info));
      await gesture.moveTo(center);
      await gesture.moveTo(const Offset(5, 5));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Quick tip'), findsNothing);

      await gesture.moveTo(center);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Quick tip'), findsOneWidget);

      await gesture.moveTo(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('Quick tip'), findsNothing);
    },
  );

  testWidgets(
    'showPikoToast replaces synchronously before first frame cleanly',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          Builder(
            builder: (context) => PikoButton(
              label: 'Spam toasts',
              onPressed: () {
                showPikoToast(
                  context: context,
                  message: 'First toast',
                  duration: const Duration(seconds: 5),
                );
                showPikoToast(
                  context: context,
                  message: 'Second toast',
                  duration: const Duration(seconds: 5),
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('Spam toasts'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('First toast'), findsNothing);
      expect(find.text('Second toast'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Dismiss'));
      await tester.pumpAndSettle();
      expect(find.text('Second toast'), findsNothing);
    },
  );

  testWidgets(
    'PikoCheckbox toggles, honors disabled state, and exposes semantics',
    (tester) async {
      var checked = false;
      await tester.pumpWidget(
        _wrap(
          StatefulBuilder(
            builder: (context, setState) => Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                PikoCheckbox(
                  value: checked,
                  semanticLabel: 'Accept terms',
                  onChanged: (v) => setState(() => checked = v),
                ),
                const PikoCheckbox(
                  value: true,
                  semanticLabel: 'Locked',
                  onChanged: null,
                ),
              ],
            ),
          ),
        ),
      );

      await tester.tap(find.bySemanticsLabel('Accept terms'));
      await tester.pumpAndSettle();
      expect(checked, isTrue);

      await tester.tap(find.bySemanticsLabel('Locked'));
      await tester.pumpAndSettle();
      expect(checked, isTrue);
    },
  );

  testWidgets(
    'PikoWindowTitleBar renders optional trailing widget before title',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          const PikoWindowTitleBar(title: 'Piko', trailing: Text('Update')),
        ),
      );
      final trailingRect = tester.getRect(find.text('Update'));
      final titleRect = tester.getRect(find.text('Piko'));
      expect(trailingRect.right, lessThan(titleRect.left));
    },
  );
  testWidgets('PikoWindowTitleBar dispatches desktop window controls', (
    tester,
  ) async {
    final actions = <String>[];
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _wrap(
        PikoWindowTitleBar(
          maximized: true,
          onStartDragging: () => actions.add('drag'),
          onDoubleTapZoom: () => actions.add('zoom'),
          onMinimize: () => actions.add('minimize'),
          onToggleMaximize: () => actions.add('restore'),
          onClose: () => actions.add('close'),
        ),
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(actions, ['minimize']);
    await tester.tap(find.bySemanticsLabel('Restore window'));
    await tester.tap(find.bySemanticsLabel('Close window'));
    final dragArea =
        tester.getTopLeft(find.byType(PikoWindowTitleBar)) +
        const Offset(120, 15);
    await tester.tapAt(dragArea);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(dragArea);
    await tester.dragFrom(dragArea, const Offset(80, 0));
    await tester.pumpAndSettle();
    expect(actions, ['minimize', 'restore', 'close', 'zoom', 'drag']);
    semantics.dispose();
  });

  testWidgets(
    'PikoSlider supports pointer, keyboard, semantics and disabled state',
    (tester) async {
      var value = 100.0;
      var enabled = true;
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _wrap(
          StatefulBuilder(
            builder: (context, setState) => SizedBox(
              width: 360,
              child: PikoSlider(
                label: 'Zoom',
                value: value,
                min: 50,
                max: 200,
                step: 5,
                marks: const [50, 75, 100, 125, 150, 175, 200],
                defaultValue: 100,
                formatValue: (value) => '${value.round()}%',
                onChanged: enabled
                    ? (next) => setState(() => value = next)
                    : null,
              ),
            ),
          ),
        ),
      );
      expect(tester.getSemantics(find.byType(PikoSlider)).value, '100%');
      final slider = find.byType(GestureDetector).last;
      await tester.tapAt(tester.getTopLeft(slider) + const Offset(350, 15));
      await tester.pump();
      expect(value, 200);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(value, 195);
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.pump();
      expect(value, 50);
      await tester.dragFrom(
        tester.getTopLeft(slider) + const Offset(10, 15),
        const Offset(340, 0),
      );
      await tester.pump();
      expect(value, 200);
      enabled = false;
      await tester.pumpWidget(
        _wrap(
          StatefulBuilder(
            builder: (context, setState) => SizedBox(
              width: 360,
              child: PikoSlider(
                label: 'Zoom',
                value: value,
                min: 50,
                max: 200,
                step: 5,
                formatValue: (value) => '${value.round()}%',
                onChanged: null,
              ),
            ),
          ),
        ),
      );
      await tester.tapAt(tester.getCenter(find.byType(PikoSlider)));
      expect(value, 200);
      semantics.dispose();
    },
  );

  testWidgets('PikoDropdown constrains long menus and remains scrollable', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 220));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var selected = 0;
    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => PikoDropdown<int>(
            value: selected,
            items: List.generate(30, (index) => index),
            labelBuilder: (value) => 'Option $value',
            onChanged: (value) => setState(() => selected = value),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Option 0'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.drag(
      find.byType(SingleChildScrollView).last,
      const Offset(0, -1500),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Option 29'));
    await tester.pumpAndSettle();
    expect(selected, 29);
    expect(tester.takeException(), isNull);
  });
  testWidgets('PikoDropdown opens below its field with eight visible rows', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _wrap(
        PikoDropdown<int>(
          value: 0,
          items: List.generate(20, (index) => index),
          labelBuilder: (value) => 'Option $value',
          onChanged: (_) {},
          width: 500,
          expand: true,
        ),
      ),
    );
    final field = tester.getRect(find.byType(PikoDropdown<int>));
    final chevron = tester.getRect(find.byIcon(LucideIcons.chevronDown));
    expect(chevron.right, greaterThan(field.right - 32));
    await tester.tap(find.text('Option 0'));
    await tester.pumpAndSettle();
    final menu = tester.getRect(find.byType(PikoPopoverSurface));
    expect(menu.top, greaterThanOrEqualTo(field.bottom));
    expect(menu.height, lessThanOrEqualTo(8 * 38 + 12));
  });
  testWidgets('PikoDropdown anchors to the overlay through a transform', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        Transform.scale(
          scale: 0.75,
          child: PikoDropdown<String>(
            value: 'First',
            items: const ['First', 'Second'],
            labelBuilder: (value) => value,
            onChanged: (_) {},
          ),
        ),
      ),
    );
    final anchor = tester.getRect(find.byType(PikoDropdown<String>));
    await tester.tap(find.text('First'));
    await tester.pumpAndSettle();
    final menu = tester.getRect(find.byType(PikoPopoverSurface));
    expect((menu.left - anchor.left).abs(), lessThan(2));
    expect(menu.top, greaterThanOrEqualTo(anchor.bottom));
  });
  testWidgets('PikoSlider previews deferred zoom and commits on release', (
    tester,
  ) async {
    var value = 100.0;
    var commits = 0;
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => SizedBox(
            width: 360,
            child: PikoSlider(
              label: 'Zoom',
              value: value,
              min: 50,
              max: 200,
              step: 5,
              defaultValue: 100,
              commitOnRelease: true,
              formatValue: (value) => '${value.round()}%',
              onChanged: (next) => setState(() {
                value = next;
                commits++;
              }),
            ),
          ),
        ),
      ),
    );
    final track = find
        .descendant(
          of: find.byType(PikoSlider),
          matching: find.byType(GestureDetector),
        )
        .last;
    final origin = tester.getTopLeft(track);
    final drag = await tester.startGesture(origin + const Offset(120, 15));
    await drag.moveTo(origin + const Offset(350, 15));
    await tester.pump();
    expect(value, 100);
    expect(commits, 0);
    expect(tester.getSemantics(find.byType(PikoSlider)).value, '200%');
    await drag.up();
    await tester.pump();
    expect(value, 200);
    expect(commits, 1);
    final cancelled = await tester.startGesture(origin + const Offset(350, 15));
    await cancelled.moveTo(origin + const Offset(10, 15));
    await tester.pump();
    await cancelled.cancel();
    await tester.pump();
    expect(value, 200);
    expect(commits, 1);
    await tester.tap(find.bySemanticsLabel('Reset Zoom'));
    await tester.pump();
    expect(value, 100);
    expect(commits, 2);
    await tester.tapAt(origin + const Offset(350, 15));
    await tester.pump();
    expect(value, 200);
    expect(commits, 3);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(value, 195);
    expect(commits, 4);
    handle.dispose();
  });
  testWidgets(
    'PikoSlider fits narrow layouts at large text sizes in each theme and RTL',
    (tester) async {
      for (final preset in PikoThemePreset.values) {
        for (final direction in TextDirection.values) {
          await tester.pumpWidget(
            MaterialApp(
              theme: PikoTheme.forPreset(preset),
              home: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 180,
                    child: MediaQuery(
                      data: const MediaQueryData(
                        textScaler: TextScaler.linear(2),
                      ),
                      child: Directionality(
                        textDirection: direction,
                        child: PikoSlider(
                          label: 'Space between message groups',
                          value: 9,
                          min: 0,
                          max: 24,
                          step: 1,
                          defaultValue: 9,
                          marks: const [0, 4, 9, 12, 16, 20, 24],
                          formatValue: (value) => '${value.round()}px',
                          onChanged: (_) {},
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      }
    },
  );
  testWidgets('PikoEmojiInput searches, selects, and clears emoji', (
    tester,
  ) async {
    String? value;
    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => PikoEmojiInput(
            value: value,
            onChanged: (next) => setState(() => value = next),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(PikoEmojiInput));
    await tester.pumpAndSettle();
    expect(find.text('Choose emoji'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'rocket');
    await tester.pumpAndSettle();
    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget is PikoFluentEmoji && widget.value == '🚀',
      ),
    );
    await tester.pumpAndSettle();
    expect(value, '🚀');

    await tester.tap(find.byType(PikoEmojiInput));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove emoji'));
    await tester.pumpAndSettle();
    expect(value, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PikoEmojiInput modal fits a small window', (tester) async {
    tester.view.physicalSize = const Size(420, 300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _wrap(const PikoEmojiInput(value: null, onChanged: _ignoreEmoji)),
    );
    await tester.tap(find.byType(PikoEmojiInput));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('PikoSettingsField aligns controls right and wraps narrowly', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        SizedBox(
          width: 680,
          child: PikoSettingsField(
            label: 'Starting channel',
            child: PikoButton(label: 'Choose channel', onPressed: () {}),
          ),
        ),
      ),
    );
    expect(
      tester.getTopRight(find.text('Choose channel')).dx,
      greaterThan(500),
    );
    await tester.pumpWidget(
      _wrap(
        SizedBox(
          width: 240,
          child: PikoSettingsField(
            label: 'Starting channel',
            child: PikoButton(label: 'Choose channel', onPressed: () {}),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'PikoInput pauses TextField TickerMode when inactive while keeping focus',
    (tester) async {
      final focusNode = FocusNode();
      addTearDown(() {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        focusNode.dispose();
      });
      await tester.pumpWidget(
        _wrap(PikoInput(focusNode: focusNode, hintText: 'Message')),
      );
      focusNode.requestFocus();
      await tester.pump();
      expect(focusNode.hasFocus, isTrue);

      TickerMode tickerModeForField() => tester.widget<TickerMode>(
        find
            .ancestor(
              of: find.byType(TextField),
              matching: find.byType(TickerMode),
            )
            .first,
      );

      expect(tickerModeForField().enabled, isTrue);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(focusNode.hasFocus, isTrue);
      expect(tickerModeForField().enabled, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(focusNode.hasFocus, isTrue);
      expect(tickerModeForField().enabled, isTrue);
    },
  );
}

void _ignoreEmoji(String? _) {}

class _FailingImageProvider extends ImageProvider<_FailingImageProvider> {
  const _FailingImageProvider();

  @override
  Future<_FailingImageProvider> obtainKey(ImageConfiguration configuration) =>
      Future<_FailingImageProvider>.error(StateError('404'));

  @override
  ImageStreamCompleter loadImage(
    _FailingImageProvider key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(
    Future<ImageInfo>.error(StateError('404')),
  );
}

class _DelayedImageProvider extends ImageProvider<_DelayedImageProvider> {
  final Completer<ImageInfo> _completer = Completer<ImageInfo>();
  ui.Image? lastCompletedImage;

  void complete(ImageInfo info) {
    lastCompletedImage = info.image;
    if (!_completer.isCompleted) {
      _completer.complete(info);
    }
  }

  @override
  Future<_DelayedImageProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_DelayedImageProvider>(this);

  @override
  ImageStreamCompleter loadImage(
    _DelayedImageProvider key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(_completer.future);
}
