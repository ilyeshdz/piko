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

    expect(find.byType(ShaderMask), findsOneWidget);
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

  testWidgets('PikoStyledName renders built-in and community nameplates', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: PikoTheme.forPreset(PikoThemePreset.oled),
        home: const Scaffold(
          body: Column(
            children: <Widget>[
              PikoStyledName(text: 'Candy Cane', nameBanner: 'advent'),
              PikoStyledName(
                text: 'Community plate',
                nameBanner:
                    'c:12345678-1234-1234-1234-123456789012/nameplate.gif',
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Candy Cane'), findsOneWidget);
    expect(find.text('Community plate'), findsOneWidget);
    final communityImage = tester.widget<Image>(find.byType(Image).first);
    expect(communityImage.image, isA<ResizeImage>());
    final communityProvider =
        (communityImage.image as ResizeImage).imageProvider;
    expect(communityProvider, isA<NetworkImage>());
    expect(
      (communityProvider as NetworkImage).url,
      'https://files.yapper.website/avatars/12345678-1234-1234-1234-123456789012/nameplate.gif.still.webp',
    );
    expect(find.byType(Image), findsOneWidget);
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    await gesture.moveTo(tester.getCenter(find.text('Community plate')));
    await tester.pump();
    expect(find.byType(Image), findsNWidgets(2));
    final movingImage = tester.widget<Image>(find.byType(Image).last);
    final movingProvider = (movingImage.image as ResizeImage).imageProvider;
    expect(
      (movingProvider as NetworkImage).url,
      'https://files.yapper.website/avatars/12345678-1234-1234-1234-123456789012/nameplate.gif',
    );
    await gesture.removePointer();
    expect(find.byType(CustomPaint), findsWidgets);
  });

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
      expect(find.text('PLUS'), findsOneWidget);
      expect(find.text('PIKO'), findsOneWidget);
      expect(find.text('Lv.24'), findsOneWidget);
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
}
