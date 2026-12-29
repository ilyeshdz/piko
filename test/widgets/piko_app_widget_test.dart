import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/app.dart';
import 'package:piko/core/auth/session_storage.dart';
import 'package:piko/core/repositories/workspace_repository.dart';
import 'package:piko/features/auth/auth_controller.dart';
import 'package:piko/features/workspace/workspace_controller.dart';

void main() {
  testWidgets('Full Piko desktop flow: login -> demo -> switch channel -> send -> sign out', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final container = ProviderContainer(
      overrides: [
        sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
        workspaceRepositoryProvider.overrideWith((ref) {
          final auth = ref.watch(authControllerProvider);
          if (auth.status == AuthStatus.demo) {
            final repo = DemoWorkspaceRepository(simulateReplies: false);
            ref.onDispose(repo.dispose);
            return repo;
          }
          return null;
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const PikoApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Login screen assertions
    expect(find.text('Piko'), findsOneWidget);
    expect(find.text("Sign in with Yapin' (Browser Window)"), findsOneWidget);
    expect(find.text('Explore Demo Workspace'), findsOneWidget);

    // Expand direct login / import section
    await tester.tap(find.text('Direct Login / Import Session'));
    await tester.pumpAndSettle();
    expect(find.text('Credentials'), findsOneWidget);
    expect(find.text('Import Session'), findsOneWidget);

    // Enter Demo Workspace
    await tester.tap(find.text('Explore Demo Workspace'));
    await tester.pumpAndSettle();

    expect(find.text('Piko HQ'), findsOneWidget);
    expect(find.text('DEMO'), findsOneWidget);
    expect(find.text('welcome'), findsWidgets);

    // Switch channel to general
    await tester.tap(find.text('general').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Welcome to Piko!'), findsWidgets);

    // Send a message
    final composer = find.byType(TextField).last;
    await tester.enterText(composer, 'Hello from widget test!');
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();
    expect(find.text('Hello from widget test!'), findsOneWidget);

    // Toggle member list pane off and back on
    expect(find.textContaining('ONLINE —'), findsOneWidget);
    await tester.tap(find.byTooltip('Hide members'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ONLINE —'), findsNothing);

    // Toggle theme mode
    await tester.tap(find.byTooltip('Light theme'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Dark theme'), findsOneWidget);

    // Sign out back to LoginScreen
    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Explore Demo Workspace'), findsOneWidget);
  });
}
