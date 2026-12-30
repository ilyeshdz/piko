import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/profile.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/features/workspace/widgets/chat_pane.dart';
import 'package:piko/features/workspace/workspace_state.dart';
import 'package:piko/ui/piko_ui.dart';

void main() {
  testWidgets(
    'Create poll uses PikoDialog, validates inputs, manages options, and submits',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      String? createdQuestion;
      List<String>? createdOptions;
      bool? createdMulti;

      const state = WorkspaceState(
        currentUserId: 'u-me',
        activeServerId: 's-1',
        activeChannelId: 'c-1',
        servers: <YapinServer>[
          YapinServer(id: 's-1', name: 'Piko HQ', ownerId: 'u-me'),
        ],
        channels: <YapinChannel>[
          YapinChannel(
            id: 'c-1',
            kind: 'text',
            name: 'general',
            serverId: 's-1',
          ),
        ],
        profiles: <String, YapinProfile>{
          'u-me': YapinProfile(id: 'u-me', username: 'me', displayName: 'Me'),
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: Scaffold(
            body: ChatPane(
              state: state,
              isFavorite: false,
              compactMode: false,
              showTypingIndicators: false,
              sendOnEnter: true,
              onSendMessage: (_, {replyToId}) async {},
              onEditMessage: (_, _, _) async {},
              onDeleteMessage: (_, _) async {},
              onRetryMessage: (_, _) async {},
              onDiscardMessage: (_, _) {},
              onToggleReaction: (_, _, {superReaction = false}) async {},
              onLoadOlder: () {},
              onToggleFavorite: () {},
              onToggleMembers: () {},
              onSearchChanged: (_) {},
              onDismissUnreadBanner: () {},
              onAuthorTap: (_, _) {},
              onChannelMentionTap: (_) {},
              onLinkTap: (_) {},
              onPressButton: (_, _) async {},
              onCreatePoll:
                  ({
                    required String channelId,
                    required String question,
                    required List<String> options,
                    bool multi = false,
                    int? hours,
                  }) async {
                    createdQuestion = question;
                    createdOptions = options;
                    createdMulti = multi;
                  },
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
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(LucideIcons.plus));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create poll'));
      await tester.pumpAndSettle();

      expect(find.byType(PikoDialog), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(PikoSettingTile), findsOneWidget);
      expect(find.byType(PikoSwitch), findsOneWidget);

      // Validation: empty question
      await tester.tap(find.text('Create poll').last);
      await tester.pumpAndSettle();
      expect(find.byType(PikoBanner), findsOneWidget);
      expect(find.text('Add a question to continue.'), findsOneWidget);

      // Add option and duplicate validation
      await tester.enterText(
        find.widgetWithText(PikoInput, 'What do you want to ask?'),
        'Lunch?',
      );
      await tester.enterText(
        find.widgetWithText(PikoInput, 'Option 1'),
        'Pizza',
      );
      await tester.enterText(
        find.widgetWithText(PikoInput, 'Option 2'),
        'Pizza',
      );
      await tester.tap(find.text('Create poll').last);
      await tester.pumpAndSettle();
      expect(find.text('Answer options must be unique.'), findsOneWidget);

      // Add a third option, remove the duplicate, toggle multi, submit
      await tester.tap(find.text('Add option'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(PikoInput, 'Option 3'),
        'Ramen',
      );
      await tester.tap(find.bySemanticsLabel('Remove option 2'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(PikoSwitch));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Create poll').last);
      await tester.pumpAndSettle();

      expect(createdQuestion, 'Lunch?');
      expect(createdOptions, <String>['Pizza', 'Ramen']);
      expect(createdMulti, isTrue);
      expect(find.byType(PikoDialog), findsNothing);
    },
  );
}
