import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/profile.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/features/workspace/widgets/member_list_pane.dart';
import 'package:piko/features/workspace/workspace_state.dart';

void main() {
  testWidgets(
    'MemberListPane ignores unrelated presence changes and reacts to active members',
    (tester) async {
      const server = YapinServer(id: 's1', name: 'Guild', ownerId: 'u1');
      const members = <String>['u1', 'u2'];
      const profiles = <String, YapinProfile>{
        'u1': YapinProfile(id: 'u1', username: 'alice', displayName: 'Alice'),
        'u2': YapinProfile(id: 'u2', username: 'bob', displayName: 'Bob'),
      };

      Widget buildPane(Map<String, String> presence) => MaterialApp(
        theme: PikoTheme.forPreset(PikoThemePreset.oled),
        home: Scaffold(
          body: MemberListPane(
            state: WorkspaceState(
              currentUserId: 'u1',
              activeServerId: 's1',
              servers: const <YapinServer>[server],
              membersByServer: const <String, List<String>>{'s1': members},
              profiles: profiles,
              presenceByUser: presence,
            ),
            onMemberTap: (_, _) {},
          ),
        ),
      );

      await tester.pumpWidget(
        buildPane(const <String, String>{'u1': 'online', 'u2': 'off'}),
      );
      expect(find.text('Online—1'), findsOneWidget);
      expect(find.text('Offline—1'), findsOneWidget);

      // Presence change for a user outside server s1 keeps headers unchanged.
      await tester.pumpWidget(
        buildPane(
          const <String, String>{
            'u1': 'online',
            'u2': 'off',
            'outsider': 'online',
          },
        ),
      );
      expect(find.text('Online—1'), findsOneWidget);
      expect(find.text('Offline—1'), findsOneWidget);

      // Presence change for an active member updates grouping immediately.
      await tester.pumpWidget(
        buildPane(
          const <String, String>{
            'u1': 'online',
            'u2': 'online',
            'outsider': 'online',
          },
        ),
      );
      expect(find.text('Online—2'), findsOneWidget);
      expect(find.text('Offline—1'), findsNothing);
    },
  );
}
