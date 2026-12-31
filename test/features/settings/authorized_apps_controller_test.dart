import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/models/yapin_authorized_app.dart';
import 'package:piko/core/repositories/workspace_repository.dart';
import 'package:piko/features/settings/authorized_apps_controller.dart';
import 'package:piko/features/workspace/workspace_controller.dart';

class _AuthorizedAppsRepository implements WorkspaceRepository {
  final YapinAuthorizedApp app = YapinAuthorizedApp(
    appId: 'app-1',
    name: 'Sample app',
    ownerUsername: 'owner',
    scopes: const <String>['profile'],
    firstAt: DateTime.utc(2026),
    lastAt: DateTime.utc(2026),
  );
  final Completer<void> revokeGate = Completer<void>();

  @override
  Future<List<YapinAuthorizedApp>> fetchAuthorizedApps() async =>
      <YapinAuthorizedApp>[app];

  @override
  Future<void> revokeAuthorizedApp(String appId) async => revokeGate.future;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'revocation removes an app immediately without showing a loading state',
    () async {
      final repository = _AuthorizedAppsRepository();
      final container = ProviderContainer(
        overrides: [workspaceRepositoryProvider.overrideWithValue(repository)],
      );
      final subscription = container.listen(
        authorizedAppsControllerProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(subscription.close);
      addTearDown(container.dispose);

      await Future<void>.delayed(Duration.zero);
      final pending = container
          .read(authorizedAppsControllerProvider.notifier)
          .revoke(repository.app);
      final optimistic = container.read(authorizedAppsControllerProvider);
      expect(optimistic.loading, isFalse);
      expect(optimistic.apps, isEmpty);

      repository.revokeGate.complete();
      await pending;
      expect(container.read(authorizedAppsControllerProvider).loading, isFalse);
    },
  );
}
