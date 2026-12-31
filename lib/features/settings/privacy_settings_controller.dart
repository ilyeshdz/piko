import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/yapin_privacy_settings.dart';
import '../workspace/workspace_controller.dart';

class PrivacySettingsState {
  const PrivacySettingsState({
    this.settings = const YapinPrivacySettings(),
    this.loading = true,
    this.saving = false,
    this.error,
  });

  final YapinPrivacySettings settings;
  final bool loading;
  final bool saving;
  final String? error;
}

final privacySettingsControllerProvider =
    NotifierProvider<PrivacySettingsController, PrivacySettingsState>(
      PrivacySettingsController.new,
    );

class PrivacySettingsController extends Notifier<PrivacySettingsState> {
  @override
  PrivacySettingsState build() {
    Future<void>.microtask(load);
    return const PrivacySettingsState();
  }

  Future<void> load() async {
    final repository = ref.read(workspaceRepositoryProvider);
    if (repository == null) {
      state = PrivacySettingsState(settings: state.settings, loading: false);
      return;
    }
    state = PrivacySettingsState(settings: state.settings);
    try {
      final settings = await repository.fetchPrivacySettings().timeout(
        const Duration(seconds: 30),
      );
      if (!ref.mounted) return;
      state = PrivacySettingsState(settings: settings, loading: false);
    } catch (error) {
      if (!ref.mounted) return;
      state = PrivacySettingsState(
        loading: false,
        error: 'Could not load privacy settings: $error',
      );
    }
  }

  Future<void> update(YapinPrivacySettings next) async {
    final previous = state.settings;
    final repository = ref.read(workspaceRepositoryProvider);
    if (repository == null || state.saving) return;
    state = PrivacySettingsState(settings: next, loading: false, saving: true);
    try {
      await repository
          .updatePrivacySettings(previous: previous, settings: next)
          .timeout(const Duration(seconds: 30));
      if (!ref.mounted) return;
      state = PrivacySettingsState(settings: next, loading: false);
    } catch (error) {
      if (!ref.mounted) return;
      state = PrivacySettingsState(
        settings: previous,
        loading: false,
        error: 'Could not save privacy settings: $error',
      );
    }
  }
}
