import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/update/build_info.dart';
import 'package:piko/core/update/update_models.dart';
import 'package:piko/features/settings/settings_controller.dart';
import 'package:piko/features/settings/settings_modal.dart';
import 'package:piko/features/updates/update_controller.dart';
import 'package:piko/features/updates/update_widgets.dart';
import 'package:piko/features/workspace/workspace_controller.dart';
import 'package:piko/core/cache/piko_cache_store.dart';
import 'package:piko/core/repositories/workspace_repository.dart';
import 'package:piko/features/auth/auth_controller.dart';
import 'package:piko/core/auth/session_storage.dart';
import 'package:piko/ui/piko_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PresetUpdateController extends UpdateController {
  _PresetUpdateController(this.initial);

  final UpdateState initial;

  @override
  UpdateState build() => initial;
}

Widget _wrap(Widget child, UpdateState state, {Key? scopeKey}) {
  return ProviderScope(
    key: scopeKey,
    overrides: [
      updateControllerProvider.overrideWith(
        () => _PresetUpdateController(state),
      ),
    ],
    child: MaterialApp(
      theme: PikoTheme.forPreset(PikoThemePreset.oled),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  const currentBuild = PikoBuildInfo(
    channel: 'alpha',
    version: '0.1.0-alpha.5',
    buildNumber: 5,
    releaseTag: 'alpha-5',
    commitSha: '1111111',
    isDebug: false,
  );
  const release6 = PikoUpdateRelease(
    channel: 'alpha',
    tag: 'alpha-6',
    version: '0.1.0-alpha.6',
    buildNumber: 6,
    commitSha: 'abcdef123456',
    releaseUrl: 'https://github.com/ilyeshdz/piko/releases/tag/alpha-6',
    changes: <String>['Added auto-updater', 'Refreshed README'],
    platforms: <String, PikoUpdateAsset>{
      'macos': PikoUpdateAsset(
        fileName: 'piko-macos.zip',
        downloadUrl: 'https://github.com/ilyeshdz/piko/releases/download/alpha-6/piko-macos.zip',
        sha256:
            'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      ),
    },
  );

  testWidgets(
    'titlebar action and bar stay hidden when no update is available',
    (tester) async {
      const idleState = UpdateState(
        currentBuild: currentBuild,
        platform: PikoUpdatePlatform.macos,
        phase: UpdatePhase.upToDate,
      );
      await tester.pumpWidget(
        _wrap(
          const Column(
            children: <Widget>[PikoUpdateTitlebarAction(), PikoUpdateBar()],
          ),
          idleState,
        ),
      );
      expect(find.byIcon(LucideIcons.download), findsNothing);
      expect(find.text('Restart & update'), findsNothing);
    },
  );

  testWidgets('renders downloading and ready-to-install banner states', (
    tester,
  ) async {
    const downloading = UpdateState(
      currentBuild: currentBuild,
      platform: PikoUpdatePlatform.macos,
      phase: UpdatePhase.downloading,
      eligibility: UpdateInstallEligibility.supported,
      latestRelease: release6,
      downloadProgress: 0.45,
    );
    await tester.pumpWidget(_wrap(const PikoUpdateBar(), downloading));
    expect(find.text('Updating Piko to Alpha · build 6… 45%'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);

    const ready = UpdateState(
      currentBuild: currentBuild,
      platform: PikoUpdatePlatform.macos,
      phase: UpdatePhase.readyToInstall,
      eligibility: UpdateInstallEligibility.supported,
      latestRelease: release6,
    );
    await tester.pumpWidget(
      _wrap(
        const PikoUpdateBar(),
        ready,
        scopeKey: const ValueKey<String>('ready-scope'),
      ),
    );
    expect(
      find.text('Piko Alpha · build 6 is ready to install.'),
      findsOneWidget,
    );
    expect(find.text('Restart & update'), findsOneWidget);
    expect(find.text("What's new"), findsOneWidget);
  });

  testWidgets('renders UpdateDetailsDialog and WhatsNewDialog cleanly', (
    tester,
  ) async {
    const available = UpdateState(
      currentBuild: currentBuild,
      platform: PikoUpdatePlatform.macos,
      phase: UpdatePhase.available,
      eligibility: UpdateInstallEligibility.translocated,
      latestRelease: release6,
    );
    await tester.pumpWidget(_wrap(const UpdateDetailsDialog(), available));
    expect(find.text('Piko Alpha · build 6'), findsOneWidget);
    expect(find.text('ALPHA'), findsOneWidget);
    expect(find.text('Added auto-updater'), findsOneWidget);
    expect(find.text('Open download'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        const WhatsNewDialog(release: release6),
        available,
        scopeKey: const ValueKey<String>('whats-new-scope'),
      ),
    );
    expect(find.text("What's new in Alpha · build 6"), findsOneWidget);
    expect(find.text('UPDATED'), findsOneWidget);
    expect(find.text('Refreshed README'), findsOneWidget);
    expect(find.text('Got it'), findsOneWidget);
  });

  testWidgets(
    'SettingsModal Updates tab displays version and toggles auto-update',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues(<String, Object>{});

      const state = UpdateState(
        currentBuild: currentBuild,
        platform: PikoUpdatePlatform.macos,
        phase: UpdatePhase.upToDate,
        eligibility: UpdateInstallEligibility.supported,
      );
      final demoRepo = DemoWorkspaceRepository(simulateReplies: false);
      final container = ProviderContainer(
        overrides: [
          sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
          pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
          workspaceRepositoryProvider.overrideWithValue(demoRepo),
          updateControllerProvider.overrideWith(
            () => _PresetUpdateController(state),
          ),
        ],
      );
      addTearDown(() {
        container.dispose();
        demoRepo.dispose();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: PikoTheme.forPreset(PikoThemePreset.oled),
            home: const Scaffold(
              body: SettingsModal(initialTab: SettingsTab.updates),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Alpha · build 5'), findsOneWidget);
      expect(find.text('0.1.0-alpha.5 (1111111)'), findsOneWidget);
      expect(find.text('Check for updates'), findsOneWidget);
      expect(find.text('Automatic updates on launch'), findsOneWidget);

      expect(
        container.read(settingsControllerProvider).autoUpdateOnLaunch,
        isTrue,
      );
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(
            PikoSettingTile,
            'Automatic updates on launch',
          ),
          matching: find.byType(PikoSwitch),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(settingsControllerProvider).autoUpdateOnLaunch,
        isFalse,
      );

      await tester.tap(find.text('Privacy').first);
      await tester.pumpAndSettle();
      expect(find.text('Blocked users'), findsNWidgets(2));
      expect(find.text('Trusted link domains'), findsNWidgets(2));
    },
  );
}
