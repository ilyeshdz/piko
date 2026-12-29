import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'build_info.dart';
import 'update_models.dart';

typedef ProcessRunner =
    Future<ProcessResult> Function(
      String executable,
      List<String> arguments, {
      Map<String, String>? environment,
    });

typedef DetachedProcessStarter =
    Future<void> Function(
      String executable,
      List<String> arguments, {
      Map<String, String>? environment,
    });

/// Handles eligibility checks, archive extraction, staging cleanup, and
/// detached in-place replacement scripts for desktop builds.
abstract class UpdateInstaller {
  Future<UpdateInstallEligibility> checkEligibility({
    required PikoBuildInfo buildInfo,
  });

  Future<Directory> createStagingDirectory(String tag);

  Future<String> extractAndValidate({
    required String archivePath,
    required Directory stagingDir,
    required PikoUpdatePlatform platform,
  });

  Future<void> launchInstallerAndExit({
    required StagedUpdate staged,
    required Future<bool> Function() requestNativeQuit,
  });

  Future<void> cleanupOldStagingDirectories({String? keepTag});
}

class DesktopUpdateInstaller implements UpdateInstaller {
  DesktopUpdateInstaller({
    this._platformOverride,
    this._resolvedExecutableOverride,
    this._updatesRootOverride,
    this._environmentOverride,
    ProcessRunner? runProcessOverride,
    DetachedProcessStarter? startDetachedOverride,
    void Function(int code)? exitOverride,
    int? currentPidOverride,
  }) : _runProcess = runProcessOverride ?? _defaultRunProcess,
       _startDetached = startDetachedOverride ?? _defaultStartDetached,
       _exit = exitOverride ?? exit,
       _currentPid = currentPidOverride ?? pid;

  final PikoUpdatePlatform? _platformOverride;
  final String? _resolvedExecutableOverride;
  final Directory? _updatesRootOverride;
  final Map<String, String>? _environmentOverride;
  final ProcessRunner _runProcess;
  final DetachedProcessStarter _startDetached;
  final void Function(int code) _exit;
  final int _currentPid;

  PikoUpdatePlatform get _platform =>
      _platformOverride ?? PikoUpdatePlatform.current();

  String get _executablePath =>
      _resolvedExecutableOverride ?? Platform.resolvedExecutable;

  Map<String, String> get _environment =>
      _environmentOverride ?? Platform.environment;

  static Future<ProcessResult> _defaultRunProcess(
    String executable,
    List<String> arguments, {
    Map<String, String>? environment,
  }) {
    return Process.run(
      executable,
      arguments,
      environment: environment,
      runInShell: false,
    );
  }

  static Future<void> _defaultStartDetached(
    String executable,
    List<String> arguments, {
    Map<String, String>? environment,
  }) async {
    await Process.start(
      executable,
      arguments,
      environment: environment,
      mode: ProcessStartMode.detached,
      runInShell: false,
    );
  }

  @visibleForTesting
  static Directory? resolveUpdatesRootDirectory({
    required bool isMacOS,
    required bool isWindows,
    required bool isLinux,
    required Map<String, String> env,
  }) {
    if (isWindows) {
      final localAppData = env['LOCALAPPDATA'];
      if (localAppData != null && localAppData.isNotEmpty) {
        return Directory('$localAppData\\Piko\\updates');
      }
      final userProfile = env['USERPROFILE'];
      if (userProfile != null && userProfile.isNotEmpty) {
        return Directory('$userProfile\\AppData\\Local\\Piko\\updates');
      }
      return null;
    }
    if (isMacOS) {
      final home = env['HOME'];
      if (home == null || home.isEmpty) return null;
      return Directory('$home/Library/Application Support/Piko/updates');
    }
    if (isLinux) {
      final xdg = env['XDG_CACHE_HOME'];
      if (xdg != null && xdg.isNotEmpty) {
        return Directory('$xdg/piko/updates');
      }
      final home = env['HOME'];
      if (home == null || home.isEmpty) return null;
      return Directory('$home/.cache/piko/updates');
    }
    return null;
  }

