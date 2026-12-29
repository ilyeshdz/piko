import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/platform/window_bridge.dart';
import '../../core/update/build_info.dart';
import '../../core/update/update_installer.dart';
import '../../core/update/update_models.dart';
import '../../core/update/update_repository.dart';
import '../auth/auth_controller.dart';
import '../settings/settings_controller.dart';

enum UpdatePhase {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  verifying,
  readyToInstall,
  installing,
  error,
}

const Object _sentinel = Object();

@immutable
class UpdateState {
  const UpdateState({
    required this.currentBuild,
    required this.platform,
    this.phase = UpdatePhase.idle,
    this.eligibility = UpdateInstallEligibility.devBuild,
    this.latestRelease,
    this.stagedUpdate,
    this.downloadProgress = 0,
    this.errorMessage,
    this.lastCheckedAt,
    this.bannerDismissed = false,
    this.whatsNewRelease,
  });

  final PikoBuildInfo currentBuild;
  final PikoUpdatePlatform platform;
  final UpdatePhase phase;
  final UpdateInstallEligibility eligibility;
  final PikoUpdateRelease? latestRelease;
  final StagedUpdate? stagedUpdate;
  final double downloadProgress;
  final String? errorMessage;
  final DateTime? lastCheckedAt;
  final bool bannerDismissed;
  final PikoUpdateRelease? whatsNewRelease;

  bool get hasUpdateAvailable =>
      latestRelease != null &&
      currentBuild.isCandidateNewer(
        candidateBuildNumber: latestRelease!.buildNumber,
        candidateTag: latestRelease!.tag,
      );

  bool get isBusy =>
      phase == UpdatePhase.checking ||
      phase == UpdatePhase.downloading ||
      phase == UpdatePhase.verifying ||
      phase == UpdatePhase.installing;

  bool get shouldShowBanner =>
      !bannerDismissed &&
      (phase == UpdatePhase.available ||
          phase == UpdatePhase.downloading ||
          phase == UpdatePhase.verifying ||
          phase == UpdatePhase.readyToInstall ||
          phase == UpdatePhase.installing);

  bool get shouldShowTitlebarIndicator =>
      hasUpdateAvailable ||
      phase == UpdatePhase.downloading ||
      phase == UpdatePhase.verifying ||
      phase == UpdatePhase.readyToInstall ||
      phase == UpdatePhase.installing;

  UpdateState copyWith({
    PikoBuildInfo? currentBuild,
    PikoUpdatePlatform? platform,
    UpdatePhase? phase,
    UpdateInstallEligibility? eligibility,
    Object? latestRelease = _sentinel,
    Object? stagedUpdate = _sentinel,
    double? downloadProgress,
    Object? errorMessage = _sentinel,
    Object? lastCheckedAt = _sentinel,
    bool? bannerDismissed,
    Object? whatsNewRelease = _sentinel,
  }) {
    return UpdateState(
      currentBuild: currentBuild ?? this.currentBuild,
      platform: platform ?? this.platform,
      phase: phase ?? this.phase,
      eligibility: eligibility ?? this.eligibility,
      latestRelease: identical(latestRelease, _sentinel)
          ? this.latestRelease
          : latestRelease as PikoUpdateRelease?,
      stagedUpdate: identical(stagedUpdate, _sentinel)
          ? this.stagedUpdate
          : stagedUpdate as StagedUpdate?,
      downloadProgress: downloadProgress ?? this.downloadProgress,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
      lastCheckedAt: identical(lastCheckedAt, _sentinel)
          ? this.lastCheckedAt
          : lastCheckedAt as DateTime?,
      bannerDismissed: bannerDismissed ?? this.bannerDismissed,
      whatsNewRelease: identical(whatsNewRelease, _sentinel)
          ? this.whatsNewRelease
          : whatsNewRelease as PikoUpdateRelease?,
    );
  }
}

final pikoUpdatePlatformProvider = Provider<PikoUpdatePlatform>(
  (ref) => PikoUpdatePlatform.current(),
);

final updateControllerProvider =
    NotifierProvider<UpdateController, UpdateState>(UpdateController.new);

class UpdateController extends Notifier<UpdateState> {
  static const String _kEtag = 'piko.updates.etag.v1';
  static const String _kCachedRelease = 'piko.updates.cachedRelease.v1';
  static const String _kLastCheckedAt = 'piko.updates.lastCheckedAt.v1';
  static const String _kLastSeenBuild = 'piko.updates.lastSeenBuild.v1';
  static const String _kPendingWhatsNew = 'piko.updates.pendingWhatsNew.v1';
  static const String releasesPageUrl =
      'https://github.com/ilyeshdz/piko/releases';

