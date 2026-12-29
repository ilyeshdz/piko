import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/platform/window_bridge.dart';
import 'package:piko/core/update/build_info.dart';
import 'package:piko/core/update/update_installer.dart';
import 'package:piko/core/update/update_models.dart';
import 'package:piko/core/update/update_repository.dart';
import 'package:piko/features/updates/update_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeUpdateRepository implements UpdateRepository {
  _FakeUpdateRepository({this.fetchHandler, this.downloadHandler});

  int fetchCalls = 0;
  String? lastEtag;
  Future<UpdateFetchResult> Function(String channel, String? etag)?
  fetchHandler;
  Future<String> Function(
    PikoUpdateAsset asset,
    Directory stagingDir,
    void Function(double progress) onProgress,
    CancelToken? cancelToken,
  )?
  downloadHandler;

  @override
  Future<UpdateFetchResult> fetchLatestRelease({
    required String channel,
    String? etag,
  }) {
    fetchCalls++;
    lastEtag = etag;
    if (fetchHandler != null) return fetchHandler!(channel, etag);
    return Future<UpdateFetchResult>.value(const UpdateFetchResult());
  }

  @override
  Future<String> downloadAndVerifyAsset({
    required PikoUpdateAsset asset,
    required Directory stagingDir,
    required void Function(double progress) onProgress,
    CancelToken? cancelToken,
  }) {
    if (downloadHandler != null) {
      return downloadHandler!(asset, stagingDir, onProgress, cancelToken);
    }
    onProgress(1.0);
    return Future<String>.value('${stagingDir.path}/${asset.fileName}');
  }

  @override
  void dispose() {}
}

class _FakeUpdateInstaller implements UpdateInstaller {
  _FakeUpdateInstaller({
    required this.tempRoot,
    this.eligibility = UpdateInstallEligibility.supported,
  });

  final Directory tempRoot;
  UpdateInstallEligibility eligibility;
  int cleanupCalls = 0;
  StagedUpdate? launchedStaged;

  @override
  Future<UpdateInstallEligibility> checkEligibility({
    required PikoBuildInfo buildInfo,
  }) async => eligibility;

  @override
  Future<Directory> createStagingDirectory(String tag) async {
    final dir = Directory('${tempRoot.path}/$tag');
    await dir.create(recursive: true);
    return dir;
  }

  @override
  Future<String> extractAndValidate({
    required String archivePath,
    required Directory stagingDir,
    required PikoUpdatePlatform platform,
  }) async => '${stagingDir.path}/extracted/Piko.app';

  @override
  Future<void> launchInstallerAndExit({
    required StagedUpdate staged,
    required Future<bool> Function() requestNativeQuit,
  }) async {
    launchedStaged = staged;
    await requestNativeQuit();
  }

  @override
  Future<void> cleanupOldStagingDirectories({String? keepTag}) async {
    cleanupCalls++;
  }
}

class _FakeWindowBridge extends WindowBridge {
  bool quitCalled = false;

  @override
  Future<bool> quitApp() async {
    quitCalled = true;
    return true;
  }
}

