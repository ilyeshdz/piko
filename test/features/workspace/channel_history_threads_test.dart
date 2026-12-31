import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/message.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/features/workspace/widgets/chat_pane.dart';
import 'package:piko/features/workspace/workspace_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('attached and standalone threads open from channel history', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final opened = <String>[];
    final createdAt = DateTime.utc(2026, 12, 30, 12);
    final state = WorkspaceState(
      currentUserId: 'owner',
      activeServerId: 'server',
      activeChannelId: 'channel',
      participatedThreadIds: const {'standalone'},
      servers: const [
        YapinServer(id: 'server', name: 'Server', ownerId: 'owner'),
      ],
      channels: [
        const YapinChannel(id: 'channel', kind: 'text', serverId: 'server'),
        YapinChannel(
          id: 'attached',
          kind: 'thread',
          serverId: 'server',
          name: 'Attached thread',
          threadCreatorId: 'owner',
          parentId: 'channel',
          starterMessageId: 'starter',
          threadCreatedAt: createdAt,
          threadReplyCount: 1,
        ),
        YapinChannel(
          id: 'standalone',
          kind: 'thread',
          serverId: 'server',
          name: 'Standalone thread',
          threadCreatorId: 'someone-else',
          threadReplyCount: 0,
          parentId: 'channel',
          threadCreatedAt: createdAt.add(const Duration(minutes: 1)),
        ),
        YapinChannel(
          id: 'unjoined',
          kind: 'thread',
          serverId: 'server',
          name: 'Unjoined thread',
          threadCreatorId: 'someone-else',
          parentId: 'channel',
          starterMessageId: 'starter',
          threadCreatedAt: createdAt,
        ),
      ],
      messagesByChannel: {
        'channel': [
          YapinMessage(
            id: 'starter',
            channelId: 'channel',
            authorId: 'owner',
            content: 'Starter message',
            createdAt: createdAt,
          ),
        ],
      },
    );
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
              onChannelMentionTap: opened.add,
              onLinkTap: (_) {},
              onPressButton: (_, _) async {},
              onJoinInvite: (_) {},
              onRunCommand: ({
                required channelId,
                required botId,
                required commandName,
                required args,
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
    final starter = find.text('Starter message', findRichText: true);
    final attached = find.text('Attached thread');
    final standalone = find.text('Standalone thread');
    expect(
      tester.getTopLeft(attached).dy,
      greaterThan(tester.getTopLeft(starter).dy),
    );
    expect(
      tester.getTopLeft(standalone).dy,
      greaterThan(tester.getTopLeft(attached).dy),
    );
    expect(
      tester.getTopLeft(attached).dx,
      closeTo(tester.getTopLeft(starter).dx, 1),
    );
    expect(
      tester.getTopLeft(standalone).dx,
      closeTo(tester.getTopLeft(attached).dx, 1),
    );
    expect(find.text('1 reply'), findsOneWidget);
    expect(find.text('No replies yet'), findsOneWidget);
    expect(find.text('Unjoined thread'), findsNothing);
    await tester.tap(attached);
    await tester.tap(standalone);
    expect(opened, ['attached', 'standalone']);
  });
}