  bool _initialized = false;
  String? _cachedEtag;
  PikoUpdateRelease? _cachedRelease;
  CancelToken? _activeCancelToken;

  @override
  UpdateState build() {
    final buildInfo = ref.read(pikoBuildInfoProvider);
    final platform = ref.read(pikoUpdatePlatformProvider);
    ref.onDispose(() {
      _activeCancelToken?.cancel('disposed');
      _activeCancelToken = null;
    });
    return UpdateState(currentBuild: buildInfo, platform: platform);
  }

  Future<SharedPreferences?> _openPrefs() async {
    try {
      return await SharedPreferences.getInstance();
    } on Object {
      return null;
    }
  }

  Future<void> initializeOnLaunch() async {
    if (_initialized) return;
    _initialized = true;

    final buildInfo = state.currentBuild;
    final prefs = await _openPrefs();
    if (!ref.mounted) return;

    _cachedEtag = prefs?.getString(_kEtag);
    final lastCheckedRaw = prefs?.getString(_kLastCheckedAt);
    final lastCheckedAt = lastCheckedRaw != null
        ? DateTime.tryParse(lastCheckedRaw)?.toUtc()
        : null;
    final cachedRaw = prefs?.getString(_kCachedRelease);
    _cachedRelease = _decodeRelease(cachedRaw);

    PikoUpdateRelease? whatsNew;
    if (buildInfo.buildNumber > 0 && prefs != null) {
      final lastSeen = prefs.getInt(_kLastSeenBuild);
      if (lastSeen != null && lastSeen < buildInfo.buildNumber) {
        final pending = _decodeRelease(prefs.getString(_kPendingWhatsNew));
        whatsNew =
            (pending != null && pending.buildNumber == buildInfo.buildNumber)
            ? pending
            : _synthesizeRelease(buildInfo);
        try {
          await prefs.remove(_kPendingWhatsNew);
          await prefs.setInt(_kLastSeenBuild, buildInfo.buildNumber);
        } on Object {
          // Ignore persistence errors.
        }
      } else if (lastSeen == null) {
        try {
          await prefs.setInt(_kLastSeenBuild, buildInfo.buildNumber);
        } on Object {
          // Ignore persistence errors.
        }
      }
      if (!ref.mounted) return;
    }

    final installer = ref.read(updateInstallerProvider);
    try {
      await installer.cleanupOldStagingDirectories();
    } on Object {
      // Best-effort startup cleanup.
    }
    if (!ref.mounted) return;

    final eligibility = await installer.checkEligibility(buildInfo: buildInfo);
    if (!ref.mounted) return;

    final cachedIsNewer =
        _cachedRelease != null &&
        buildInfo.isCandidateNewer(
          candidateBuildNumber: _cachedRelease!.buildNumber,
          candidateTag: _cachedRelease!.tag,
        );

    state = state.copyWith(
      eligibility: eligibility,
      lastCheckedAt: lastCheckedAt,
      whatsNewRelease: whatsNew,
      latestRelease: cachedIsNewer ? _cachedRelease : null,
      phase: cachedIsNewer ? UpdatePhase.available : UpdatePhase.idle,
    );

    if (!buildInfo.isDevBuild &&
        ref.read(settingsControllerProvider).autoUpdateOnLaunch) {
      await checkForUpdates(manual: false, autoDownload: true);
    }
  }

