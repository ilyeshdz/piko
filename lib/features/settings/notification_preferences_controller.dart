import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/yapin_notification_preferences.dart';
import '../../core/repositories/workspace_repository.dart';
import '../workspace/workspace_controller.dart';

class NotificationPreferencesState {
  const NotificationPreferencesState({
    this.preferences = const YapinNotificationPreferences(),
    this.loading = true,
    this.error,
  });

  final YapinNotificationPreferences preferences;
  final bool loading;
  final String? error;
}

final notificationPreferencesControllerProvider =
    NotifierProvider<
      NotificationPreferencesController,
      NotificationPreferencesState
    >(NotificationPreferencesController.new);

class NotificationPreferencesController
    extends Notifier<NotificationPreferencesState> {
  YapinNotificationPreferences? _persisted;
  Future<void> _saveQueue = Future<void>.value();
  int _generation = 0;

  @override
  NotificationPreferencesState build() {
    final generation = _generation;
    Future<void>.microtask(
      () => _load(ref.read(workspaceRepositoryProvider), generation),
    );
    return const NotificationPreferencesState();
  }

  Future<void> _load(WorkspaceRepository? repository, int generation) async {
    if (repository == null) {
      state = NotificationPreferencesState(
        preferences: state.preferences,
        loading: false,
      );
      return;
    }
    try {
      final preferences = await repository
          .fetchNotificationPreferences()
          .timeout(const Duration(seconds: 30));
      if (!ref.mounted || generation != _generation) return;
      _persisted = preferences;
      state = NotificationPreferencesState(
        preferences: preferences,
        loading: false,
      );
    } catch (error) {
      if (!ref.mounted || generation != _generation) return;
      state = NotificationPreferencesState(
        loading: false,
        error: 'Could not load notification preferences: $error',
      );
    }
  }

  Future<void> update(YapinNotificationPreferences next) async {
    final repository = ref.read(workspaceRepositoryProvider);
    if (repository == null) return;
    final previous = state.preferences;
    state = NotificationPreferencesState(preferences: next, loading: false);
    final generation = ++_generation;
    final save = _saveQueue.then((_) async {
      if (!ref.mounted) return;
      final target = state.preferences;
      try {
        await repository
            .updateNotificationPreferences(preferences: target)
            .timeout(const Duration(seconds: 30));
        if (!ref.mounted) return;
        _persisted = target;
      } catch (error) {
        if (!ref.mounted || generation != _generation) return;
        state = NotificationPreferencesState(
          preferences: _persisted ?? previous,
          loading: false,
          error: 'Could not save notification preferences: $error',
        );
      }
    });
    _saveQueue = save;
    await save;
  }
}
