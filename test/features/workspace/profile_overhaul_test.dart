import 'dart:ui';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/emoji.dart';
import 'package:piko/core/models/profile.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/core/network/yapin_media_url.dart';
import 'package:piko/features/workspace/widgets/profile_popover.dart';
import 'package:piko/ui/piko_ui.dart';

void main() {
  test(
    'YapinProfile round-trips extended fields, nameStyle, links, and isPlus',
    () {
      final future = DateTime.now().toUtc().add(const Duration(days: 30));
      final profile = YapinProfile.fromJson(<String, dynamic>{
        'id': 'u-1',
        'username': 'kari',
        'display_name': 'Kari',
        'bio': 'Building **Piko**',
        'banner_x': 25,
        'banner_y': 75,
        'accent_color': '#4E5CF6',
        'accent_color2': '#9B5CF6',
        'name_banner': 'advent',
        'avatar_deco': 'fx:neon',
        'plus_until': future.toIso8601String(),
        'plus_badge_hidden': false,
        'tag': 'PIKO',
        'account_level': 18,
        'verified_as': 'Creator',
        'name_style': <String, dynamic>{
          'f': 'mono',
          'c': '#22D3EE',
          'c2': '#A855F7',
        },
        'links': <dynamic>[
          <String, dynamic>{
            'label': 'GitHub',
            'url': 'https://github.com/ilyeshdz/piko',
          },
          'https://yapin.gg',
        ],
      });

      expect(profile.isPlus, isTrue);
      expect(profile.isVerified, isTrue);
      expect(profile.effectiveTag, 'PIKO');
      expect(profile.nameStyle?.font, 'mono');
      expect(profile.nameStyle?.hasGradient, isTrue);
      expect(profile.links, hasLength(2));
      expect(profile.links.last.label, 'yapin.gg');

      final cached = profile.toCacheJson();
      final roundTrip = YapinProfile.fromJson(cached);
      expect(roundTrip.avatarDeco, 'fx:neon');
      expect(roundTrip.accentColor2, '#9B5CF6');
      expect(roundTrip.nameBanner, 'advent');
      expect(roundTrip.nameStyle?.color, '#22D3EE');
      expect(roundTrip.nameStyle?.color2, '#A855F7');
      expect(roundTrip.accountLevel, 18);
      expect(roundTrip.links.first.label, 'GitHub');

      final hiddenPlus = YapinProfile.fromJson(<String, dynamic>{
        ...cached,
        'plus_badge_hidden': true,
      });
      expect(hiddenPlus.isPlus, isFalse);
    },
  );

  test('YapinProfile.copyWith can clear nullable profile cosmetics', () {
    final profile = YapinProfile.fromJson(<String, dynamic>{
      'id': 'u-1',
      'username': 'kari',
      'avatar_path': 'avatar.png',
      'banner_path': 'banner.png',
      'profile_effect': 'embers',
      'avatar_deco': 'halo',
      'name_banner': 'advent',
      'name_style': <String, dynamic>{'f': 'mono'},
    });

    final cleared = profile.copyWith(
      avatarPath: null,
      bannerPath: null,
      profileEffect: null,
      avatarDeco: null,
      nameBanner: null,
      nameStyle: null,
    );

    expect(cleared.avatarPath, isNull);
    expect(cleared.bannerPath, isNull);
    expect(cleared.profileEffect, isNull);
    expect(cleared.avatarDeco, isNull);
    expect(cleared.nameBanner, isNull);
    expect(cleared.nameStyle, isNull);
  });

  testWidgets('PikoProfilePreview reflects user cosmetics and edit targets', (
    tester,
  ) async {
    var avatarPicked = false;
    var bannerPicked = false;
    final profile = YapinProfile.fromJson(<String, dynamic>{
      'id': 'u-1',
      'username': 'kari',
      'display_name': 'Kari Studio',
      'bio': 'A live preview',
      'accent_color': '#4E5CF6',
      'accent_color2': '#10B981',
      'avatar_deco': 'fx:neon',
      'name_banner': 'advent',
      'name_style': <String, dynamic>{'f': 'mono', 'c': '#22D3EE'},
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: PikoTheme.forPreset(PikoThemePreset.oled),
        home: Scaffold(
          body: Center(
            child: PikoProfilePreview(
              profile: profile,
              onPickAvatar: () => avatarPicked = true,
              onPickBanner: () => bannerPicked = true,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Kari Studio'), findsOneWidget);
    expect(find.text('A live preview'), findsOneWidget);
    expect(find.byType(PikoNameplate), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Change profile picture'));
    await tester.tap(find.bySemanticsLabel('Change profile banner'));
    expect(avatarPicked, isTrue);
    expect(bannerPicked, isTrue);
  });

  testWidgets('PikoStyledName and PikoAvatar decorations render cleanly', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: PikoTheme.forPreset(PikoThemePreset.oled),
        home: const Scaffold(
          body: Row(
            children: <Widget>[
              PikoAvatar(initials: 'K', decoration: 'fx:neon', radius: 20),
              PikoAvatar(initials: 'A', decoration: 'crown', radius: 20),
              PikoStyledName(
                text: 'Gradient Kari',
                nameStyle: YapinNameStyle(
                  font: 'serif',
                  color: '#22D3EE',
                  color2: '#A855F7',
                ),
              ),
              PikoStyledName(
                text: 'Solid Alex',
                nameStyle: YapinNameStyle(font: 'mono', color: '#34D399'),
              ),
            ],
          ),
        ),
      ),
    );

    // Gradient names paint through TextStyle.foreground without an offscreen
    // ShaderMask layer.
    expect(find.byType(ShaderMask), findsNothing);
    final gradientName = tester.widget<Text>(find.text('Gradient Kari'));
    expect(gradientName.style?.foreground?.shader, isNotNull);
    expect(find.text('Gradient Kari'), findsOneWidget);
    expect(find.text('Solid Alex'), findsOneWidget);
    expect(find.byType(SvgPicture), findsOneWidget);
  });

  testWidgets('PikoStyledName lifts low contrast custom colors', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: PikoTheme.forPreset(PikoThemePreset.oled),
        home: const Scaffold(
          body: PikoStyledName(
            text: 'Readable name',
            nameStyle: YapinNameStyle(color: '#080808'),
          ),
        ),
      ),
    );

    final style = tester.widget<Text>(find.text('Readable name')).style!;
    final foreground = style.color!.computeLuminance();
    final background = const Color(0xFF121216).computeLuminance();
    expect(
      (foreground + 0.05) / (background + 0.05),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets(
    'PikoStyledName does not embed PikoNameplate; PikoNameplate renders built-in, community fallback, scrim, and unclipped foreground',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: const Scaffold(
            body: Column(
              children: <Widget>[
                PikoStyledName(text: 'Inline Chat Name'),
                PikoNameplate(value: 'advent', child: Text('Candy Cane')),
                PikoNameplate(value: 'midnight', child: Text('Midnight Row')),
                PikoNameplate(
                  value: 'c:12345678-1234-1234-1234-123456789012/nameplate.gif',
                  child: Text('Community plate'),
                ),
              ],
            ),
          ),
        ),
      );

      // PikoStyledName is strictly inline text without a nameplate wrapper.
      expect(
        find.ancestor(
          of: find.text('Inline Chat Name'),
          matching: find.byType(PikoNameplate),
        ),
        findsNothing,
      );

      expect(find.text('Candy Cane'), findsOneWidget);
      expect(find.text('Midnight Row'), findsOneWidget);
      expect(find.text('Community plate'), findsOneWidget);

      // Foreground stack uses Clip.none so avatar decorations can overflow.
      final stacks = tester.widgetList<Stack>(
        find.descendant(
          of: find.byType(PikoNameplate).first,
          matching: find.byType(Stack),
        ),
      );
      expect(stacks.any((s) => s.clipBehavior == Clip.none), isTrue);

      // Automatic left-to-right readability scrim gradient is present.
      final decoratedBoxes = tester.widgetList<DecoratedBox>(
        find.descendant(
          of: find.byType(PikoNameplate).first,
          matching: find.byType(DecoratedBox),
        ),
      );
      final hasScrim = decoratedBoxes.any((box) {
        final dec = box.decoration;
        if (dec is! BoxDecoration) return false;
        final grad = dec.gradient;
        return grad is LinearGradient && grad.stops?.length == 4;
      });
      expect(hasScrim, isTrue);

      // Community GIF loads .still.webp at rest with single-frame fallback.
      final communityImage = tester.widget<Image>(find.byType(Image).first);
      expect(communityImage.image, isA<ResizeImage>());
      final communityProvider =
          (communityImage.image as ResizeImage).imageProvider;
      expect(communityProvider, isA<PikoFallbackNetworkImage>());
      final communityFb = communityProvider as PikoFallbackNetworkImage;
      expect(
        communityFb.primaryUrl,
        'https://files.yapper.website/avatars/12345678-1234-1234-1234-123456789012/nameplate.gif.still.webp',
      );
      expect(communityFb.fallbackSingleFrame, isTrue);
      expect(find.byType(Image), findsOneWidget);

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      await gesture.moveTo(tester.getCenter(find.text('Community plate')));
      await tester.pump();
      final animatedImages = tester.widgetList<Image>(find.byType(Image)).where((
        img,
      ) {
        final provider = img.image;
        if (provider is! ResizeImage) return false;
        final inner = provider.imageProvider;
        return inner is NetworkImage &&
            inner.url ==
                'https://files.yapper.website/avatars/12345678-1234-1234-1234-123456789012/nameplate.gif' &&
            provider.policy == ResizeImagePolicy.fit &&
            (provider.width ?? 9999) <= 384 &&
            (provider.height ?? 9999) <= 128;
      }).toList();
      expect(animatedImages, hasLength(1));
      await gesture.removePointer();
      expect(find.byType(CustomPaint), findsWidgets);
    },
  );

  testWidgets(
    'PikoAvatar fx:* decoration paints a stroke ring without covering initials',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: const Scaffold(
            body: PikoAvatar(initials: 'FX', decoration: 'fx:neon', radius: 22),
          ),
        ),
      );

      expect(find.text('FX'), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);
      // Ensure no opaque SweepGradient Container sits over the avatar.
      final sweepContainers = tester
          .widgetList<Container>(
            find.descendant(
              of: find.byType(PikoAvatar),
              matching: find.byType(Container),
            ),
          )
          .where((c) {
            final d = c.decoration;
            return d is BoxDecoration && d.gradient is SweepGradient;
          });
      expect(sweepContainers, isEmpty);
    },
  );

  testWidgets(
    'MemberProfilePopover and FullProfileModal show PLUS badge, Markdown bio, links, and mutual tabs',
    (tester) async {
      final future = DateTime.now().toUtc().add(const Duration(days: 60));
      final profile = YapinProfile(
        id: 'u-2',
        username: 'alex',
        displayName: 'Alex Chen',
        bio: 'Shipping **Piko** builds.',
        accentColor: '#10B981',
        accentColor2: '#047857',
        plusUntil: future,
        tag: 'PIKO',
        accountLevel: 24,
        avatarDeco: 'crown',
        links: const <YapinProfileLink>[
          YapinProfileLink(label: 'Site', url: 'https://example.com'),
        ],
        createdAt: DateTime.utc(2026, 2, 19),
      );

      var openedFull = false;
      String? sentQuickDm;
      await tester.pumpWidget(
        MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: Scaffold(
            body: Center(
              child: MemberProfilePopover(
                profile: profile,
                presenceStatus: 'online',
                roles: const <YapinRole>[],
                isSelf: false,
                onMessage: () {},
                onQuickMessage: (text) => sentQuickDm = text,
                onViewFullProfile: () => openedFull = true,
              ),
            ),
          ),
        ),
      );

      expect(find.byType(PikoPlusBadge), findsOneWidget);
      expect(find.text('PLUS'), findsNothing);
      expect(find.text('PIKO'), findsNothing);
      expect(find.text('Lv.24'), findsNothing);
      expect(find.byType(PikoProfileBadgeChip), findsOneWidget);
      expect(find.text('Site'), findsOneWidget);
      // Inline DM input replaces the Message button, and clicking the avatar opens full profile.
      expect(find.text('View full profile'), findsNothing);
      expect(find.text('Message @alex'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('profile-popover-avatar')),
      );
      expect(openedFull, isTrue);

      await tester.enterText(find.byType(TextField), 'Hey Alex!');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(sentQuickDm, 'Hey Alex!');

      final crownUrl = YapinMediaUrlBuilder.resolveAvatarDecoration('crown');
      expect(
        crownUrl?.url,
        'https://files.yapper.website/static/deco/still/crown.svg',
      );
      expect(crownUrl?.isSvg, isTrue);
      final customUrl = YapinMediaUrlBuilder.resolveAvatarDecoration(
        'c:u1/frame.webp',
      );
      expect(
        customUrl?.url,
        'https://files.yapper.website/avatars/u1/frame.webp',
      );
      expect(customUrl?.isSvg, isFalse);
      expect(YapinMediaUrlBuilder.resolveAvatarDecoration('fx:neon'), isNull);

      await tester.pumpWidget(
        MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: Scaffold(
            body: Center(
              child: FullProfileModal(
                profile: profile,
                presenceStatus: 'online',
                roles: const <YapinRole>[],
                isSelf: false,
                isBlocked: false,
                profiles: const <String, YapinProfile>{
                  'u-3': YapinProfile(
                    id: 'u-3',
                    username: 'maya',
                    displayName: 'Maya Patel',
                  ),
                },
                servers: const <YapinServer>[
                  YapinServer(id: 's-1', name: 'Piko HQ', ownerId: 'u-2'),
                ],
                channels: const <YapinChannel>[],
                emojisById: const <String, YapinEmoji>{},
                onFetchMutuals: (_) async => const YapinMutuals(
                  friendIds: <String>['u-3'],
                  serverIds: <String>['s-1'],
                ),
                onMessage: () {},
                onToggleBlock: (_) {},
                onSelectServer: (_) {},
                onOpenDm: (_) {},
                onClose: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PikoPlusBadge), findsOneWidget);
      expect(find.text('Mutual friends (1)'), findsOneWidget);
      expect(find.text('Mutual servers (1)'), findsOneWidget);

      await tester.tap(find.text('Mutual friends (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Maya Patel'), findsOneWidget);

      await tester.tap(find.text('Mutual servers (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Piko HQ'), findsOneWidget);
    },
  );

  test(
    'YapinNameStyle parses animations, normalizes shine, and handles expiry',
    () {
      final futureSec =
          DateTime.now()
              .toUtc()
              .add(const Duration(hours: 2))
              .millisecondsSinceEpoch ~/
          1000;
      final pastSec =
          DateTime.now()
              .toUtc()
              .subtract(const Duration(hours: 2))
              .millisecondsSinceEpoch ~/
          1000;

      final shine = YapinNameStyle.fromJson(const <String, dynamic>{
        'f': 'display',
        'c': '#22D3EE',
        'a': 'shine',
      });
      expect(shine.animation, 'shimmer');
      expect(shine.effectiveAnimation, 'shimmer');
      expect(shine.toJson()['a'], 'shimmer');

      final activeXmas = YapinNameStyle.fromJson(<String, dynamic>{
        'a': 'xmas',
        'u': futureSec,
      });
      expect(activeXmas.isAnimationExpired, isFalse);
      expect(activeXmas.effectiveAnimation, 'xmas');

      final expiredXmas = YapinNameStyle.fromJson(<String, dynamic>{
        'a': 'xmas',
        'u': pastSec,
      });
      expect(expiredXmas.isAnimationExpired, isTrue);
      expect(expiredXmas.effectiveAnimation, isNull);

      for (final anim in YapinNameStyle.validAnimations) {
        final style = YapinNameStyle(animation: anim);
        expect(style.isEmpty, isFalse);
        expect(YapinNameStyle.fromJson(style.toJson()), style);
      }

      expect(
        const YapinNameStyle(
          font: 'mono',
          color: '#22D3EE',
          color2: '#A855F7',
        ).copyWith(color: null).color2,
        isNull,
      );
    },
  );

  testWidgets('PikoStyledName animates all effects and disposes cleanly', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: PikoTheme.forPreset(PikoThemePreset.oled),
        home: const Scaffold(
          body: Column(
            children: <Widget>[
              PikoStyledName(
                text: 'Shimmer',
                nameStyle: YapinNameStyle(
                  color: '#22D3EE',
                  animation: 'shimmer',
                ),
              ),
              PikoStyledName(
                text: 'Flow',
                nameStyle: YapinNameStyle(
                  color: '#22D3EE',
                  color2: '#A855F7',
                  animation: 'flow',
                ),
              ),
              PikoStyledName(
                text: 'Glow',
                nameStyle: YapinNameStyle(color: '#34D399', animation: 'glow'),
              ),
              PikoStyledName(
                text: 'Rainbow',
                nameStyle: YapinNameStyle(animation: 'rainbow'),
              ),
              PikoStyledName(
                text: 'Xmas',
                nameStyle: YapinNameStyle(animation: 'xmas'),
              ),
            ],
          ),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Shimmer'), findsWidgets);
    expect(find.text('Flow'), findsOneWidget);
    expect(find.text('Glow'), findsOneWidget);
    expect(find.text('Rainbow'), findsOneWidget);
    expect(find.text('Xmas'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('PikoCosmeticsScope toggles decorations, effects, and motion', (
    tester,
  ) async {
    const profileWithEffect = YapinProfile(
      id: 'u-fx',
      username: 'nova',
      displayName: 'Nova',
      profileEffect: 'staff',
      avatarDeco: 'crown',
      nameBanner: 'ocean',
      nameStyle: YapinNameStyle(
        font: 'mono',
        color: '#22D3EE',
        color2: '#A855F7',
        animation: 'shimmer',
      ),
    );

    await tester.pumpWidget(
      PikoCosmeticsScope(
        config: const PikoCosmeticsConfig(disableAllDecorations: true),
        child: MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const PikoNameplate(
                    value: 'ocean',
                    child: Text('Plain plate'),
                  ),
                  MemberProfilePopover(
                    profile: profileWithEffect,
                    presenceStatus: 'online',
                    roles: const <YapinRole>[],
                    isSelf: false,
                    onMessage: () {},
                    onViewFullProfile: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    // Nameplate art, avatar deco SVG, profile effect SVG, and custom gradient
    // are all suppressed when disableAllDecorations is true.
    expect(
      find.descendant(
        of: find.byType(PikoNameplate),
        matching: find.byType(ClipRRect),
      ),
      findsNothing,
    );
    expect(find.byType(SvgPicture), findsNothing);
    expect(find.byType(ShaderMask), findsNothing);

    // Turning off only text effects (or enabling reduceMotion) keeps static
    // gradient color/font while stopping looping animation so pumpAndSettle finishes.
    await tester.pumpWidget(
      PikoCosmeticsScope(
        config: const PikoCosmeticsConfig(showNameTextEffects: false),
        child: MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: const Scaffold(
            body: PikoStyledName(
              text: 'Static Nova',
              nameStyle: YapinNameStyle(
                font: 'mono',
                color: '#22D3EE',
                color2: '#A855F7',
                animation: 'rainbow',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ShaderMask), findsNothing);
    final staticName = tester.widget<Text>(find.text('Static Nova'));
    expect(staticName.style?.foreground?.shader, isNotNull);
    expect(find.text('Static Nova'), findsOneWidget);
  });
}