  /// Extracts `<path>/Piko.app` from `<path>/Piko.app/Contents/MacOS/Piko`.
  @visibleForTesting
  static String? extractMacOsAppBundlePath(String executablePath) {
    final normalized = executablePath.replaceAll('\\', '/');
    const marker = '.app/Contents/MacOS/';
    final idx = normalized.indexOf(marker);
    if (idx == -1) return null;
    return normalized.substring(0, idx + 4);
  }

  /// POSIX installer script invoked with positional args:
  /// `$1` PID, `$2` target `.app`, `$3` staged `.app`, `$4` staging dir.
  @visibleForTesting
  static String buildMacOsApplyScript() => '''
#!/bin/sh
set -eu
PID="\$1"
TARGET="\$2"
STAGED="\$3"
STAGING_DIR="\$4"
BACKUP="\${TARGET}.piko-backup"

i=0
while [ "\$i" -lt 60 ]; do
  if ! kill -0 "\$PID" 2>/dev/null; then
    break
  fi
  sleep 0.5
  i=\$((i + 1))
done

if kill -0 "\$PID" 2>/dev/null; then
  exit 1
fi

rm -rf "\$BACKUP"
if [ -e "\$TARGET" ]; then
  mv "\$TARGET" "\$BACKUP"
fi

if ! mv "\$STAGED" "\$TARGET"; then
  if [ -e "\$BACKUP" ] && [ ! -e "\$TARGET" ]; then
    mv "\$BACKUP" "\$TARGET"
  fi
  exit 1
fi

/usr/bin/xattr -dr com.apple.quarantine "\$TARGET" 2>/dev/null || true
/usr/bin/touch "\$TARGET" 2>/dev/null || true
/usr/bin/open -n "\$TARGET"
rm -rf "\$BACKUP" 2>/dev/null || true
rm -rf "\$STAGING_DIR" 2>/dev/null || true
''';

  /// POSIX installer script for Linux AppImages invoked with positional args:
  /// `$1` PID, `$2` target AppImage path, `$3` staged AppImage, `$4` staging dir.
  @visibleForTesting
  static String buildLinuxAppImageApplyScript() => r'''
#!/bin/sh
set -eu
PID="$1"
TARGET="$2"
STAGED="$3"
STAGING_DIR="$4"
BACKUP="${TARGET}.piko-backup"

i=0
while [ "$i" -lt 60 ]; do
  if ! kill -0 "$PID" 2>/dev/null; then
    break
  fi
  sleep 0.5
  i=$((i + 1))
done

if kill -0 "$PID" 2>/dev/null; then
  exit 1
fi

rm -f "$BACKUP"
if [ -e "$TARGET" ]; then
  mv "$TARGET" "$BACKUP"
fi

if ! mv "$STAGED" "$TARGET"; then
  if [ -e "$BACKUP" ] && [ ! -e "$TARGET" ]; then
    mv "$BACKUP" "$TARGET"
  fi
  exit 1
fi

chmod 755 "$TARGET"
"$TARGET" >/dev/null 2>&1 &
rm -f "$BACKUP" 2>/dev/null || true
rm -rf "$STAGING_DIR" 2>/dev/null || true
''';

