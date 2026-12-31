import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/features/workspace/widgets/server_lobby_view.dart';
import 'package:piko/features/workspace/workspace_controller.dart';
import 'package:piko/features/workspace/workspace_state.dart';

const _server = YapinServer(id: 's1', name: 'Community', ownerId: 'owner');

class _LobbyController extends WorkspaceController {
  String? selectedChannel;

  @override
  WorkspaceState build() => const WorkspaceState(
    currentUserId: 'member',
    activeServerId: 's1',
    servers: [_server],
    channels: [
      YapinChannel(
        id: 'visible',
        kind: 'text',
        serverId: 's1',
        name: 'Welcome',
      ),
      YapinChannel(
        id: 'private',
        kind: 'text',
        serverId: 's1',
        name: 'Staff only',
        isPrivate: true,
      ),
    ],
  );

  @override
  Future<void> selectChannel(
    String channelId, {
    bool keepFavorites = false,
  }) async {
    selectedChannel = channelId;
  }
}

void main() {
  testWidgets(
    'lobby follows owner order and visibility and opens featured channels',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(700, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final controller = _LobbyController();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            workspaceControllerProvider.overrideWith(() => controller),
            serverLobbyProvider('s1').overrideWith(
              (_) async => {
                'enabled': true,
                'about': 'Read this introduction',
                'featured': ['visible', 'private'],
                'show_staff': true,
                'style': {'tagline': 'Meet our community'},
                'sections': [
                  {'id': 'channels', 'on': true},
                  {'id': 'about', 'on': true},
                  {'id': 'staff', 'on': false},
                ],
              },
            ),
            serverLobbyContentProvider('s1')
                .overrideWith((_) async => const {}),
          ],
          child: MaterialApp(
            theme: PikoTheme.forPreset(PikoThemePreset.oled),
            home: Scaffold(
              body: ServerLobbyView(
                server: _server,
                onOpenLink: (_) {},
                onOpenMember: (_, _) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Meet our community'), findsOneWidget);
      expect(find.text('Who runs it'), findsNothing);
      expect(find.text('Staff only'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Featured channels')).dy,
        lessThan(tester.getTopLeft(find.text('About')).dy),
      );
      await tester.tap(find.text('Welcome'));
      expect(controller.selectedChannel, 'visible');
    },
  );
}
