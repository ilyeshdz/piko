import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/features/workspace/widgets/server_nickname_dialog.dart';
import 'package:piko/features/workspace/workspace_controller.dart';
import 'package:piko/features/workspace/workspace_state.dart';
import 'package:piko/ui/piko_ui.dart';

const server = YapinServer(id: 's1', name: 'Test', ownerId: 'owner');

class NicknameController extends WorkspaceController {
  String? saved;
  bool fail = true;
  @override
  WorkspaceState build() => const WorkspaceState(
    currentUserId: 'owner',
    servers: [server],
    memberNicknames: {
      's1': {'owner': 'Old'},
    },
  );
  @override
  Future<String?> setMemberNickname(
    String serverId,
    String userId,
    String nickname,
  ) async {
    saved = nickname;
    return fail ? 'Could not save' : null;
  }
}

void main() {
  testWidgets(
    'nickname errors are visible and successful retry closes the dialog',
    (tester) async {
      final controller = NicknameController();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            workspaceControllerProvider.overrideWith(() => controller),
          ],
          child: MaterialApp(
            theme: PikoTheme.forPreset(PikoThemePreset.oled),
            home: Scaffold(
              body: Builder(
                builder: (context) => PikoButton(
                  label: 'Open',
                  onPressed: () => ServerNicknameDialog.show(context, server),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Old'), findsOneWidget);
      await tester.enterText(find.byType(PikoInput), ' New ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(controller.saved, 'New');
      expect(find.text('Could not save'), findsOneWidget);
      controller.fail = false;
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Change nickname'), findsNothing);
    },
  );
}