  /// PowerShell installer script reading all paths from environment variables.
  @visibleForTesting
  static String buildWindowsApplyScript() => r'''
$ErrorActionPreference = 'Stop'

$parentPid = [int]$env:PIKO_PARENT_PID
$installDir = [System.IO.Path]::GetFullPath($env:PIKO_INSTALL_DIR)
$stageDir = [System.IO.Path]::GetFullPath($env:PIKO_STAGE_DIR)
$exeName = $env:PIKO_EXE_NAME
$cleanupDir = [System.IO.Path]::GetFullPath($env:PIKO_CLEANUP_DIR)
$exePath = Join-Path $installDir $exeName
$manifestPath = Join-Path $installDir '.piko-manifest.txt'
$backupDir = Join-Path $cleanupDir 'backup'

for ($i = 0; $i -lt 60; $i++) {
  $proc = Get-Process -Id $parentPid -ErrorAction SilentlyContinue
  if (-not $proc) {
    $locked = $false
    if (Test-Path -LiteralPath $exePath) {
      try {
        $stream = [System.IO.File]::Open($exePath, 'Open', 'ReadWrite', 'None')
        $stream.Close()
      } catch {
        $locked = $true
      }
    }
    if (-not $locked) { break }
  }
  Start-Sleep -Milliseconds 500
}

$oldFiles = @()
if (Test-Path -LiteralPath $manifestPath) {
  $oldFiles = Get-Content -LiteralPath $manifestPath | Where-Object { $_ -and $_.Trim() -ne '' }
}

$stagePrefix = $stageDir.TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
$newFiles = @(Get-ChildItem -LiteralPath $stageDir -Recurse -File | ForEach-Object {
  $_.FullName.Substring($stagePrefix.Length)
})

if (Test-Path -LiteralPath $backupDir) {
  Remove-Item -LiteralPath $backupDir -Recurse -Force
}
New-Item -ItemType Directory -Path $backupDir -Force | Out-Null

$backedUp = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
foreach ($rel in @($newFiles) + @($oldFiles)) {
  if (-not $rel) { continue }
  $src = Join-Path $installDir $rel
  if (Test-Path -LiteralPath $src -PathType Leaf) {
    if ($backedUp.Add($rel)) {
      $dst = Join-Path $backupDir $rel
      $dstParent = Split-Path -Parent $dst
      if (-not (Test-Path -LiteralPath $dstParent)) {
        New-Item -ItemType Directory -Path $dstParent -Force | Out-Null
      }
      Copy-Item -LiteralPath $src -Destination $dst -Force
    }
  }
}

$newSet = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
foreach ($rel in $newFiles) { [void]$newSet.Add($rel) }

try {
  foreach ($rel in $oldFiles) {
    if (-not $newSet.Contains($rel)) {
      $obsolete = Join-Path $installDir $rel
      if (Test-Path -LiteralPath $obsolete -PathType Leaf) {
        Remove-Item -LiteralPath $obsolete -Force
      }
    }
  }

  foreach ($rel in $newFiles) {
    $src = Join-Path $stageDir $rel
    $dst = Join-Path $installDir $rel
    $dstParent = Split-Path -Parent $dst
    if (-not (Test-Path -LiteralPath $dstParent)) {
      New-Item -ItemType Directory -Path $dstParent -Force | Out-Null
    }
    Copy-Item -LiteralPath $src -Destination $dst -Force
  }

  Set-Content -LiteralPath $manifestPath -Value $newFiles -Encoding UTF8
} catch {
  foreach ($rel in $newFiles) {
    if (-not $backedUp.Contains($rel)) {
      $added = Join-Path $installDir $rel
      if (Test-Path -LiteralPath $added -PathType Leaf) {
        Remove-Item -LiteralPath $added -Force -ErrorAction SilentlyContinue
      }
    }
  }
  foreach ($rel in $backedUp) {
    $src = Join-Path $backupDir $rel
    $dst = Join-Path $installDir $rel
    $dstParent = Split-Path -Parent $dst
    if (-not (Test-Path -LiteralPath $dstParent)) {
      New-Item -ItemType Directory -Path $dstParent -Force | Out-Null
    }
    Copy-Item -LiteralPath $src -Destination $dst -Force -ErrorAction SilentlyContinue
  }
} finally {
  if (Test-Path -LiteralPath $exePath) {
    Start-Process -FilePath $exePath -WorkingDirectory $installDir
  }
  Remove-Item -LiteralPath $cleanupDir -Recurse -Force -ErrorAction SilentlyContinue
}
''';

  Directory? _updatesRoot() {
    if (_updatesRootOverride != null) return _updatesRootOverride;
    try {
      return resolveUpdatesRootDirectory(
        isMacOS: Platform.isMacOS,
        isWindows: Platform.isWindows,
        isLinux: Platform.isLinux,
        env: Platform.environment,
      );
    } on Object {
      return null;
    }
  }

