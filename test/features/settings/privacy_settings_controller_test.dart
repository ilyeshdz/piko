import 'dart:async';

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
  Completer<void>? saveCompleter;

  @override
  Future<YapinPrivacySettings> fetchPrivacySettings() async => settings;

  @override
  Future<void> updatePrivacySettings({
    required YapinPrivacySettings previous,
    required YapinPrivacySettings settings,
  }) async {
    previousSave = previous;
    nextSave = settings;
    await saveCompleter?.future;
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
      final subscription = container.listen(
        privacySettingsControllerProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(subscription.close);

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
      expect(
        container.read(privacySettingsControllerProvider).loading,
        isFalse,
      );
    },
  );

  test(
    'changes apply immediately and remain interactive while saves run',
    () async {
      final repository = _PrivacyRepository()
        ..saveCompleter = Completer<void>();
      final container = ProviderContainer(
        overrides: [workspaceRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        privacySettingsControllerProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(subscription.close);

      await Future<void>.delayed(Duration.zero);
      final controller = container.read(
        privacySettingsControllerProvider.notifier,
      );
      final firstSave = controller.update(
        repository.settings.copyWith(readReceiptsEnabled: false),
      );
      expect(
        container
            .read(privacySettingsControllerProvider)
            .settings
            .readReceiptsEnabled,
        isFalse,
      );
      expect(
        container.read(privacySettingsControllerProvider).loading,
        isFalse,
      );
      final secondSave = controller.update(
        container
            .read(privacySettingsControllerProvider)
            .settings
            .copyWith(whoCanComment: YapinWhoCanComment.friends),
      );
      expect(
        container
            .read(privacySettingsControllerProvider)
            .settings
            .whoCanComment,
        YapinWhoCanComment.friends,
      );
      expect(
        container.read(privacySettingsControllerProvider).loading,
        isFalse,
      );

      repository.saveCompleter!.complete();
      await Future.wait<void>(<Future<void>>[firstSave, secondSave]);
      final savedState = container.read(privacySettingsControllerProvider);
      expect(savedState.loading, isFalse);
      expect(savedState.settings.readReceiptsEnabled, isFalse);
      expect(savedState.settings.whoCanComment, YapinWhoCanComment.friends);
    },
  );

  test('rolls back optimistic privacy state when a save fails', () async {
    final repository = _PrivacyRepository()..failSave = true;
    final container = ProviderContainer(
      overrides: [workspaceRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(
      privacySettingsControllerProvider,
      (_, _) {},
      fireImmediately: true,
    );
    addTearDown(subscription.close);

    final controller = container.read(
      privacySettingsControllerProvider.notifier,
    );
    await Future<void>.delayed(Duration.zero);
    await controller.update(
      repository.settings.copyWith(readReceiptsEnabled: false),
    );

    final state = container.read(privacySettingsControllerProvider);
    expect(state.settings.readReceiptsEnabled, isTrue);
    expect(state.loading, isFalse);
    expect(state.error, contains('Could not save privacy settings'));
  });
}
