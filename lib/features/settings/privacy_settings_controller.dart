import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/yapin_privacy_settings.dart';
import '../../core/repositories/workspace_repository.dart';
import '../workspace/workspace_controller.dart';

class PrivacySettingsState {
  const PrivacySettingsState({
    this.settings = const YapinPrivacySettings(),
    this.loading = true,
    this.error,
  });

  final YapinPrivacySettings settings;
  final bool loading;
  final String? error;
}

final privacySettingsControllerProvider =
    NotifierProvider<PrivacySettingsController, PrivacySettingsState>(
      PrivacySettingsController.new,
    );

class PrivacySettingsController extends Notifier<PrivacySettingsState> {
  YapinPrivacySettings? _persistedSettings;
  Future<void> _saveQueue = Future<void>.value();
  int _saveGeneration = 0;

  @override
  PrivacySettingsState build() {
    final generation = _saveGeneration;
    Future<void>.microtask(
      () => load(ref.read(workspaceRepositoryProvider), generation),
    );
    return const PrivacySettingsState();
  }

  Future<void> load(WorkspaceRepository? repository, int generation) async {
    if (repository == null) {
      state = PrivacySettingsState(settings: state.settings, loading: false);
      return;
    }
    state = PrivacySettingsState(settings: state.settings);
    try {
      final settings = await repository.fetchPrivacySettings().timeout(
        const Duration(seconds: 30),
      );
      if (!ref.mounted || generation != _saveGeneration) return;
      _persistedSettings = settings;
      state = PrivacySettingsState(settings: settings, loading: false);
    } catch (error) {
      if (!ref.mounted || generation != _saveGeneration) return;
      state = PrivacySettingsState(
        loading: false,
        error: 'Could not load privacy settings: $error',
      );
    }
  }

  Future<void> update(YapinPrivacySettings next) async {
    final previous = state.settings;
    final repository = ref.read(workspaceRepositoryProvider);
    if (repository == null) return;

    // Apply the control immediately. Persistence happens in the background so
    // interaction never replaces the settings with a loading state.
    state = PrivacySettingsState(settings: next, loading: false);
    final generation = ++_saveGeneration;
    final save = _saveQueue.then((_) async {
      if (!ref.mounted) return;
      final persisted = _persistedSettings ?? previous;
      final target = state.settings;
      try {
        await repository
            .updatePrivacySettings(previous: persisted, settings: target)
            .timeout(const Duration(seconds: 30));
        if (!ref.mounted) return;
        _persistedSettings = target;
      } catch (error) {
        if (!ref.mounted || generation != _saveGeneration) return;
        state = PrivacySettingsState(
          settings: _persistedSettings ?? previous,
          loading: false,
          error: 'Could not save privacy settings: $error',
        );
      }
    });
    _saveQueue = save;
    await save;
  }
}
