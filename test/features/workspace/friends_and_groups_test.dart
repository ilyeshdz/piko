import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/cache/piko_cache_store.dart';
import 'package:piko/core/models/bot.dart';
import 'package:piko/core/models/profile.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/core/models/server_template.dart';
import 'package:piko/core/repositories/workspace_repository.dart';
import 'package:piko/features/workspace/widgets/create_group_dialog.dart';
import 'package:piko/features/workspace/widgets/friends_pane.dart';
import 'package:piko/features/workspace/widgets/server_discovery_pane.dart';
import 'package:piko/features/workspace/workspace_controller.dart';
import 'package:piko/features/workspace/workspace_state.dart';
import 'package:piko/ui/piko_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _waitForBootstrap(ProviderContainer container) async {
  for (var i = 0; i < 50; i++) {
    if (!container.read(workspaceControllerProvider).isBootstrapping) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('Discover uses category navigation and community cards', (
    tester,
  ) async {
    String? joinedServer;
    await tester.pumpWidget(
      MaterialApp(
        theme: PikoTheme.forPreset(PikoThemePreset.oled),
        home: Scaffold(
          body: ServerDiscoveryPane(
            servers: const <YapinServer>[
              YapinServer(
                id: 'public-1',
                name: 'Co-op Corner',
                ownerId: 'owner-1',
                description: 'Find teammates for relaxed co-op games.',
                memberCount: 74,
                discoverable: true,
              ),
            ],
            loading: false,
            query: '',
            onQueryChanged: (_) {},
            onJoin: (id) => joinedServer = id,
            onRefresh: () {},
          ),
        ),
      ),
    );

    expect(find.text('All'), findsOneWidget);
    expect(find.text('Gaming'), findsOneWidget);
    expect(find.text('Search communities'), findsOneWidget);
    expect(find.text('Co-op Corner'), findsOneWidget);
    expect(find.text('Create a server'), findsNothing);
    await tester.tap(find.text('Gaming'));
    await tester.pump();
    expect(find.text('Co-op Corner'), findsOneWidget);
    await tester.tap(find.text('Join'));
    expect(joinedServer, 'public-1');
  });

  testWidgets('ServerDiscoveryPane virtualizes 100 server cards cleanly', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final servers = List<YapinServer>.generate(
      100,
      (i) => YapinServer(
        id: 'pub-$i',
        name: 'Community With A Fairly Long Name #$i',
        ownerId: 'owner-1',
        description: 'Find teammates for relaxed co-op games, events, and late-night chats across time zones.',
        memberCount: 74 + i,
        discoverable: true,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: PikoTheme.forPreset(PikoThemePreset.oled),
        home: Scaffold(
          body: ServerDiscoveryPane(
            servers: servers,
            loading: false,
            query: '',
            onQueryChanged: (_) {},
            onJoin: (_) {},
            onRefresh: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(GridView), findsOneWidget);
    expect(find.text('Join').evaluate().length, lessThan(25));
  });

  testWidgets('Discover bots render from the Explore sidebar selection', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: PikoTheme.forPreset(PikoThemePreset.oled),
        home: Scaffold(
          body: ServerDiscoveryPane(
            section: WorkspaceExploreSection.bots,
            servers: const <YapinServer>[],
            loading: false,
            query: '',
            onQueryChanged: (_) {},
            onJoin: (_) {},
            onRefresh: () {},
            bots: const <YapinCommunityBot>[
              YapinCommunityBot(
                id: 'bot-1',
                name: 'Modmate',
                ownerName: 'Yapin creator',
                description: 'Moderation and audit tools for your server.',
                category: 'Moderation',
                serverCount: 34,
              ),
            ],
            onLoadBots: (_, _, _) {},
            onBotQueryChanged: (_, _, _) {},
            onLoadBotTargets: (_) async => const <YapinBotServerTarget>[],
            onAddBot: ({required botId, required serverId}) async => null,
          ),
        ),
      ),
    );

    expect(find.text('Modmate'), findsOneWidget);
    expect(find.text('Moderation · 34 servers'), findsOneWidget);
    expect(find.text('Servers'), findsNothing);
    expect(find.text('Bots'), findsNothing);
  });

  test(
    'Discover searches, joins public demo servers, and creates a server',
    () async {
      final repo = DemoWorkspaceRepository(simulateReplies: false);
      final container = ProviderContainer(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(repo),
          pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await repo.dispose();
      });

      final ctrl = container.read(workspaceControllerProvider.notifier);
      await _waitForBootstrap(container);
      await ctrl.selectDiscover();
      expect(
        container.read(workspaceControllerProvider).discoverableServers,
        hasLength(2),
      );

      await ctrl.loadDiscoverableServers(query: 'co-op');
      expect(
        container
            .read(workspaceControllerProvider)
            .discoverableServers
            .single
            .name,
        'Co-op Corner',
      );

      await ctrl.joinPublicServerFromTag('demo-discover-gaming');
      var state = container.read(workspaceControllerProvider);
      expect(state.activeServerId, 'demo-discover-gaming');
      expect(state.activeChannel?.name, 'general');

      final created = await ctrl.createServer(
        name: 'My new space',
        description: 'A place to hang out.',
        template: YapinServerTemplate.gaming,
      );
      state = container.read(workspaceControllerProvider);
      expect(created, isNull);
      expect(state.activeServer?.name, 'My new space');
      expect(state.activeChannel?.name, 'welcome');
      expect(
        state.allChannels
            .where((channel) => channel.serverId == state.activeServerId)
            .map((channel) => channel.name),
        containsAll(<String>[
          'welcome',
          'rules',
          'announcements',
          'general',
          'looking-for-group',
          'clips',
          'Lobby',
          'Squad 1',
          'Squad 2',
        ]),
      );
    },
  );

  test('DemoWorkspaceRepository and WorkspaceController support friends and group DMs', () async {
    final repo = DemoWorkspaceRepository(simulateReplies: false);
    final container = ProviderContainer(
      overrides: [
        workspaceRepositoryProvider.overrideWithValue(repo),
        pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await repo.dispose();
    });

    final ctrl = container.read(workspaceControllerProvider.notifier);
    await _waitForBootstrap(container);

    var state = container.read(workspaceControllerProvider);
    expect(state.acceptedFriendIds, hasLength(3));
    expect(state.incomingFriendRequestIds, hasLength(1));

    // Accept incoming request
    final incomingId = state.incomingFriendRequestIds.first;
    await ctrl.respondFriendRequest(incomingId, accept: true);
    state = container.read(workspaceControllerProvider);
    expect(state.friends[incomingId], 'accepted');
    expect(state.pendingFriendRequestCount, 0);

    // Send friend request
    final sendErr = await ctrl.sendFriendRequest('newbie');
    expect(sendErr, isNull);
    state = container.read(workspaceControllerProvider);
    expect(state.outgoingFriendRequestIds, hasLength(1));

    // Remove friend
    await ctrl.removeFriend(incomingId);
    state = container.read(workspaceControllerProvider);
    expect(state.friends.containsKey(incomingId), isFalse);

    // Open Saved Notes
    await ctrl.openSavedNotes();
    state = container.read(workspaceControllerProvider);
    expect(state.activeChannel?.id, 'dm-self-notes');
    expect(state.showingFriendsView, isFalse);

    // Create, update, add/remove member, leave Group DM
    final createErr = await ctrl.createGroupDm(
      memberIds: state.acceptedFriendIds.take(2).toList(),
      name: 'Weekend Crew',
    );
    expect(createErr, isNull);
    state = container.read(workspaceControllerProvider);
    final group = state.activeChannel!;
    expect(group.kind, 'group');
    expect(group.name, 'Weekend Crew');
    expect(group.memberIds, hasLength(3));

    final updateErr = await ctrl.updateGroupDm(
      channelId: group.id,
      name: 'Ship Crew',
    );
    expect(updateErr, isNull);
    expect(
      container.read(workspaceControllerProvider).activeChannel?.name,
      'Ship Crew',
    );

    final remainingFriend = state.acceptedFriendIds.firstWhere(
      (id) => !group.memberIds.contains(id),
    );
    final addErr = await ctrl.addGroupMembers(group.id, <String>[
      remainingFriend,
    ]);
    expect(addErr, isNull);
    expect(
      container.read(workspaceControllerProvider).activeChannel?.memberIds,
      contains(remainingFriend),
    );

    final rmErr = await ctrl.removeGroupMember(group.id, remainingFriend);
    expect(rmErr, isNull);
    expect(
      container.read(workspaceControllerProvider).activeChannel?.memberIds,
      isNot(contains(remainingFriend)),
    );

    await ctrl.leaveGroupDm(group.id);
    expect(
      container
          .read(workspaceControllerProvider)
          .dmChannels
          .any((c) => c.id == group.id),
      isFalse,
    );
  });

  testWidgets(
    'FriendsPane navigates tabs, accepts requests, and sends friend request',
    (tester) async {
      String? acceptedId;
      String? requestedUsername;

      const state = WorkspaceState(
        currentUserId: 'u-me',
        profiles: <String, YapinProfile>{
          'u-1': YapinProfile(id: 'u-1', username: 'alex', displayName: 'Alex'),
          'u-2': YapinProfile(id: 'u-2', username: 'sam', displayName: 'Sam'),
        },
        friends: <String, String>{'u-1': 'accepted', 'u-2': 'incoming'},
        presenceByUser: <String, String>{'u-1': 'online', 'u-2': 'idle'},
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: Scaffold(
            body: FriendsPane(
              state: state,
              onOpenDm: (_) {},
              onOpenProfile: (_, _) {},
              onSendFriendRequest: (username, {note}) async {
                requestedUsername = username;
                return null;
              },
              onRespondFriendRequest: (uid, {required accept}) {
                if (accept) acceptedId = uid;
              },
              onRemoveFriend: (_) {},
              onToggleBlock: (_) {},
              onCreateGroup: () {},
            ),
          ),
        ),
      );

      expect(find.text('Alex'), findsOneWidget);
      await tester.tap(find.text('Pending'));
      await tester.pumpAndSettle();
      expect(find.text('Sam'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Accept'));
      expect(acceptedId, 'u-2');

      await tester.tap(find.text('Add Friend'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'maya');
      await tester.tap(find.text('Send Friend Request'));
      await tester.pumpAndSettle();

      expect(requestedUsername, 'maya');
      expect(find.text('Friend request sent to @maya.'), findsOneWidget);
    },
  );

  testWidgets(
    'CreateGroupDialog supports search, chip selection, and 2-step submission',
    (tester) async {
      List<String>? createdMembers;
      String? createdName;

      await tester.pumpWidget(
        MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: Scaffold(
            body: Center(
              child: CreateGroupDialog(
                friendIds: const <String>['u-1', 'u-2'],
                profiles: const <String, YapinProfile>{
                  'u-1': YapinProfile(
                    id: 'u-1',
                    username: 'xeq',
                    displayName: '6ipdmg',
                  ),
                  'u-2': YapinProfile(
                    id: 'u-2',
                    username: 'diggleburb',
                    displayName: 'Diggle',
                  ),
                },
                presenceByUser: const <String, String>{
                  'u-1': 'online',
                  'u-2': 'idle',
                },
                maxMembers: 24,
                onCreate: ({required memberIds, name, iconFile}) async {
                  createdMembers = memberIds;
                  createdName = name;
                  return null;
                },
              ),
            ),
          ),
        ),
      );

      expect(find.text('Create a group'), findsOneWidget);
      expect(find.text("Pick who's in it (up to 24 friends)."), findsOneWidget);
      expect(find.byType(PikoCheckbox), findsNWidgets(2));

      // Select 6ipdmg via row/checkbox
      await tester.tap(find.bySemanticsLabel('Select 6ipdmg'));
      await tester.pumpAndSettle();

      // Advance to step 2
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Customize your group'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Late Night');
      await tester.tap(find.text('Create group'));
      await tester.pumpAndSettle();

      expect(createdMembers, <String>['u-1']);
      expect(createdName, 'Late Night');
    },
  );
}