  @override
  Future<UpdateInstallEligibility> checkEligibility({
    required PikoBuildInfo buildInfo,
  }) async {
    if (buildInfo.isDevBuild) return UpdateInstallEligibility.devBuild;

    final exePath = _executablePath;
    switch (_platform) {
      case PikoUpdatePlatform.macos:
        final normalized = exePath.replaceAll('\\', '/');
        if (normalized.contains('/AppTranslocation/')) {
          return UpdateInstallEligibility.translocated;
        }
        if (normalized.contains('/Volumes/')) {
          return UpdateInstallEligibility.readOnlyVolume;
        }
        if (normalized.contains('/build/macos/Build/Products/')) {
          return UpdateInstallEligibility.devBuild;
        }
        final appBundle = extractMacOsAppBundlePath(normalized);
        if (appBundle == null) {
          return UpdateInstallEligibility.unsupportedPlatform;
        }
        final parent = Directory(appBundle).parent;
        return await _isDirectoryWritable(parent)
            ? UpdateInstallEligibility.supported
            : UpdateInstallEligibility.notWritable;

      case PikoUpdatePlatform.windowsX64:
        final normalizedLower = exePath.replaceAll('/', '\\').toLowerCase();
        if (normalizedLower.contains('\\build\\windows\\')) {
          return UpdateInstallEligibility.devBuild;
        }
        final installDir = _parentDirectoryPath(exePath);
        if (installDir == null) {
          return UpdateInstallEligibility.unsupportedPlatform;
        }
        return await _isDirectoryWritable(Directory(installDir))
            ? UpdateInstallEligibility.supported
            : UpdateInstallEligibility.notWritable;

      case PikoUpdatePlatform.linux:
        final appImage = _environment['APPIMAGE']?.trim();
        if (appImage == null || appImage.isEmpty) {
          return UpdateInstallEligibility.unsupportedPlatform;
        }
        final parent = _parentDirectoryPath(appImage);
        if (parent == null) {
          return UpdateInstallEligibility.unsupportedPlatform;
        }
        return await _isDirectoryWritable(Directory(parent))
            ? UpdateInstallEligibility.supported
            : UpdateInstallEligibility.notWritable;

      case PikoUpdatePlatform.unsupported:
        return UpdateInstallEligibility.unsupportedPlatform;
    }
  }

  @override
  Future<Directory> createStagingDirectory(String tag) async {
    final root = _updatesRoot();
    if (root == null) {
      throw const UpdateException(
        'Could not locate a writable folder for update downloads.',
        code: 'no_updates_dir',
      );
    }
    final safeTag = _sanitizeTag(tag);
    final dir = Directory('${root.path}${Platform.pathSeparator}$safeTag');
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
    await dir.create(recursive: true);
    return dir;
  }

