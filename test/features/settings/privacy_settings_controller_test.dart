import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/models/yapin_privacy_settings.dart';
import 'package:piko/core/repositories/workspace_repository.dart';
import 'package:piko/features/settings/privacy_settings_controller.dart';
import 'package:piko/features/workspace/workspace_controller.dart';

class _PrivacyRepository implements WorkspaceRepository {
  YapinPrivacySettings settings = const YapinPrivacySettings();
  YapinPrivacySettings? previousSave;
  YapinPrivacySettings? nextSave;
  bool failSave = false;

  @override
  Future<YapinPrivacySettings> fetchPrivacySettings() async => settings;

  @override
  Future<void> updatePrivacySettings({
    required YapinPrivacySettings previous,
    required YapinPrivacySettings settings,
  }) async {
    previousSave = previous;
    nextSave = settings;
    if (failSave) throw StateError('save failed');
    this.settings = settings;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'loads and saves only the requested privacy state through repository',
    () async {
      final repository = _PrivacyRepository();
      final container = ProviderContainer(
        overrides: [workspaceRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);

      final controller = container.read(
        privacySettingsControllerProvider.notifier,
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(privacySettingsControllerProvider).loading,
        isFalse,
      );

      final next = repository.settings.copyWith(readReceiptsEnabled: false);
      await controller.update(next);
      expect(repository.previousSave?.readReceiptsEnabled, isTrue);
      expect(repository.nextSave?.readReceiptsEnabled, isFalse);
      expect(
        container
            .read(privacySettingsControllerProvider)
            .settings
            .readReceiptsEnabled,
        isFalse,
      );
    },
  );

  test('rolls back optimistic privacy state when a save fails', () async {
    final repository = _PrivacyRepository()..failSave = true;
    final container = ProviderContainer(
      overrides: [workspaceRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);

    final controller = container.read(
      privacySettingsControllerProvider.notifier,
    );
    await Future<void>.delayed(Duration.zero);
    await controller.update(
      repository.settings.copyWith(readReceiptsEnabled: false),
    );

    final state = container.read(privacySettingsControllerProvider);
    expect(state.settings.readReceiptsEnabled, isTrue);
    expect(state.error, contains('Could not save privacy settings'));
    expect(state.saving, isFalse);
  });
}