PikoUpdateRelease _alphaRelease(int buildNumber, {List<String>? changes}) {
  return PikoUpdateRelease(
    channel: 'alpha',
    tag: 'alpha-$buildNumber',
    version: '0.1.0-alpha.$buildNumber',
    buildNumber: buildNumber,
    commitSha: 'abcdef123456',
    releaseUrl:
        'https://github.com/ilyeshdz/piko/releases/tag/alpha-$buildNumber',
    changes: changes ?? <String>['Improved alpha build $buildNumber'],
    platforms: <String, PikoUpdateAsset>{
      'macos': PikoUpdateAsset(
        fileName: 'piko-macos.zip',
        downloadUrl:
            'https://github.com/ilyeshdz/piko/releases/download/alpha-$buildNumber/piko-macos.zip',
        sha256: 'a' * 64,
        sizeBytes: 1000,
      ),
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('piko_update_ctrl_test_');
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('dev builds skip automatic launch network check', () async {
    final repo = _FakeUpdateRepository();
    final installer = _FakeUpdateInstaller(
      tempRoot: tempDir,
      eligibility: UpdateInstallEligibility.devBuild,
    );
    final container = ProviderContainer(
      overrides: [
        pikoBuildInfoProvider.overrideWithValue(
          const PikoBuildInfo(
            channel: 'alpha',
            version: '0.1.0-dev',
            buildNumber: 0,
            releaseTag: '',
            commitSha: '',
            isDebug: true,
          ),
        ),
        pikoUpdatePlatformProvider.overrideWithValue(PikoUpdatePlatform.macos),
        updateRepositoryProvider.overrideWithValue(repo),
        updateInstallerProvider.overrideWithValue(installer),
      ],
    );
    addTearDown(container.dispose);

    await container
        .read(updateControllerProvider.notifier)
        .initializeOnLaunch();
    expect(repo.fetchCalls, 0);
    expect(installer.cleanupCalls, 1);
    expect(container.read(updateControllerProvider).phase, UpdatePhase.idle);
  });

  test(
    'packaged alpha build checks, downloads, verifies, stages, and restarts',
    () async {
      final release6 = _alphaRelease(
        6,
        changes: <String>['Auto-update landed'],
      );
      final repo = _FakeUpdateRepository(
        fetchHandler: (_, _) async =>
            UpdateFetchResult(release: release6, etag: '"etag-6"'),
      );
      final installer = _FakeUpdateInstaller(tempRoot: tempDir);
      final windowBridge = _FakeWindowBridge();
      final container = ProviderContainer(
        overrides: [
          pikoBuildInfoProvider.overrideWithValue(
            const PikoBuildInfo(
              channel: 'alpha',
              version: '0.1.0-alpha.5',
              buildNumber: 5,
              releaseTag: 'alpha-5',
              commitSha: '1111111',
              isDebug: false,
            ),
          ),
          pikoUpdatePlatformProvider.overrideWithValue(
            PikoUpdatePlatform.macos,
          ),
          updateRepositoryProvider.overrideWithValue(repo),
          updateInstallerProvider.overrideWithValue(installer),
          windowBridgeProvider.overrideWithValue(windowBridge),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(updateControllerProvider.notifier)
          .initializeOnLaunch();
      final state = container.read(updateControllerProvider);
      expect(repo.fetchCalls, 1);
      expect(state.phase, UpdatePhase.readyToInstall);
      expect(state.stagedUpdate?.release.buildNumber, 6);
      expect(state.shouldShowBanner, isTrue);
      expect(state.shouldShowTitlebarIndicator, isTrue);

      await container
          .read(updateControllerProvider.notifier)
          .installAndRestart();
      expect(installer.launchedStaged?.release.buildNumber, 6);
      expect(windowBridge.quitCalled, isTrue);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('piko.updates.pendingWhatsNew.v1'), isNotNull);
    },
  );

  test(
    '304 Not Modified reuses cached release and background errors stay silent',
    () async {
      final cached = _alphaRelease(6);
      SharedPreferences.setMockInitialValues(<String, Object>{
        'piko.updates.etag.v1': '"cached-etag"',
        'piko.updates.cachedRelease.v1': jsonEncode(cached.toJson()),
        'piko.updates.lastSeenBuild.v1': 5,
      });
      final repo = _FakeUpdateRepository(
        fetchHandler: (_, etag) async =>
            UpdateFetchResult(notModified: true, etag: etag),
      );
      final installer = _FakeUpdateInstaller(tempRoot: tempDir);
      final container = ProviderContainer(
        overrides: [
          pikoBuildInfoProvider.overrideWithValue(
            const PikoBuildInfo(
              channel: 'alpha',
              version: '0.1.0-alpha.5',
              buildNumber: 5,
              releaseTag: 'alpha-5',
              commitSha: '1111111',
              isDebug: false,
            ),
          ),
          pikoUpdatePlatformProvider.overrideWithValue(
            PikoUpdatePlatform.macos,
          ),
          updateRepositoryProvider.overrideWithValue(repo),
          updateInstallerProvider.overrideWithValue(installer),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(updateControllerProvider.notifier);
      await ctrl.initializeOnLaunch();
      expect(repo.lastEtag, '"cached-etag"');
      expect(
        container.read(updateControllerProvider).phase,
        UpdatePhase.readyToInstall,
      );

      // Background failure stays silent
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final errRepo = _FakeUpdateRepository(
        fetchHandler: (_, _) async =>
            throw const UpdateException('Offline', code: 'network_error'),
      );
      final errContainer = ProviderContainer(
        overrides: [
          pikoBuildInfoProvider.overrideWithValue(
            const PikoBuildInfo(
              channel: 'alpha',
              version: '0.1.0-alpha.5',
              buildNumber: 5,
              releaseTag: 'alpha-5',
              commitSha: '1111111',
              isDebug: false,
            ),
          ),
          pikoUpdatePlatformProvider.overrideWithValue(
            PikoUpdatePlatform.macos,
          ),
          updateRepositoryProvider.overrideWithValue(errRepo),
          updateInstallerProvider.overrideWithValue(installer),
        ],
      );
      addTearDown(errContainer.dispose);
      final errCtrl = errContainer.read(updateControllerProvider.notifier);
      await errCtrl.initializeOnLaunch();
      expect(
        errContainer.read(updateControllerProvider).phase,
        UpdatePhase.idle,
      );
      expect(errContainer.read(updateControllerProvider).errorMessage, isNull);

      // Manual failure surfaces error
      await errCtrl.checkForUpdates(manual: true);
      expect(
        errContainer.read(updateControllerProvider).phase,
        UpdatePhase.error,
      );
      expect(
        errContainer.read(updateControllerProvider).errorMessage,
        'Offline',
      );
    },
  );

  test('cancelDownload returns to available and clears progress', () async {
    final completer = Completer<String>();
    final repo = _FakeUpdateRepository(
      fetchHandler: (_, _) async =>
          UpdateFetchResult(release: _alphaRelease(6)),
      downloadHandler: (_, _, onProgress, cancelToken) {
        onProgress(0.4);
        cancelToken?.whenCancel.then((err) {
          if (!completer.isCompleted) {
            completer.completeError(
              DioException.requestCancelled(
                requestOptions: RequestOptions(path: '/asset'),
                reason: err.message,
              ),
            );
          }
        });
        return completer.future;
      },
    );
    final installer = _FakeUpdateInstaller(tempRoot: tempDir);
    final container = ProviderContainer(
      overrides: [
        pikoBuildInfoProvider.overrideWithValue(
          const PikoBuildInfo(
            channel: 'alpha',
            version: '0.1.0-alpha.5',
            buildNumber: 5,
            releaseTag: 'alpha-5',
            commitSha: '1111111',
            isDebug: false,
          ),
        ),
        pikoUpdatePlatformProvider.overrideWithValue(PikoUpdatePlatform.macos),
        updateRepositoryProvider.overrideWithValue(repo),
        updateInstallerProvider.overrideWithValue(installer),
      ],
    );
    addTearDown(container.dispose);

    final ctrl = container.read(updateControllerProvider.notifier);
    await ctrl.checkForUpdates(manual: true, autoDownload: false);
    final downloadFuture = ctrl.downloadAndStageUpdate();
    await Future<void>.delayed(Duration.zero);
    expect(
      container.read(updateControllerProvider).phase,
      UpdatePhase.downloading,
    );

    ctrl.cancelDownload();
    await downloadFuture;
    final after = container.read(updateControllerProvider);
    expect(after.phase, UpdatePhase.available);
    expect(after.downloadProgress, 0);
  });

  test(
    'post-update launch surfaces whatsNewRelease once, first install does not',
    () async {
      final release6 = _alphaRelease(6, changes: <String>['New update system']);
      SharedPreferences.setMockInitialValues(<String, Object>{
        'piko.updates.lastSeenBuild.v1': 5,
        'piko.updates.pendingWhatsNew.v1': jsonEncode(release6.toJson()),
      });

      final repo = _FakeUpdateRepository();
      final installer = _FakeUpdateInstaller(
        tempRoot: tempDir,
        eligibility: UpdateInstallEligibility.devBuild,
      );
      final container = ProviderContainer(
        overrides: [
          pikoBuildInfoProvider.overrideWithValue(
            const PikoBuildInfo(
              channel: 'alpha',
              version: '0.1.0-alpha.6',
              buildNumber: 6,
              releaseTag: 'alpha-6',
              commitSha: 'abcdef1',
              isDebug: true,
            ),
          ),
          pikoUpdatePlatformProvider.overrideWithValue(
            PikoUpdatePlatform.macos,
          ),
          updateRepositoryProvider.overrideWithValue(repo),
          updateInstallerProvider.overrideWithValue(installer),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(updateControllerProvider.notifier);
      await ctrl.initializeOnLaunch();
      expect(
        container.read(updateControllerProvider).whatsNewRelease?.changes,
        <String>['New update system'],
      );
      await ctrl.dismissWhatsNew();
      expect(container.read(updateControllerProvider).whatsNewRelease, isNull);

      // Fresh first install should not trigger What's new
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final freshContainer = ProviderContainer(
        overrides: [
          pikoBuildInfoProvider.overrideWithValue(
            const PikoBuildInfo(
              channel: 'alpha',
              version: '0.1.0-alpha.6',
              buildNumber: 6,
              releaseTag: 'alpha-6',
              commitSha: 'abcdef1',
              isDebug: true,
            ),
          ),
          pikoUpdatePlatformProvider.overrideWithValue(
            PikoUpdatePlatform.macos,
          ),
          updateRepositoryProvider.overrideWithValue(repo),
          updateInstallerProvider.overrideWithValue(installer),
        ],
      );
      addTearDown(freshContainer.dispose);
      await freshContainer
          .read(updateControllerProvider.notifier)
          .initializeOnLaunch();
      expect(
        freshContainer.read(updateControllerProvider).whatsNewRelease,
        isNull,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('piko.updates.lastSeenBuild.v1'), 6);
    },
  );
}