  @override
  Future<String> extractAndValidate({
    required String archivePath,
    required Directory stagingDir,
    required PikoUpdatePlatform platform,
  }) async {
    final sep = Platform.pathSeparator;
    final extractedDir = Directory('${stagingDir.path}${sep}extracted');
    if (await extractedDir.exists()) {
      await extractedDir.delete(recursive: true);
    }
    await extractedDir.create(recursive: true);

    switch (platform) {
      case PikoUpdatePlatform.macos:
        final result = await _runProcess('/usr/bin/ditto', <String>[
          '-x',
          '-k',
          archivePath,
          extractedDir.path,
        ]);
        if (result.exitCode != 0) {
          throw UpdateException(
            'Could not extract the macOS update archive.',
            code: 'extract_failed',
          );
        }
        final appDirPath = '${extractedDir.path}${sep}Piko.app';
        final binaryFile = File(
          '$appDirPath${sep}Contents${sep}MacOS${sep}Piko',
        );
        final infoPlist = File('$appDirPath${sep}Contents${sep}Info.plist');
        if (!await binaryFile.exists() || !await infoPlist.exists()) {
          throw const UpdateException(
            'Downloaded macOS update bundle is incomplete.',
            code: 'invalid_bundle',
          );
        }
        try {
          await _runProcess('/usr/bin/xattr', <String>[
            '-dr',
            'com.apple.quarantine',
            appDirPath,
          ]);
        } on Object {
          // Best-effort quarantine removal.
        }
        return appDirPath;

      case PikoUpdatePlatform.windowsX64:
        final result = await _runProcess(
          'powershell.exe',
          <String>[
            '-NoProfile',
            '-NonInteractive',
            '-ExecutionPolicy',
            'Bypass',
            '-Command',
            r'Expand-Archive -LiteralPath $env:PIKO_ZIP_PATH -DestinationPath $env:PIKO_DEST_PATH -Force',
          ],
          environment: <String, String>{
            'PIKO_ZIP_PATH': archivePath,
            'PIKO_DEST_PATH': extractedDir.path,
          },
        );
        if (result.exitCode != 0) {
          throw const UpdateException(
            'Could not extract the Windows update archive.',
            code: 'extract_failed',
          );
        }
        final flatDir = extractedDir.path;
        final nestedDir = '${extractedDir.path}${sep}Piko';
        final candidateDir = await _isValidWindowsBundle(nestedDir, sep)
            ? nestedDir
            : (await _isValidWindowsBundle(flatDir, sep) ? flatDir : null);
        if (candidateDir == null) {
          throw const UpdateException(
            'Downloaded Windows update package is incomplete.',
            code: 'invalid_bundle',
          );
        }
        return candidateDir;

      case PikoUpdatePlatform.linux:
        final appImageFile = File(archivePath);
        if (!await appImageFile.exists() || await appImageFile.length() <= 0) {
          throw const UpdateException(
            'Downloaded Linux AppImage is incomplete.',
            code: 'invalid_bundle',
          );
        }
        final result = await _runProcess('/bin/chmod', <String>[
          '755',
          archivePath,
        ]);
        if (result.exitCode != 0) {
          throw const UpdateException(
            'Could not mark the Linux AppImage as executable.',
            code: 'chmod_failed',
          );
        }
        return archivePath;

      case PikoUpdatePlatform.unsupported:
        throw const UpdateException(
          'In-place installation is not supported on this platform.',
          code: 'unsupported_platform',
        );
    }
  }

