import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/profile.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/features/workspace/widgets/server_rail.dart';
import 'package:piko/features/workspace/workspace_state.dart';
import 'package:piko/ui/piko_ui.dart';

void main() {
  testWidgets(
    'ServerRail renders PikoLogo for DM tile and shows clickable unread DM avatars',
    (tester) async {
      String? selectedDmId;
      var createServerTapped = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: Scaffold(
            body: ServerRail(
              servers: List<YapinServer>.generate(
                24,
                (index) => YapinServer(
                  id: 's$index',
                  name: 'Server $index',
                  ownerId: 'u1',
                ),
              ),
              folders: const <YapinServerFolder>[],
              openFolderIds: const <String>{},
              mutedServerIds: const <String>{},
              currentUserId: 'u1',
              navSection: WorkspaceNavSection.dms,
              activeServerId: null,
              activeChannelId: null,
              dmChannels: <YapinChannel>[
                YapinChannel(
                  id: 'dm-1',
                  kind: 'dm',
                  memberIds: const <String>['u1', 'u2'],
                  lastMessageAt: DateTime.utc(2026, 12, 29, 12, 0),
                ),
                YapinChannel(
                  id: 'dm-2',
                  kind: 'dm',
                  memberIds: const <String>['u1', 'u3'],
                  lastMessageAt: DateTime.utc(2026, 12, 29, 11, 0),
                ),
              ],
              profiles: const <String, YapinProfile>{
                'u2': YapinProfile(
                  id: 'u2',
                  username: 'alice',
                  displayName: 'Alice',
                ),
                'u3': YapinProfile(
                  id: 'u3',
                  username: 'bob',
                  displayName: 'Bob',
                ),
              },
              unreadByChannel: const <String, int>{'dm-1': 3, 'dm-2': 0},
              unreadForServer: (_) => 0,
              notificationCountForServer: (id) => id == 's0' ? 2 : 0,
              unreadForDms: 3,
              favoriteCount: 7,
              isDemo: false,
              onSelectDms: () {},
              onSelectDmChannel: (id) => selectedDmId = id,
              onSelectFavorites: () {},
              onSelectDiscover: () {},
              onCreateServer: () => createServerTapped = true,
              onSelectServer: (_) {},
              onToggleFolder: (_) {},
              onUpdateFolder: (_) async => null,
              onMarkServerRead: (_) {},
              onJumpToUnread: (_) {},
              onInvitePeople: (_) {},
              onToggleMuteServer: (_) {},
              onAddToFolder: (_, {folderId, newFolderName}) {},
              onRemoveFromFolder: (_) {},
              onMoveServer: (
                _, {
                targetServerId,
                targetFolderId,
                required insertAfter,
                required createGroup,
              }) {},
              onResetServerOrder: () {},
              onLeaveServer: (_) async {},
              onMoveFolder: (
                _, {
                targetServerId,
                targetFolderId,
                required insertAfter,
              }) {},
            ),
          ),
        ),
      );

      expect(find.byType(PikoLogo), findsOneWidget);
      // Only unread DM (Alice) appears under the DM Home logo tile.
      expect(find.text('AL'), findsOneWidget);
      expect(find.text('BO'), findsNothing);
      expect(find.text('3'), findsNWidgets(2));
      expect(find.text('2'), findsOneWidget);

      await tester.tap(find.text('AL'));
      expect(selectedDmId, 'dm-1');

      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('server-rail-dms')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('server-rail-favorites')),
        findsNothing,
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey<String>('server-rail-create')),
      );
      await tester.tap(find.byIcon(LucideIcons.plus));
      expect(createServerTapped, isTrue);
    },
  );

  testWidgets('opening a server folder expands without rail overflow', (
    tester,
  ) async {
    var isOpen = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: PikoTheme.forPreset(PikoThemePreset.oled),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ServerRail(
              servers: const <YapinServer>[
                YapinServer(id: 's1', name: 'One', ownerId: 'u1'),
                YapinServer(id: 's2', name: 'Two', ownerId: 'u1'),
              ],
              folders: const <YapinServerFolder>[
                YapinServerFolder(
                  id: 'f1',
                  name: 'Friends',
                  serverIds: <String>['s1', 's2'],
                ),
              ],
              openFolderIds: isOpen ? const <String>{'f1'} : const <String>{},
              mutedServerIds: const <String>{},
              currentUserId: 'u1',
              navSection: WorkspaceNavSection.dms,
              activeServerId: null,
              activeChannelId: null,
              unreadForServer: (_) => 0,
              unreadForDms: 0,
              favoriteCount: 0,
              isDemo: false,
              onSelectDms: () {},
              onSelectFavorites: () {},
              onSelectDiscover: () {},
              onCreateServer: () {},
              onSelectServer: (_) {},
              onToggleFolder: (_) => setState(() => isOpen = !isOpen),
              onUpdateFolder: (_) async => null,
              onMarkServerRead: (_) {},
              onJumpToUnread: (_) {},
              onInvitePeople: (_) {},
              onToggleMuteServer: (_) {},
              onAddToFolder: (_, {folderId, newFolderName}) {},
              onRemoveFromFolder: (_) {},
              onMoveServer: (
                _, {
                targetServerId,
                targetFolderId,
                required insertAfter,
                required createGroup,
              }) {},
              onResetServerOrder: () {},
              onLeaveServer: (_) async {},
              onMoveFolder: (
                _, {
                targetServerId,
                targetFolderId,
                required insertAfter,
              }) {},
            ),
          ),
        ),
      ),
    );

    final folderRect = tester.getRect(
      find.byKey(const ValueKey<String>('drag-folder:f1')),
    );
    await tester.tapAt(Offset(folderRect.center.dx, folderRect.top + 16));
    await tester.pump();
    expect(isOpen, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