  Future<void> checkForUpdates({
    bool manual = false,
    bool autoDownload = false,
  }) async {
    if (state.isBusy) return;
    if (!manual && state.phase == UpdatePhase.readyToInstall) return;

    final previousPhase = state.phase;
    final previousError = state.errorMessage;
    state = state.copyWith(phase: UpdatePhase.checking, errorMessage: null);

    final installer = ref.read(updateInstallerProvider);
    final eligibility = await installer.checkEligibility(
      buildInfo: state.currentBuild,
    );
    if (!ref.mounted) return;

    final repository = ref.read(updateRepositoryProvider);
    try {
      final result = await repository.fetchLatestRelease(
        channel: state.currentBuild.channel,
        etag: _cachedEtag,
      );
      if (!ref.mounted) return;

      final checkedAt = DateTime.now().toUtc();
      final prefs = await _openPrefs();
      if (!ref.mounted) return;
      try {
        await prefs?.setString(_kLastCheckedAt, checkedAt.toIso8601String());
      } on Object {
        // Ignore persistence errors.
      }

      if (result.notModified) {
        final cached = _cachedRelease;
        final newer =
            cached != null &&
            state.currentBuild.isCandidateNewer(
              candidateBuildNumber: cached.buildNumber,
              candidateTag: cached.tag,
            );
        if (newer) {
          final isStaged =
              state.stagedUpdate?.release.buildNumber == cached.buildNumber;
          state = state.copyWith(
            eligibility: eligibility,
            latestRelease: cached,
            phase: isStaged
                ? UpdatePhase.readyToInstall
                : UpdatePhase.available,
            lastCheckedAt: checkedAt,
            errorMessage: null,
          );
          if (autoDownload &&
              !isStaged &&
              eligibility.canInstallInPlace &&
              cached.assetFor(state.platform) != null) {
            await downloadAndStageUpdate();
          }
        } else {
          state = state.copyWith(
            eligibility: eligibility,
            latestRelease: null,
            stagedUpdate: null,
            downloadProgress: 0,
            phase: UpdatePhase.upToDate,
            lastCheckedAt: checkedAt,
            errorMessage: null,
          );
        }
        return;
      }

      if (result.etag != null && result.etag!.trim().isNotEmpty) {
        _cachedEtag = result.etag!.trim();
        try {
          await prefs?.setString(_kEtag, _cachedEtag!);
        } on Object {
          // Ignore persistence errors.
        }
      }
      _cachedRelease = result.release;
      try {
        if (result.release != null) {
          await prefs?.setString(
            _kCachedRelease,
            jsonEncode(result.release!.toJson()),
          );
        } else {
          await prefs?.remove(_kCachedRelease);
        }
      } on Object {
        // Ignore persistence errors.
      }
      if (!ref.mounted) return;

      final release = result.release;
      if (release == null ||
          !state.currentBuild.isCandidateNewer(
            candidateBuildNumber: release.buildNumber,
            candidateTag: release.tag,
          )) {
        state = state.copyWith(
          eligibility: eligibility,
          latestRelease: null,
          stagedUpdate: null,
          downloadProgress: 0,
          phase: UpdatePhase.upToDate,
          lastCheckedAt: checkedAt,
          errorMessage: null,
        );
        return;
      }

      if (state.stagedUpdate?.release.buildNumber == release.buildNumber &&
          previousPhase == UpdatePhase.readyToInstall) {
        state = state.copyWith(
          eligibility: eligibility,
          latestRelease: release,
          phase: UpdatePhase.readyToInstall,
          lastCheckedAt: checkedAt,
          errorMessage: null,
        );
        return;
      }

      state = state.copyWith(
        eligibility: eligibility,
        latestRelease: release,
        stagedUpdate: null,
        downloadProgress: 0,
        phase: UpdatePhase.available,
        lastCheckedAt: checkedAt,
        bannerDismissed: false,
        errorMessage: null,
      );

      if (autoDownload &&
          eligibility.canInstallInPlace &&
          release.assetFor(state.platform) != null) {
        await downloadAndStageUpdate();
      }
    } on Object catch (err) {
      if (!ref.mounted) return;
      if (manual) {
        state = state.copyWith(
          eligibility: eligibility,
          phase: UpdatePhase.error,
          errorMessage: _friendlyError(err),
        );
      } else {
        state = state.copyWith(
          eligibility: eligibility,
          phase: previousPhase == UpdatePhase.checking
              ? UpdatePhase.idle
              : previousPhase,
          errorMessage: previousError,
        );
      }
    }
  }

