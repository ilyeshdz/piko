import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/app.dart';
import 'package:piko/core/auth/session_storage.dart';
import 'package:piko/core/repositories/workspace_repository.dart';
import 'package:piko/features/auth/auth_controller.dart';
import 'package:piko/features/workspace/workspace_controller.dart';

void main() {
  testWidgets(
      'Full Piko desktop flow: login -> demo -> banner -> search -> send -> sign out',
      (tester) async {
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
    expect(find.text("Sign in with Yapin'"), findsOneWidget);
    expect(find.text('Explore Demo Workspace'), findsOneWidget);

    // Expand other sign-in options
    await tester.tap(find.text('Other Sign-In Options'));
    await tester.pumpAndSettle();
    expect(find.text('Open yapin.gg in Default Browser'), findsOneWidget);
    expect(find.text('Credentials'), findsOneWidget);

    // Enter Demo Workspace
    await tester.tap(find.text('Explore Demo Workspace'));
    await tester.pumpAndSettle();

    expect(find.text('Piko HQ'), findsWidgets);
    expect(find.text('DEMO'), findsOneWidget);
    expect(find.text('welcome'), findsWidgets);
    expect(find.textContaining('Piko Staff—'), findsOneWidget);

    // Switch channel to general (has 3 unread -> triggers amber unread banner)
    await tester.tap(find.text('general').first);
    await tester.pumpAndSettle();
    expect(find.text('3 new messages'), findsOneWidget);
    expect(find.text('Mark as read'), findsOneWidget);

    // Dismiss unread banner
    await tester.tap(find.text('Mark as read'));
    await tester.pumpAndSettle();
    expect(find.text('3 new messages'), findsNothing);

    // Search messages inside the active channel
    final searchField = find.widgetWithText(TextField, 'Search messages');
    await tester.enterText(searchField, 'yapper-db');
    await tester.pumpAndSettle();
    expect(find.textContaining('Verified against', findRichText: true), findsOneWidget);

    // Clear search
    await tester.enterText(searchField, '');
    await tester.pumpAndSettle();

    // Send a message
    final composer = find.byType(TextField).last;
    await tester.enterText(composer, 'Hello from Piko widget test!');
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Hello from Piko widget test!', findRichText: true),
      findsOneWidget,
    );

    // Toggle member list pane off
    expect(find.textContaining('Piko Staff—'), findsOneWidget);
    await tester.tap(find.byTooltip('Hide members'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Piko Staff—'), findsNothing);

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
