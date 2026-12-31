import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/models/yapin_notification_preferences.dart';
import 'package:piko/core/repositories/workspace_repository.dart';
import 'package:piko/features/settings/notification_preferences_controller.dart';
import 'package:piko/features/workspace/workspace_controller.dart';

class _NotificationRepository implements WorkspaceRepository {
  YapinNotificationPreferences preferences =
      const YapinNotificationPreferences();
  final Completer<void> saveGate = Completer<void>();
  YapinNotificationPreferences? lastSaved;

  @override
  Future<YapinNotificationPreferences> fetchNotificationPreferences() async =>
      preferences;

  @override
  Future<void> updateNotificationPreferences({
    required YapinNotificationPreferences preferences,
  }) async {
    lastSaved = preferences;
    await saveGate.future;
    this.preferences = preferences;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'quiet hour changes are optimistic and keep controls out of loading',
    () async {
      final repository = _NotificationRepository();
      final container = ProviderContainer(
        overrides: [workspaceRepositoryProvider.overrideWithValue(repository)],
      );
      final subscription = container.listen(
        notificationPreferencesControllerProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(subscription.close);
      addTearDown(container.dispose);

      await Future<void>.delayed(Duration.zero);
      final pending = container
          .read(notificationPreferencesControllerProvider.notifier)
          .update(
            repository.preferences.copyWith(
              quietHoursEnabled: true,
              friendsCanReach: true,
            ),
          );
      final optimistic = container.read(
        notificationPreferencesControllerProvider,
      );
      expect(optimistic.loading, isFalse);
      expect(optimistic.preferences.quietHoursEnabled, isTrue);
      expect(optimistic.preferences.friendsCanReach, isTrue);

      repository.saveGate.complete();
      await pending;
      expect(repository.lastSaved?.quietHoursEnabled, isTrue);
    },
  );
}
