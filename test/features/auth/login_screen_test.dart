import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/app/app.dart';
import 'package:piko/core/auth/session_models.dart';
import 'package:piko/core/auth/session_storage.dart';
import 'package:piko/core/cache/piko_cache_store.dart';
import 'package:piko/core/platform/native_browser_bridge.dart';
import 'package:piko/core/repositories/workspace_repository.dart';
import 'package:piko/features/auth/auth_controller.dart';
import 'package:piko/features/workspace/widgets/workspace_shell.dart';
import 'package:piko/features/workspace/workspace_controller.dart';
import 'package:piko/ui/piko_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _jwt(String sub, {int exp = 2000000000}) {
  final h = base64Url.encode(utf8.encode('{"alg":"HS256"}'));
  final p = base64Url.encode(
    utf8.encode(jsonEncode(<String, dynamic>{'sub': sub, 'exp': exp})),
  );
  return '$h.$p.sig';
}

class _ControlledBrowserBridge extends NativeBrowserBridge {
  Completer<YapinSession?>? pending;

  @override
  Future<YapinSession?> signInWithAuthWindow({
    String url = 'https://www.yapin.gg/?auth=in',
    String title = "Sign in to Yapin' — Piko",
    DateTime Function()? clock,
  }) {
    final completer = Completer<YapinSession?>();
    pending = completer;
    return completer.future;
  }

  @override
  Future<void> closeAuthWindow() async {
    final completer = pending;
    if (completer != null && !completer.isCompleted) {
      completer.complete(null);
    }
  }
}

void main() {
  testWidgets(
    'LoginScreen stays simple, supports cancel, and enters WorkspaceShell on login',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      SharedPreferences.setMockInitialValues(<String, Object>{
        'piko.alpha_notice.dismissed.v1': true,
      });

      final bridge = _ControlledBrowserBridge();
      final demoRepo = DemoWorkspaceRepository(simulateReplies: false);
      final container = ProviderContainer(
        overrides: [
          sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
          pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
          nativeBrowserBridgeProvider.overrideWithValue(bridge),
          workspaceRepositoryProvider.overrideWith((ref) {
            final auth = ref.watch(authControllerProvider);
            if (auth.status == AuthStatus.authenticated) {
              return demoRepo;
            }
            return null;
          }),
        ],
      );
      addTearDown(() {
        container.dispose();
        demoRepo.dispose();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const PikoApp()),
      );
      await tester.pumpAndSettle();

      // Simple idle login UI
      expect(find.byType(PikoLogo), findsOneWidget);
      expect(find.text("Sign in to Yapin'"), findsNWidgets(2));
      expect(
        find.text('Sign in with email, username, or Google.'),
        findsOneWidget,
      );
      expect(find.text('Cancel'), findsNothing);

      // Start WebView sign-in -> busy state with Cancel button
      await tester.tap(find.text("Sign in to Yapin'").last);
      await tester.pump();

      expect(find.text('Waiting for sign-in…'), findsOneWidget);
      expect(
        find.text("Complete sign-in in the Yapin' window."),
        findsOneWidget,
      );
      expect(find.text('Cancel'), findsOneWidget);

      // Cancel returns cleanly to idle with no error
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text("Sign in to Yapin'"), findsNWidgets(2));
      expect(find.text('Cancel'), findsNothing);
      expect(container.read(authControllerProvider).errorMessage, isNull);

      // Start again and resolve a valid session -> transitions into WorkspaceShell
      await tester.tap(find.text("Sign in to Yapin'").last);
      await tester.pump();

      final session = YapinSession(
        accessToken: _jwt('u-login'),
        refreshToken: 'ref-login',
        expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        user: const YapinUser(id: 'u-login', email: 'login@yapin.gg'),
      );
      bridge.pending!.complete(session);
      await tester.pumpAndSettle();

      expect(find.byType(WorkspaceShell), findsOneWidget);
      expect(find.text('Piko HQ'), findsWidgets);
    },
  );
}