  Future<void> downloadAndStageUpdate() async {
    if (state.phase == UpdatePhase.downloading ||
        state.phase == UpdatePhase.verifying ||
        state.phase == UpdatePhase.installing) {
      return;
    }
    final release = state.latestRelease;
    final asset = release?.assetFor(state.platform);
    if (release == null || asset == null) {
      state = state.copyWith(
        phase: UpdatePhase.error,
        errorMessage: 'No downloadable build is available for this platform.',
      );
      return;
    }

    final cancelToken = CancelToken();
    _activeCancelToken = cancelToken;
    Directory? stagingDir;
    state = state.copyWith(
      phase: UpdatePhase.downloading,
      downloadProgress: 0,
      bannerDismissed: false,
      errorMessage: null,
    );

    final installer = ref.read(updateInstallerProvider);
    final repository = ref.read(updateRepositoryProvider);
    try {
      stagingDir = await installer.createStagingDirectory(release.tag);
      if (!ref.mounted) return;

      final archivePath = await repository.downloadAndVerifyAsset(
        asset: asset,
        stagingDir: stagingDir,
        cancelToken: cancelToken,
        onProgress: (progress) {
          if (!ref.mounted) return;
          state = state.copyWith(downloadProgress: progress.clamp(0.0, 1.0));
        },
      );
      if (!ref.mounted) return;

      state = state.copyWith(
        phase: UpdatePhase.verifying,
        downloadProgress: 1.0,
      );

      final stagedAppPath = await installer.extractAndValidate(
        archivePath: archivePath,
        stagingDir: stagingDir,
        platform: state.platform,
      );
      if (!ref.mounted) return;

      state = state.copyWith(
        phase: UpdatePhase.readyToInstall,
        downloadProgress: 1.0,
        bannerDismissed: false,
        errorMessage: null,
        stagedUpdate: StagedUpdate(
          release: release,
          archivePath: archivePath,
          stagedAppPath: stagedAppPath,
          stagingDir: stagingDir.path,
          verifiedSha256: asset.sha256.toLowerCase(),
        ),
      );
    } on DioException catch (err) {
      await _deleteDirSilently(stagingDir);
      if (!ref.mounted) return;
      if (err.type == DioExceptionType.cancel) {
        state = state.copyWith(
          phase: UpdatePhase.available,
          downloadProgress: 0,
          errorMessage: null,
        );
      } else {
        state = state.copyWith(
          phase: UpdatePhase.error,
          downloadProgress: 0,
          errorMessage: _friendlyError(err),
        );
      }
    } on Object catch (err) {
      await _deleteDirSilently(stagingDir);
      if (!ref.mounted) return;
      state = state.copyWith(
        phase: UpdatePhase.error,
        downloadProgress: 0,
        errorMessage: _friendlyError(err),
      );
    } finally {
      if (identical(_activeCancelToken, cancelToken)) {
        _activeCancelToken = null;
      }
    }
  }

  void cancelDownload() {
    _activeCancelToken?.cancel('user_cancelled');
  }

  Future<void> installAndRestart() async {
    final staged = state.stagedUpdate;
    if (staged == null || state.phase == UpdatePhase.installing) return;

    state = state.copyWith(phase: UpdatePhase.installing, errorMessage: null);

    final prefs = await _openPrefs();
    if (!ref.mounted) return;
    try {
      await prefs?.setString(
        _kPendingWhatsNew,
        jsonEncode(staged.release.toJson()),
      );
    } on Object {
      // Proceed even if storing changelog metadata fails.
    }

    try {
      await ref
          .read(updateInstallerProvider)
          .launchInstallerAndExit(
            staged: staged,
            requestNativeQuit: () => ref.read(windowBridgeProvider).quitApp(),
          );
    } on Object catch (err) {
      if (!ref.mounted) return;
      state = state.copyWith(
        phase: UpdatePhase.error,
        errorMessage: _friendlyError(err),
      );
    }
  }

  void dismissBanner() {
    state = state.copyWith(bannerDismissed: true);
  }

  Future<void> dismissWhatsNew() async {
    state = state.copyWith(whatsNewRelease: null);
    final prefs = await _openPrefs();
    try {
      await prefs?.remove(_kPendingWhatsNew);
    } on Object {
      // Ignore cleanup errors.
    }
  }

  Future<void> openReleasePage([String? url]) async {
    final target = (url != null && url.trim().isNotEmpty)
        ? url.trim()
        : (state.latestRelease?.releaseUrl.isNotEmpty == true
              ? state.latestRelease!.releaseUrl
              : releasesPageUrl);
    await ref.read(nativeBrowserBridgeProvider).openExternalUrl(target);
  }

  PikoUpdateRelease? _decodeRelease(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return PikoUpdateRelease.fromJson(Map<String, dynamic>.from(decoded));
      }
    } on Object {
      // Ignore corrupt cache data.
    }
    return null;
  }

  PikoUpdateRelease _synthesizeRelease(PikoBuildInfo buildInfo) {
    final tag = buildInfo.releaseTag.isNotEmpty
        ? buildInfo.releaseTag
        : 'alpha-${buildInfo.buildNumber}';
    return PikoUpdateRelease(
      channel: buildInfo.channel,
      tag: tag,
      version: buildInfo.version,
      buildNumber: buildInfo.buildNumber,
      commitSha: buildInfo.commitSha,
      releaseUrl: 'https://github.com/ilyeshdz/piko/releases/tag/$tag',
    );
  }

  String _friendlyError(Object err) {
    if (err is UpdateException) return err.message;
    return 'Something went wrong while updating Piko. Please try again.';
  }

  Future<void> _deleteDirSilently(Directory? dir) async {
    if (dir == null) return;
    try {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } on Object {
      // Best-effort cleanup.
    }
  }
}
