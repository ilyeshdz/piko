import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/auth/session_storage.dart';
import 'package:piko/core/cache/piko_cache_store.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/core/realtime/realtime_models.dart';
import 'package:piko/core/repositories/workspace_repository.dart';
import 'package:piko/features/auth/auth_controller.dart';
import 'package:piko/features/workspace/widgets/chat_pane.dart';
import 'package:piko/features/workspace/widgets/member_list_pane.dart';
import 'package:piko/features/workspace/widgets/server_rail.dart';
import 'package:piko/features/workspace/widgets/workspace_shell.dart';
import 'package:piko/features/workspace/workspace_controller.dart';
import 'package:piko/features/workspace/workspace_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ControllableDemoRepo extends DemoWorkspaceRepository {
  _ControllableDemoRepo() : super(simulateReplies: false) {
    _parentSub = super.liveEvents.listen(_merged.add);
  }

  final StreamController<RealtimeEvent> _merged =
      StreamController<RealtimeEvent>.broadcast();
  late final StreamSubscription<RealtimeEvent> _parentSub;

  void emit(RealtimeEvent event) => _merged.add(event);

  @override
  Stream<RealtimeEvent> get liveEvents => _merged.stream;

  @override
  Future<void> dispose() async {
    await _parentSub.cancel();
    await _merged.close();
    await super.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('unreadCountsByServer matches unreadCountForServer across filters', () {
    final state = WorkspaceState(
      currentUserId: 'u1',
      servers: const [
        YapinServer(id: 's1', name: 'One', ownerId: 'owner'),
        YapinServer(id: 's2', name: 'Two', ownerId: 'owner'),
        YapinServer(id: 's3', name: 'Muted', ownerId: 'owner'),
      ],
      channels: const [
        YapinChannel(id: 'c1', serverId: 's1', kind: 'text', name: 'a'),
        YapinChannel(id: 'c2', serverId: 's1', kind: 'text', name: 'b'),
        YapinChannel(id: 'c3', serverId: 's1', kind: 'text', name: 'muted'),
        YapinChannel(
          id: 'c4',
          serverId: 's1',
          kind: 'text',
          name: 'hidden',
          isPrivate: true,
        ),
        YapinChannel(id: 'c5', serverId: 's2', kind: 'text', name: 'general'),
        YapinChannel(id: 'c6', serverId: 's3', kind: 'text', name: 'quiet'),
      ],
      unreadByChannel: const {
        'c1': 2,
        'c2': 5,
        'c3': 10,
        'c4': 9,
        'c5': 3,
        'c6': 7,
      },
      mutedChannelIds: const {'c3'},
      mutedServerIds: const {'s3'},
    );

    final counts = state.unreadCountsByServer();
    expect(counts, {'s1': 7, 's2': 3});
    for (final server in state.servers) {
      expect(counts[server.id] ?? 0, state.unreadCountForServer(server.id));
    }
  });

  test('primaryRoleForMember returns highest role without allocating', () {
    final state = WorkspaceState(
      rolesByServer: const {
        's1': [
          YapinRole(id: 'r1', serverId: 's1', name: 'Member', position: 1),
          YapinRole(id: 'r2', serverId: 's1', name: 'Admin', position: 10),
          YapinRole(id: 'r3', serverId: 's1', name: 'Mod', position: 5),
        ],
      },
      memberRolesByServer: const {
        's1': {
          'u1': ['r1', 'r2', 'r3'],
          'u2': ['r3', 'r1'],
          'u3': [],
        },
      },
    );

    expect(state.primaryRoleForMember('s1', 'u1')?.id, 'r2');
    expect(state.primaryRoleForMember('s1', 'u2')?.id, 'r3');
    expect(state.primaryRoleForMember('s1', 'u3'), isNull);
    expect(state.primaryRoleForMember('s1', 'missing'), isNull);
    expect(state.primaryRoleForMember('missing', 'u1'), isNull);
  });

  testWidgets(
    'WorkspaceShell isolates ServerRail, MemberListPane, and ChatPane rebuilds',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repo = _ControllableDemoRepo();
      final container = ProviderContainer(
        overrides: [
          sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
          pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
          workspaceRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(() {
        container.dispose();
        repo.dispose();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: PikoTheme.forPreset(PikoThemePreset.oled),
            home: const WorkspaceShell(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final initialState = container.read(workspaceControllerProvider);
      final activeCid = initialState.activeChannelId!;
      final serverId = initialState.activeServerId!;
      final authorId = (initialState.membersByServer[serverId] ?? const [])
          .firstWhere(
            (id) => id != initialState.currentUserId,
            orElse: () => '00000000-0000-4000-8000-000000000002',
          );

      final prevHook = debugOnRebuildDirtyWidget;
      var railBuilds = 0;
      var chatBuilds = 0;
      var memberBuilds = 0;
      debugOnRebuildDirtyWidget = (element, builtOnce) {
        if (element.widget is ServerRail) railBuilds++;
        if (element.widget is ChatPane) chatBuilds++;
        if (element.widget is MemberListPane) memberBuilds++;
        prevHook?.call(element, builtOnce);
      };
      addTearDown(() => debugOnRebuildDirtyWidget = prevHook);

      // Incoming message in active channel should rebuild ChatPane only.
      repo.emit(
        RtMessageEvent(
          operation: 'INSERT',
          record: {
            'id': 'perf-msg-1',
            'channel_id': activeCid,
            'author_id': authorId,
            'content': 'hello isolated shell',
            'created_at': DateTime.utc(2027, 1, 2, 0, 0, 1).toIso8601String(),
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(chatBuilds, greaterThan(0));
      expect(railBuilds, 0);
      expect(memberBuilds, 0);

      // Presence update in server view should not rebuild ServerRail or ChatPane.
      chatBuilds = 0;
      railBuilds = 0;
      memberBuilds = 0;

      final currentPresence =
          container.read(workspaceControllerProvider).presenceByUser[authorId];
      final nextPresence = currentPresence == 'dnd' ? 'idle' : 'dnd';
      repo.emit(
        RtPresenceEvent(
          full: false,
          serverId: serverId,
          rows: [
            {'uid': authorId, 'st': nextPresence},
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(memberBuilds, greaterThan(0));
      expect(railBuilds, 0);
      expect(chatBuilds, 0);
    },
  );
}
