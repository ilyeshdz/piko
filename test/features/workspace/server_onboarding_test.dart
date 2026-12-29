import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/core/models/server_onboarding.dart';
import 'package:piko/features/workspace/widgets/server_settings_dialog.dart';
import 'package:piko/features/workspace/workspace_controller.dart';
import 'package:piko/features/workspace/workspace_state.dart';
import 'package:piko/ui/piko_ui.dart';

const server = YapinServer(id: 's1', name: 'Test', ownerId: 'owner');

class OnboardingController extends WorkspaceController {
  YapinOnboardingConfig stored = const YapinOnboardingConfig();
  bool failSave = false;
  @override
  WorkspaceState build() => const WorkspaceState(
    isDemo: true,
    currentUserId: 'owner',
    servers: [server],
    rolesByServer: {
      's1': [YapinRole(id: 'r1', serverId: 's1', name: 'Member', position: 1)],
    },
    channels: [
      YapinChannel(id: 'c1', serverId: 's1', kind: 'text', name: 'welcome'),
    ],
  );
  @override
  Future<YapinOnboardingConfig> fetchServerOnboarding(String id) async =>
      stored;
  @override
  Future<void> saveServerOnboarding(
    String id,
    YapinOnboardingConfig config,
  ) async {
    if (failSave) throw StateError('offline');
    if (config.questions.any(
      (q) =>
          q.title.trim().isEmpty ||
          q.answers.any((a) => a.label.trim().isEmpty),
    )) {
      throw const FormatException('Fill in questions and answers');
    }
    stored = config;
  }
}

void main() {
  testWidgets('onboarding edits, validates, previews and saves', (
    tester,
  ) async {
    final controller = OnboardingController();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceControllerProvider.overrideWith(() => controller)],
        child: MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: const Scaffold(
            body: ServerSettingsDialog(
              server: server,
              initialTab: ServerSettingsTab.onboarding,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No questions yet.'), findsOneWidget);
    await tester.ensureVisible(find.text('Add question'));
    await tester.tap(find.text('Add question'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Fill in questions and answers'),
      findsOneWidget,
    );
    final question = find.byWidgetPredicate(
      (w) => w is PikoInput && w.label == 'Question 1',
    );
    final answer = find.byWidgetPredicate(
      (w) => w is PikoInput && w.label == 'Answer 1',
    );
    await tester.ensureVisible(question);
    await tester.enterText(question, 'What do you like?');
    await tester.ensureVisible(answer);
    await tester.enterText(answer, 'Games');
    await tester.ensureVisible(find.text('Add role'));
    await tester.tap(find.text('Add role'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Member'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Preview'));
    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    expect(find.text('Onboarding preview'), findsOneWidget);
    expect(find.textContaining('Games'), findsWidgets);
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    controller.failSave = true;
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('offline'), findsOneWidget);
    expect(controller.stored.questions, isEmpty);
    controller.failSave = false;
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(controller.stored.questions.single.answers.single.roleIds, ['r1']);
    expect(controller.stored.questions.single.title, 'What do you like?');
    expect(controller.stored.questions.single.answers.single.label, 'Games');
    expect(find.text('Onboarding saved.'), findsOneWidget);
  });

  testWidgets('switching pages asks before discarding onboarding edits', (
    tester,
  ) async {
    final controller = OnboardingController();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceControllerProvider.overrideWith(() => controller)],
        child: MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: const Scaffold(
            body: ServerSettingsDialog(
              server: server,
              initialTab: ServerSettingsTab.onboarding,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add question'));
    await tester.tap(find.text('Add question'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Overview'));
    await tester.pumpAndSettle();
    expect(find.text('Discard unsaved changes?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Question 1'), findsOneWidget);
    await tester.tap(find.text('Overview'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Server name'), findsOneWidget);
  });

  testWidgets('closing the settings route protects onboarding drafts', (
    tester,
  ) async {
    final controller = OnboardingController();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceControllerProvider.overrideWith(() => controller)],
        child: MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: Scaffold(
            body: Builder(
              builder: (context) => PikoButton(
                label: 'Open settings',
                onPressed: () => ServerSettingsDialog.show(
                  context: context,
                  server: server,
                  initialTab: ServerSettingsTab.onboarding,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add question'));
    await tester.tap(find.text('Add question'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard unsaved changes?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Question 1'), findsOneWidget);
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Question 1'), findsNothing);
    expect(find.text('Open settings'), findsOneWidget);
  });

  test('onboarding rejects privileged, automatic and overridden roles', () {
    const basic = YapinRole(
      id: 'ok',
      serverId: 's1',
      name: 'Member',
      position: 1,
    );
    const privileged = YapinRole(
      id: 'mod',
      serverId: 's1',
      name: 'Mod',
      perms: {'ban_members': true},
    );
    const automatic = YapinRole(
      id: 'auto',
      serverId: 's1',
      name: 'Auto',
      auto: true,
    );
    const overrideRole = YapinRole(
      id: 'override',
      serverId: 's1',
      name: 'Override',
    );
    const state = WorkspaceState(
      currentUserId: 'owner',
      servers: [server],
      channelOverridesByServer: {
        's1': [
          YapinChannelOverride(
            id: 'o',
            serverId: 's1',
            roleId: 'override',
            allow: {'manage_messages'},
          ),
        ],
      },
    );
    expect(state.canAssignOnboardingRole('s1', basic), isTrue);
    expect(state.canAssignOnboardingRole('s1', privileged), isFalse);
    expect(state.canAssignOnboardingRole('s1', automatic), isFalse);
    expect(state.canAssignOnboardingRole('s1', overrideRole), isFalse);
  });
}
