import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/bootstrap_payload.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/emoji.dart';
import 'package:piko/core/models/message.dart';
import 'package:piko/core/models/profile.dart';
import 'package:piko/features/workspace/widgets/chat_pane.dart';
import 'package:piko/features/workspace/widgets/composer_media_picker.dart';
import 'package:piko/features/workspace/workspace_state.dart';
import 'package:piko/ui/piko_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'message reactions show super pills, hover quick reactions, and picker wiring',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await tester.binding.setSurfaceSize(const Size(1280, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final message = YapinMessage(
        id: 'm-1',
        channelId: 'dm-1',
        authorId: 'u-alex',
        content: 'Hello there',
        createdAt: DateTime(2026, 12, 30, 12),
      );
      final state = WorkspaceState(
        currentUserId: 'u-me',
        activeServerId: 's1',
        activeChannelId: 'dm-1',
        dmChannels: const <YapinChannel>[
          YapinChannel(id: 'dm-1', kind: 'dm', name: 'Alex'),
        ],
        profiles: const <String, YapinProfile>{
          'u-me': YapinProfile(id: 'u-me', username: 'me', displayName: 'Me'),
          'u-alex': YapinProfile(
            id: 'u-alex',
            username: 'alex',
            displayName: 'Alex',
          ),
          '22222222-2222-4222-8222-222222222222': YapinProfile(
            id: '22222222-2222-4222-8222-222222222222',
            username: 'alexandra',
            displayName: 'Alexandra',
            avatarPath: 'avatars/alexandra.png',
          ),
        },
        emojisById: const <String, YapinEmoji>{
          'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa': YapinEmoji(
            id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            name: 'pinheart',
            path: 'emoji/pinheart.png',
            animated: true,
          ),
        },
        channels: const <YapinChannel>[
          YapinChannel(
            id: '33333333-3333-4333-8333-333333333333',
            serverId: 's1',
            kind: 'text',
            name: 'general',
          ),
        ],
        membersByServer: const <String, List<String>>{
          's1': <String>['22222222-2222-4222-8222-222222222222'],
        },
        messagesByChannel: <String, List<YapinMessage>>{
          'dm-1': <YapinMessage>[message],
        },
        reactionsByMessage: const <String, List<YapinReaction>>{
          'm-1': <YapinReaction>[
            YapinReaction(
              id: 'r-1',
              messageId: 'm-1',
              userId: 'u-alex',
              emoji: '😂',
            ),
            YapinReaction(
              id: 'r-2',
              messageId: 'm-1',
              userId: 'u-me',
              emoji: '🔥',
              isSuper: true,
            ),
          ],
        },
        featureFlagsByKey: const <String, YapinFeatureFlag>{
          'super_reactions': YapinFeatureFlag(
            key: 'super_reactions',
            enabled: true,
          ),
        },
      );

      final reactionCalls =
          <({String messageId, String emoji, bool superReaction})>[];

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: PikoTheme.forPreset(PikoThemePreset.oled),
            home: Scaffold(
              body: ChatPane(
                state: state,
                isFavorite: false,
                compactMode: false,
                showTypingIndicators: false,
                sendOnEnter: true,
                quickReactionEmojis: const <String>[
                  '👍',
                  '❤️',
                  '🚀',
                  '🎉',
                  '🔥',
                  '<a:pinheart:aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa>',
                ],
                onSendMessage: (_, {replyToId}) async {},
                onEditMessage: (_, _, _) async {},
                onDeleteMessage: (_, _) async {},
                onRetryMessage: (_, _) async {},
                onDiscardMessage: (_, _) {},
                onToggleReaction:
                    (messageId, emoji, {superReaction = false}) async {
                      reactionCalls.add((
                        messageId: messageId,
                        emoji: emoji,
                        superReaction: superReaction,
                      ));
                    },
                onLoadOlder: () {},
                onToggleFavorite: () {},
                onToggleMembers: () {},
                onSearchChanged: (_) {},
                onDismissUnreadBanner: () {},
                onAuthorTap: (_, _) {},
                onChannelMentionTap: (_) {},
                onLinkTap: (_) {},
                onPressButton: (_, _) async {},
                onJoinInvite: (_) {},
                onRunCommand: ({
                  required String channelId,
                  required String botId,
                  required String commandName,
                  required String args,
                }) async {},
                onTyping: () {},
                onDismissNotice: () {},
                onLoadStickers: () async => const [],
                onSearchGifs: (_) async => const [],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final superPill = find.byKey(const ValueKey<String>('reaction-m-1-🔥'));
      final normalPill = find.byKey(const ValueKey<String>('reaction-m-1-😂'));
      expect(superPill, findsOneWidget);
      expect(normalPill, findsOneWidget);
      expect(
        find.descendant(
          of: superPill,
          matching: find.byIcon(LucideIcons.sparkles),
        ),
        findsNothing,
      );
      // Reaction controls remain clickable and never inherit the text cursor
      // from the surrounding message SelectionArea.
      final pillMouseRegions = tester.widgetList<MouseRegion>(
        find.descendant(of: superPill, matching: find.byType(MouseRegion)),
      );
      expect(pillMouseRegions, isNotEmpty);
      expect(
        pillMouseRegions.every(
          (region) => region.cursor != SystemMouseCursors.text,
        ),
        isTrue,
      );
      expect(
        pillMouseRegions.any(
          (region) => region.cursor == SystemMouseCursors.click,
        ),
        isTrue,
      );
      final selectionContainers = tester.widgetList<SelectionContainer>(
        find.ancestor(of: superPill, matching: find.byType(SelectionContainer)),
      );
      expect(
        selectionContainers.any((container) => container.registrar == null),
        isTrue,
      );

      await tester.tap(normalPill);
      await tester.pumpAndSettle();
      expect(reactionCalls, hasLength(1));
      expect(reactionCalls.last.messageId, 'm-1');
      expect(reactionCalls.last.emoji, '😂');
      expect(reactionCalls.last.superReaction, isFalse);

      // Hovering the message reveals every configured quick reaction button.
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(normalPill));
      await tester.pumpAndSettle();

      for (final emoji in <String>['👍', '❤️', '🚀', '🎉', '🔥']) {
        expect(find.byKey(ValueKey<String>('quick-$emoji')), findsOneWidget);
      }

      final quickRocket = find.byKey(const ValueKey<String>('quick-🚀'));
      await mouse.moveTo(tester.getCenter(quickRocket));
      await tester.pumpAndSettle();
      expect(find.text('Click to react'), findsOneWidget);
      expect(find.text('rocket'), findsOneWidget);

      await tester.tap(quickRocket);
      await tester.pumpAndSettle();
      expect(reactionCalls, hasLength(2));
      expect(reactionCalls.last.messageId, 'm-1');
      expect(reactionCalls.last.emoji, '🚀');
      expect(reactionCalls.last.superReaction, isFalse);

      final composerInput = find.byType(PikoInput).last;
      final composerTextField = find.descendant(
        of: composerInput,
        matching: find.byType(TextField),
      );
      await tester.enterText(composerTextField, 'x @al');
      await tester.pumpAndSettle();
      expect(find.text('Member'), findsOneWidget);
      expect(find.byType(PikoAvatar), findsNWidgets(2));
      final memberSuggestion = find.ancestor(
        of: find.text('Member'),
        matching: find.byType(InkWell),
      );
      expect(
        tester.widget<InkWell>(memberSuggestion.first).mouseCursor,
        SystemMouseCursors.click,
      );
      await tester.tap(find.text('Member'));
      await tester.pumpAndSettle();
      var composerEditable = tester.widget<EditableText>(
        find.descendant(of: composerInput, matching: find.byType(EditableText)),
      );
      expect(
        composerEditable.controller.text,
        'x <@22222222-2222-4222-8222-222222222222> ',
      );
      var composerSpan = composerEditable.controller.buildTextSpan(
        context: tester.element(
          find.descendant(
            of: composerInput,
            matching: find.byType(EditableText),
          ),
        ),
        style: composerEditable.style,
        withComposing: false,
      );
      expect(
        composerSpan.toPlainText().length,
        composerEditable.controller.text.length,
      );
      final userChip = composerSpan.children!.whereType<WidgetSpan>().single;
      expect((userChip.child as Container).decoration, isA<BoxDecoration>());
      expect(((userChip.child as Container).child as Text).data, '@Alexandra');
      expect(find.text('@Alexandra'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pumpAndSettle();
      expect(composerEditable.controller.text, 'x ');

      await tester.enterText(composerTextField, '#ge');
      await tester.pumpAndSettle();
      expect(find.text('Channel'), findsOneWidget);
      await tester.tap(find.text('Channel'));
      await tester.pumpAndSettle();
      composerEditable = tester.widget<EditableText>(
        find.descendant(of: composerInput, matching: find.byType(EditableText)),
      );
      composerSpan = composerEditable.controller.buildTextSpan(
        context: tester.element(
          find.descendant(
            of: composerInput,
            matching: find.byType(EditableText),
          ),
        ),
        style: composerEditable.style,
        withComposing: false,
      );
      expect(
        composerEditable.controller.text,
        '<#33333333-3333-4333-8333-333333333333> ',
      );
      expect(find.text('#general'), findsOneWidget);
      expect(
        composerSpan.toPlainText().length,
        composerEditable.controller.text.length,
      );
      final channelChip = composerSpan.children!.whereType<WidgetSpan>().single;
      expect(((channelChip.child as Container).child as Text).data, '#general');

      // Opening the reaction picker exposes the super toggle and commits on pick.
      await mouse.moveTo(tester.getCenter(normalPill));
      await tester.pumpAndSettle();
      final addReaction = find.byWidgetPredicate(
        (widget) =>
            widget is PikoIconButton && widget.tooltip == 'Add reaction',
      );
      expect(addReaction, findsWidgets);
      final anchorRect = tester.getRect(addReaction.last);
      await tester.tap(addReaction.last);
      await tester.pumpAndSettle();

      expect(find.byType(ComposerMediaPicker), findsOneWidget);
      final pickerRect = tester.getRect(find.byType(ComposerMediaPicker));
      expect(pickerRect.left, greaterThanOrEqualTo(12));
      expect(pickerRect.top, greaterThanOrEqualTo(12));
      expect(pickerRect.right, lessThanOrEqualTo(1280 - 12));
      expect(pickerRect.bottom, lessThanOrEqualTo(820 - 12));
      expect(pickerRect.width, greaterThanOrEqualTo(420));
      // The message sits near the bottom, so the picker flips above it.
      expect(pickerRect.top, lessThan(anchorRect.top));
      expect(find.byType(PikoSuperReactionToggle), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ComposerMediaPicker),
          matching: find.text('Add reaction'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byType(PikoSuperReactionToggle));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ComposerMediaPicker),
          matching: find.text('Super reaction'),
        ),
        findsOneWidget,
      );

      final pickerSearch = find.descendant(
        of: find.byType(ComposerMediaPicker),
        matching: find.byType(TextField),
      );
      await tester.enterText(pickerSearch, 'rocket');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('search-emoji:🚀')));
      await tester.pumpAndSettle();

      expect(find.byType(ComposerMediaPicker), findsNothing);
      expect(reactionCalls, hasLength(3));
      expect(reactionCalls.last.messageId, 'm-1');
      expect(reactionCalls.last.emoji, '🚀');
      expect(reactionCalls.last.superReaction, isTrue);

      await tester.tap(
        find.text('Hello there'),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add reaction').first);
      await tester.pumpAndSettle();
      expect(find.text('pinheart'), findsOneWidget);
      expect(
        find.text('<a:pinheart:aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa>'),
        findsNothing,
      );
      final menuList = find.ancestor(
        of: find.text('pinheart'),
        matching: find.byType(PikoMenuList),
      );
      expect(
        find.descendant(of: menuList, matching: find.byType(PikoEmojiDisplay)),
        findsOneWidget,
      );
    },
  );
}