  @override
  Future<void> launchInstallerAndExit({
    required StagedUpdate staged,
    required Future<bool> Function() requestNativeQuit,
  }) async {
    final sep = Platform.pathSeparator;
    switch (_platform) {
      case PikoUpdatePlatform.macos:
        final targetAppPath = extractMacOsAppBundlePath(_executablePath);
        if (targetAppPath == null) {
          throw const UpdateException(
            'Could not locate the installed Piko.app bundle.',
            code: 'invalid_install_path',
          );
        }
        final scriptPath = '${staged.stagingDir}${sep}apply_update.sh';
        final scriptFile = File(scriptPath);
        await scriptFile.writeAsString(buildMacOsApplyScript(), flush: true);
        await _runProcess('/bin/chmod', <String>['700', scriptPath]);
        await _startDetached('/bin/sh', <String>[
          scriptPath,
          '$_currentPid',
          targetAppPath,
          staged.stagedAppPath,
          staged.stagingDir,
        ]);
        final quitHandled = await requestNativeQuit();
        if (!quitHandled) {
          _exit(0);
        }

      case PikoUpdatePlatform.windowsX64:
        final installDir = _parentDirectoryPath(_executablePath);
        final exeName = _fileBaseName(_executablePath);
        if (installDir == null || exeName.isEmpty) {
          throw const UpdateException(
            'Could not locate the installed Piko directory.',
            code: 'invalid_install_path',
          );
        }
        final scriptPath = '${staged.stagingDir}${sep}apply_update.ps1';
        final scriptFile = File(scriptPath);
        await scriptFile.writeAsString(buildWindowsApplyScript(), flush: true);
        await _startDetached(
          'powershell.exe',
          <String>[
            '-NoProfile',
            '-NonInteractive',
            '-WindowStyle',
            'Hidden',
            '-ExecutionPolicy',
            'Bypass',
            '-File',
            scriptPath,
          ],
          environment: <String, String>{
            'PIKO_PARENT_PID': '$_currentPid',
            'PIKO_INSTALL_DIR': installDir,
            'PIKO_STAGE_DIR': staged.stagedAppPath,
            'PIKO_EXE_NAME': exeName,
            'PIKO_CLEANUP_DIR': staged.stagingDir,
          },
        );
        _exit(0);

      case PikoUpdatePlatform.linux:
        final targetAppImage = _environment['APPIMAGE']?.trim();
        if (targetAppImage == null || targetAppImage.isEmpty) {
          throw const UpdateException(
            'Could not locate the running Linux AppImage.',
            code: 'invalid_install_path',
          );
        }
        final scriptPath = '${staged.stagingDir}${sep}apply_update.sh';
        final scriptFile = File(scriptPath);
        await scriptFile.writeAsString(
          buildLinuxAppImageApplyScript(),
          flush: true,
        );
        await _runProcess('/bin/chmod', <String>['700', scriptPath]);
        await _startDetached('/bin/sh', <String>[
          scriptPath,
          '$_currentPid',
          targetAppImage,
          staged.stagedAppPath,
          staged.stagingDir,
        ]);
        final quitHandled = await requestNativeQuit();
        if (!quitHandled) {
          _exit(0);
        }

      case PikoUpdatePlatform.unsupported:
        throw const UpdateException(
          'In-place installation is not supported on this platform.',
          code: 'unsupported_platform',
        );
    }
  }

  @override
  Future<void> cleanupOldStagingDirectories({String? keepTag}) async {
    final root = _updatesRoot();
    if (root == null) return;
    try {
      if (!await root.exists()) return;
      final keepName = keepTag != null ? _sanitizeTag(keepTag) : null;
      await for (final entity in root.list(followLinks: false)) {
        if (entity is! Directory) continue;
        final name = _fileBaseName(entity.path);
        if (keepName != null && name == keepName) continue;
        try {
          await entity.delete(recursive: true);
        } on Object {
          // Best-effort cleanup of stale staging folder.
        }
      }
    } on Object {
      // Ignore cleanup failures at startup.
    }
  }

  Future<bool> _isDirectoryWritable(Directory dir) async {
    try {
      if (!await dir.exists()) return false;
      final probe = File(
        '${dir.path}${Platform.pathSeparator}.piko-write-test-$_currentPid',
      );
      await probe.writeAsString('', flush: true);
      await probe.delete();
      return true;
    } on Object {
      return false;
    }
  }

  Future<bool> _isValidWindowsBundle(String dirPath, String sep) async {
    final exe = File('$dirPath${sep}piko.exe');
    final dataDir = Directory('$dirPath${sep}data');
    return await exe.exists() && await dataDir.exists();
  }

  String _sanitizeTag(String raw) {
    final safe = raw.trim().replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return safe.isEmpty ? 'update' : safe;
  }

  String? _parentDirectoryPath(String path) {
    final trimmed = path.replaceAll(RegExp(r'[/\\]+$'), '');
    final lastSlash = trimmed.lastIndexOf(RegExp(r'[/\\]'));
    if (lastSlash <= 0) return null;
    return trimmed.substring(0, lastSlash);
  }

  String _fileBaseName(String path) {
    final trimmed = path.replaceAll(RegExp(r'[/\\]+$'), '');
    final lastSlash = trimmed.lastIndexOf(RegExp(r'[/\\]'));
    return lastSlash == -1 ? trimmed : trimmed.substring(lastSlash + 1);
  }
}

final updateInstallerProvider = Provider<UpdateInstaller>(
  (ref) => DesktopUpdateInstaller(),
);
