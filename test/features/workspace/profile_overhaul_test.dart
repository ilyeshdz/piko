import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/emoji.dart';
import 'package:piko/core/models/profile.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/features/workspace/widgets/profile_popover.dart';
import 'package:piko/ui/piko_ui.dart';

void main() {
  test('YapinProfile round-trips extended fields, nameStyle, links, and isPlus',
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
        <String, dynamic>{'label': 'GitHub', 'url': 'https://github.com/ilyeshdz/piko'},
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
    expect(roundTrip.nameStyle?.color, '#22D3EE');
    expect(roundTrip.nameStyle?.color2, '#A855F7');
    expect(roundTrip.accountLevel, 18);
    expect(roundTrip.links.first.label, 'GitHub');

    final hiddenPlus = YapinProfile.fromJson(<String, dynamic>{
      ...cached,
      'plus_badge_hidden': true,
    });
    expect(hiddenPlus.isPlus, isFalse);
  });

  testWidgets('PikoStyledName and PikoAvatar decorations render cleanly',
      (tester) async {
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
    expect(find.byIcon(Icons.workspace_premium_rounded), findsOneWidget);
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
    expect(find.text('View full profile'), findsOneWidget);

    await tester.tap(find.text('View full profile'));
    expect(openedFull, isTrue);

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
  });
}
