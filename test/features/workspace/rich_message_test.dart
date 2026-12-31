import 'package:flutter/gestures.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/emoji.dart';
import 'package:piko/core/models/message.dart';
import 'package:piko/core/models/profile.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/core/utils/text_initials.dart';
import 'package:piko/features/workspace/widgets/message_embeds.dart';
import 'package:piko/features/workspace/widgets/rich_text_renderer.dart';
import 'package:piko/ui/piko_ui.dart';

void main() {
  testWidgets('Klipy WebP URLs render inline and keep their query string', (
    tester,
  ) async {
    const url =
        'https://static.klipy.com/ii/da290b156d64898341638f3c299e7478/9a/fe/gN4Kpxql.webp?yd=498x374';
    const normalLink = 'https://example.com/gallery';
    await tester.pumpWidget(
      MaterialApp(
        theme: PikoTheme.forPreset(PikoThemePreset.oled),
        home: const Scaffold(body: PikoRichText(text: '$url\n$normalLink')),
      ),
    );

    final image = tester.widget<Image>(find.byType(Image));
    final provider = image.image as ResizeImage;
    expect((provider.imageProvider as NetworkImage).url, url);
    expect(image.fit, BoxFit.contain);
    expect(find.text(normalLink, findRichText: true), findsOneWidget);
    await tester.pumpAndSettle();
  });

  test('YapinMessage parses webhook, embeds, and component buttons', () {
    final msg = YapinMessage.fromJson(<String, dynamic>{
      'id': 'm-1',
      'channel_id': 'c-1',
      'author_id': 'u-1',
      'content': '',
      'created_at': '2026-12-29T06:00:00Z',
      'webhook': <String, dynamic>{
        'id': 'wh-1',
        'name': 'GitHub Bot',
        'avatar_url': 'https://example.com/bot.png',
      },
      'embeds': <Map<String, dynamic>>[
        <String, dynamic>{
          'title': 'Release v1.0',
          'url': 'https://github.com/ilyeshdz/piko',
          'description': 'Shipped **new** UI',
          'color': 0x4E5CF6,
          'fields': <Map<String, dynamic>>[
            <String, dynamic>{
              'name': 'Branch',
              'value': 'main',
              'inline': true,
            },
            <String, dynamic>{
              'name': 'Author',
              'value': 'kari',
              'inline': true,
            },
          ],
          'footer': <String, dynamic>{'text': 'CI green'},
        },
      ],
      'components': <Map<String, dynamic>>[
        <String, dynamic>{
          'type': 1,
          'components': <Map<String, dynamic>>[
            <String, dynamic>{
              'type': 2,
              'label': 'Approve',
              'style': 1,
              'custom_id': 'ok',
            },
            <String, dynamic>{
              'type': 2,
              'label': 'Docs',
              'style': 5,
              'url': 'https://example.com',
            },
          ],
        },
      ],
    });

    expect(msg.webhook?.name, 'GitHub Bot');
    expect(msg.embeds.single.color, '#4e5cf6');
    expect(msg.embeds.single.fields, hasLength(2));
    expect(msg.components.single.buttons, hasLength(2));
    expect(msg.components.single.buttons.last.isLink, isTrue);
  });

  test('entity extractors parse mentions, hyphenated/animated emojis, and invite links', () {
    const sample =
        'Hi <@a3bbbece-dbd6-4e41-8a9c-0e8d8277c238> check <:party-parrot:da829044-61f2-4665-b4b6-1570bd35aee6> '
        '<a:spin-cat:11111111-2222-3333-4444-555555555555> '
        'and https://www.yapin.gg/invite/piko123';
    expect(extractMentionedUserIds(sample), <String>[
      'a3bbbece-dbd6-4e41-8a9c-0e8d8277c238',
    ]);
    expect(extractCustomEmojiIds(sample), <String>[
      'da829044-61f2-4665-b4b6-1570bd35aee6',
      '11111111-2222-3333-4444-555555555555',
    ]);
    expect(extractInviteCodes(sample), <String>['piko123']);
    expect(
      const YapinEmoji(
        id: 'e-1',
        name: 'spin-cat',
        path: 'spin.gif',
        animated: true,
      ).token,
      '<a:spin-cat:e-1>',
    );
  });

  test(
    'extractInitials and firstGraphemeCluster keep emoji clusters intact',
    () {
      expect(extractInitials('Alex Chen'), 'AC');
      expect(extractInitials('🔥Fire'), '🔥F');
      expect(firstGraphemeCluster('👨‍👩‍👧 Family'), '👨‍👩‍👧');
      expect(extractInitials('👨‍👩‍👧 Family'), '👨‍👩‍👧F');
      expect(extractInitials('   ', fallback: '?'), '?');
    },
  );

  testWidgets(
    'PikoRichText renders premade SVG emojis and respects interactive: false',
    (tester) async {
      const eid = 'da829044-61f2-4665-b4b6-1570bd35aee6';
      await tester.pumpWidget(
        MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: const Scaffold(
            body: PikoRichText(
              text: '<:party-parrot:$eid>',
              interactive: false,
              emojisById: <String, YapinEmoji>{
                eid: YapinEmoji(
                  id: eid,
                  name: 'party-parrot',
                  path: '/premade/emojis/party.svg',
                ),
              },
            ),
          ),
        ),
      );

      expect(find.byType(SvgPicture), findsOneWidget);
      await tester.tap(find.byType(SvgPicture));
      await tester.pumpAndSettle();
      expect(find.text('party-parrot'), findsNothing);
    },
  );

  testWidgets('PikoRichText renders mention chips and embed cards cleanly', (
    tester,
  ) async {
    const uid = 'a3bbbece-dbd6-4e41-8a9c-0e8d8277c238';
    const cid = '11111111-1111-1111-1111-111111111111';
    const rid = '22222222-2222-2222-2222-222222222222';
    const eid = 'da829044-61f2-4665-b4b6-1570bd35aee6';

    var tappedUser = '';
    var tappedChannel = '';
    var tappedChannelInfo = '';
    var tappedRole = '';

    await tester.pumpWidget(
      MaterialApp(
        theme: PikoTheme.forPreset(PikoThemePreset.oled),
        home: Scaffold(
          body: SelectionArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                PikoRichText(
                  text: 'Welcome <@$uid> in <#$cid> <@&$rid> <:cat:$eid>',
                  profiles: const <String, YapinProfile>{
                    uid: YapinProfile(
                      id: uid,
                      username: 'alex',
                      displayName: 'Alex',
                    ),
                  },
                  channels: const <YapinChannel>[
                    YapinChannel(id: cid, kind: 'text', name: 'general'),
                  ],
                  roles: const <YapinRole>[
                    YapinRole(
                      id: rid,
                      serverId: 's1',
                      name: 'Staff',
                      color: '#10B981',
                    ),
                  ],
                  emojisById: const <String, YapinEmoji>{
                    eid: YapinEmoji(
                      id: eid,
                      name: 'cat',
                      path: 'emoji/cat.png',
                    ),
                  },
                  onUserMentionTap: (id, _) => tappedUser = id,
                  onChannelMentionTap: (id) => tappedChannel = id,
                  onChannelMentionInfoTap: (id, _) => tappedChannelInfo = id,
                  onRoleMentionTap: (id, _) => tappedRole = id,
                ),
                PikoInviteCardView(
                  card: const YapinInviteCard(
                    code: 'abc',
                    serverId: 's1',
                    name: 'Piko HQ',
                    memberCount: 50,
                    onlineCount: 12,
                    partner: true,
                  ),
                  onJoin: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('@Alex'), findsOneWidget);
    expect(tester.widget<Text>(find.text('@Alex')).style?.fontSize, 14);
    expect(
      tester
          .widgetList<MouseRegion>(
            find.ancestor(
              of: find.text('@Alex'),
              matching: find.byType(MouseRegion),
            ),
          )
          .any((region) => region.cursor == SystemMouseCursors.click),
      isTrue,
    );
    expect(
      tester
          .widgetList<SelectionContainer>(
            find.ancestor(
              of: find.text('@Alex'),
              matching: find.byType(SelectionContainer),
            ),
          )
          .any((container) => container.registrar == null),
      isTrue,
    );
    expect(find.text('#general'), findsOneWidget);
    expect(
      tester
          .widgetList<MouseRegion>(
            find.ancestor(
              of: find.text('#general'),
              matching: find.byType(MouseRegion),
            ),
          )
          .any((region) => region.cursor == SystemMouseCursors.click),
      isTrue,
    );
    expect(
      tester
          .widgetList<SelectionContainer>(
            find.ancestor(
              of: find.text('#general'),
              matching: find.byType(SelectionContainer),
            ),
          )
          .any((container) => container.registrar == null),
      isTrue,
    );
    expect(find.text('@Staff'), findsOneWidget);
    expect(find.byType(PikoMediaImage), findsOneWidget);
    expect(find.text('<:cat:$eid>'), findsNothing);
    expect(find.text('Join Server'), findsOneWidget);
    expect(find.text('12 Online'), findsOneWidget);

    await tester.sendEventToBinding(
      PointerHoverEvent(position: tester.getCenter(find.text('@Alex'))),
    );
    await tester.pump();
    expect(tester.widget<Text>(find.text('@Alex')).style?.decoration, isNull);

    await tester.tap(find.text('@Alex'));
    expect(tappedUser, uid);
    await tester.tap(find.text('#general'));
    expect(tappedChannelInfo, cid);
    expect(tappedChannel, isEmpty);
    await tester.tap(find.text('@Staff'));
    expect(tappedRole, rid);
  });

  testWidgets('PikoImagePreview opens right-click context menu', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: PikoTheme.forPreset(PikoThemePreset.oled),
        home: Scaffold(
          body: Center(
            child: PikoImagePreview(
              imageUrl: 'https://example.com/pic.png',
              suggestedName: 'pic.png',
              onSaveImage: (_, {suggestedName}) async {},
              onOpenLink: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(PikoImagePreview), buttons: kSecondaryButton);
    await tester.pumpAndSettle();

    expect(find.text('View full size'), findsOneWidget);
    expect(find.text('Save image…'), findsOneWidget);
    expect(find.text('Open in browser'), findsOneWidget);
    expect(find.text('Copy image URL'), findsOneWidget);
  });

  testWidgets(
    'PikoComponentsView renders V2 container, poll card, ephemeral reply, and invite metadata',
    (tester) async {
      var voted = <String>[];
      var dismissed = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  PikoComponentsView(
                    messageId: 'm-v2',
                    rawComponents: const <Map<String, dynamic>>[
                      <String, dynamic>{
                        'type': 17,
                        'accent_color': 0x4E5CF6,
                        'components': <Map<String, dynamic>>[
                          <String, dynamic>{
                            'type': 9,
                            'components': <Map<String, dynamic>>[
                              <String, dynamic>{
                                'type': 10,
                                'content': 'Deployment ready',
                              },
                            ],
                            'accessory': <String, dynamic>{
                              'type': 2,
                              'label': 'Inspect',
                              'style': 1,
                              'custom_id': 'inspect',
                            },
                          },
                          <String, dynamic>{'type': 14, 'divider': true},
                          <String, dynamic>{
                            'type': 10,
                            'content': 'All checks green',
                          },
                        ],
                      },
                    ],
                    onPressButton: (_, _) async {},
                    onOpenLink: (_) {},
                  ),
                  PikoPollCard(
                    poll: YapinPoll(
                      id: 'p-1',
                      messageId: 'm-p',
                      channelId: 'c-1',
                      question: 'Ship tonight?',
                      options: const <YapinPollOption>[
                        YapinPollOption(
                          id: 'yes',
                          text: 'Yes',
                          votes: 3,
                          mine: false,
                        ),
                        YapinPollOption(
                          id: 'later',
                          text: 'Later',
                          votes: 1,
                          mine: true,
                        ),
                      ],
                    ),
                    onVote: (ids) => voted = ids,
                  ),
                  PikoEphemeralReplyCard(
                    reply: const YapinInteractionReply(
                      id: 'ep-1',
                      interactionId: 'int-1',
                      botName: 'Base',
                      content: 'Done!',
                    ),
                    onDismiss: () => dismissed = true,
                    onPressButton: (_, _) async {},
                    onOpenLink: (_) {},
                  ),
                  PikoInviteCardView(
                    card: YapinInviteCard(
                      code: 'xyz',
                      serverId: 's-1',
                      name: 'Builders',
                      createdAt: DateTime.utc(2026, 5, 1),
                      memberCount: 20,
                      onlineCount: 5,
                    ),
                    onJoin: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Deployment ready'), findsOneWidget);
      expect(find.text('Inspect'), findsOneWidget);
      expect(find.text('All checks green'), findsOneWidget);
      expect(find.text('Ship tonight?'), findsOneWidget);
      expect(find.text('4 votes'), findsOneWidget);
      expect(find.text('Base · Only you can see this'), findsOneWidget);
      expect(find.text('Created May 2026'), findsOneWidget);

      await tester.tap(find.text('Yes'));
      expect(voted, <String>['yes']);
      await tester.tap(find.text('Dismiss'));
      expect(dismissed, isTrue);
    },
  );
}
