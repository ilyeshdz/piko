import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/app.dart';
import 'package:piko/core/auth/session_storage.dart';
import 'package:piko/core/repositories/workspace_repository.dart';
import 'package:piko/features/auth/auth_controller.dart';
import 'package:piko/features/workspace/widgets/profile_popover.dart';
import 'package:piko/features/workspace/workspace_controller.dart';

void main() {
  testWidgets(
      'Full Piko desktop flow: titlebar -> nav -> favorites -> popovers -> settings -> sign out',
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

    // Login screen + integrated titlebar
    expect(find.text('Piko'), findsWidgets);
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
    expect(find.text('BOT'), findsWidgets);
    expect(find.text('Kari'), findsWidgets);

    // Navigate to another server (Flutter Builders -> initials "FB")
    await tester.tap(find.text('FB').first);
    await tester.pumpAndSettle();
    expect(find.text('desktop-ui'), findsWidgets);

    // Navigate to Direct Messages
    await tester.tap(find.byIcon(Icons.chat_bubble_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('Direct Messages'), findsOneWidget);

    // Back to Piko HQ ("PH")
    await tester.tap(find.text('PH').first);
    await tester.pumpAndSettle();
    expect(find.text('general'), findsWidgets);

    // Switch channel to general (has unread -> amber unread banner)
    await tester.tap(find.text('general').first);
    await tester.pumpAndSettle();
    expect(find.text('Mark as read'), findsOneWidget);

    // Dismiss unread banner
    await tester.tap(find.text('Mark as read'));
    await tester.pumpAndSettle();
    expect(find.text('Mark as read'), findsNothing);

    // Star channel and view it inside Favorites
    await tester.tap(find.bySemanticsLabel('Add to favorites'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.star_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('Favorites'), findsOneWidget);
    expect(find.text('general'), findsWidgets);

    // Return to Piko HQ general
    await tester.tap(find.text('PH').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('general').first);
    await tester.pumpAndSettle();

    // Search messages inside the active channel
    final searchField = find.widgetWithText(TextField, 'Search messages');
    await tester.enterText(searchField, 'yapper-db');
    await tester.pumpAndSettle();
    expect(find.textContaining('yapper-db', findRichText: true), findsWidgets);

    // Clear search
    await tester.enterText(searchField, '');
    await tester.pumpAndSettle();

    // Send a message
    final composer = find.byType(TextField).last;
    await tester.enterText(composer, 'Hello from Piko widget test!');
    await tester.tap(find.bySemanticsLabel('Send message'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Hello from Piko widget test!', findRichText: true),
      findsOneWidget,
    );

    // Open composer + menu
    await tester.tap(find.bySemanticsLabel('More actions'));
    await tester.pumpAndSettle();
    expect(find.text('Upload file'), findsOneWidget);
    expect(find.text('Send voice message'), findsOneWidget);
    await tester.tapAt(const Offset(500, 300));
    await tester.pumpAndSettle();

    // Click member in right pane -> MemberProfilePopover -> Message opens DM
    await tester.tap(find.text('Piko Status').last);
    await tester.pumpAndSettle();
    expect(find.byType(MemberProfilePopover), findsOneWidget);
    expect(find.text('Message'), findsOneWidget);
    await tester.tap(find.text('Message'));
    await tester.pumpAndSettle();
    expect(find.text('Direct Messages'), findsOneWidget);

    // Open SelfProfilePopover from bottom-left footer bar
    final footerBar = find.ancestor(
      of: find.bySemanticsLabel('User settings'),
      matching: find.byType(Row),
    );
    await tester.tap(
      find.descendant(of: footerBar.first, matching: find.text('Kari')).first,
    );
    await tester.pumpAndSettle();
    expect(find.byType(SelfProfilePopover), findsOneWidget);

    // Change presence status inside SelfProfilePopover
    await tester.tap(find.text('Online'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Do Not Disturb'));
    await tester.pumpAndSettle();

    // Edit profile -> SettingsModal with live Profile preview
    await tester.tap(find.text('Edit profile'));
    await tester.pumpAndSettle();
    expect(find.text('Profile preview'), findsOneWidget);
    expect(find.text('Profile customization'), findsOneWidget);

    // Update display name and save (verify live preview updates)
    final displayNameField = find.widgetWithText(TextField, 'Kari');
    await tester.enterText(displayNameField, 'Kari Dev');
    await tester.pumpAndSettle();
    expect(find.text('Kari Dev'), findsWidgets);

    await tester.ensureVisible(find.text('Save changes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    // Switch to Appearance tab and pick Obsidian
    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();
    expect(find.text('Obsidian'), findsOneWidget);
    await tester.tap(find.text('Obsidian'));
    await tester.pumpAndSettle();

    // Close Settings modal
    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Profile preview'), findsNothing);
    expect(find.text('Kari Dev'), findsWidgets);

    // Sign out via SelfProfilePopover back to LoginScreen
    await tester.tap(
      find.descendant(of: footerBar.first, matching: find.text('Kari Dev')).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Switch account / Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Explore Demo Workspace'), findsOneWidget);
  });
}
