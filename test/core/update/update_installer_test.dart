import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/update/build_info.dart';
import 'package:piko/core/update/update_installer.dart';
import 'package:piko/core/update/update_models.dart';

void main() {
  const releaseBuild = PikoBuildInfo(
    channel: 'alpha',
    version: '0.1.0-alpha.5',
    buildNumber: 5,
    releaseTag: 'alpha-5',
    commitSha: '1234567',
    isDebug: false,
  );
  const devBuild = PikoBuildInfo(
    channel: 'alpha',
    version: '0.1.0-dev',
    buildNumber: 0,
    releaseTag: '',
    commitSha: '',
    isDebug: true,
  );

  group('DesktopUpdateInstaller helpers', () {
    test('resolves platform updates directories', () {
      expect(
        DesktopUpdateInstaller.resolveUpdatesRootDirectory(
          isMacOS: true,
          isWindows: false,
          isLinux: false,
          env: const <String, String>{'HOME': '/Users/alice'},
        )?.path,
        '/Users/alice/Library/Application Support/Piko/updates',
      );
      expect(
        DesktopUpdateInstaller.resolveUpdatesRootDirectory(
          isMacOS: false,
          isWindows: true,
          isLinux: false,
          env: const <String, String>{
            'LOCALAPPDATA': r'C:\Users\Alice\AppData\Local',
          },
        )?.path,
        r'C:\Users\Alice\AppData\Local\Piko\updates',
      );
      expect(
        DesktopUpdateInstaller.resolveUpdatesRootDirectory(
          isMacOS: false,
          isWindows: false,
          isLinux: true,
          env: const <String, String>{'XDG_CACHE_HOME': '/tmp/xdg'},
        )?.path,
        '/tmp/xdg/piko/updates',
      );
    });

    test('extracts macOS app bundle path', () {
      expect(
        DesktopUpdateInstaller.extractMacOsAppBundlePath(
          '/Applications/Piko.app/Contents/MacOS/Piko',
        ),
        '/Applications/Piko.app',
      );
      expect(
        DesktopUpdateInstaller.extractMacOsAppBundlePath('/usr/bin/piko'),
        isNull,
      );
    });

    test('apply scripts use positional args/env vars and rollback safely', () {
      final macScript = DesktopUpdateInstaller.buildMacOsApplyScript();
      expect(macScript, contains('TARGET="\$2"'));
      expect(macScript, contains('xattr -dr com.apple.quarantine'));
      expect(macScript, contains('mv "\$BACKUP" "\$TARGET"'));
      expect(macScript, contains('/usr/bin/open -n "\$TARGET"'));

      final winScript = DesktopUpdateInstaller.buildWindowsApplyScript();
      expect(winScript, contains(r'$env:PIKO_INSTALL_DIR'));
      expect(winScript, contains('.piko-manifest.txt'));
      expect(winScript, contains(r'$backupDir'));
      expect(winScript, contains('Start-Process -FilePath'));

      final linuxScript =
          DesktopUpdateInstaller.buildLinuxAppImageApplyScript();
      expect(linuxScript, contains(r'TARGET="$2"'));
      expect(linuxScript, contains(r'mv "$BACKUP" "$TARGET"'));
      expect(linuxScript, contains(r'chmod 755 "$TARGET"'));
      expect(linuxScript, contains(r'"$TARGET" >/dev/null 2>&1 &'));
    });
  });

  group('DesktopUpdateInstaller lifecycle', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('piko_installer_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('checks eligibility across dev, translocated, read-only, writable, and Linux', () async {
      final devInstaller = DesktopUpdateInstaller(
        platformOverride: PikoUpdatePlatform.macos,
        resolvedExecutableOverride:
            '/Applications/Piko.app/Contents/MacOS/Piko',
      );
      expect(
        await devInstaller.checkEligibility(buildInfo: devBuild),
        UpdateInstallEligibility.devBuild,
      );

      final translocated = DesktopUpdateInstaller(
        platformOverride: PikoUpdatePlatform.macos,
        resolvedExecutableOverride: '/private/var/folders/x/AppTranslocation/ABC/d/Piko.app/Contents/MacOS/Piko',
      );
      expect(
        await translocated.checkEligibility(buildInfo: releaseBuild),
        UpdateInstallEligibility.translocated,
      );

      final volume = DesktopUpdateInstaller(
        platformOverride: PikoUpdatePlatform.macos,
        resolvedExecutableOverride:
            '/Volumes/Piko/Piko.app/Contents/MacOS/Piko',
      );
      expect(
        await volume.checkEligibility(buildInfo: releaseBuild),
        UpdateInstallEligibility.readOnlyVolume,
      );

      final buildDirMac = DesktopUpdateInstaller(
        platformOverride: PikoUpdatePlatform.macos,
        resolvedExecutableOverride: '/Users/dev/piko/build/macos/Build/Products/Release/Piko.app/Contents/MacOS/Piko',
      );
      expect(
        await buildDirMac.checkEligibility(buildInfo: releaseBuild),
        UpdateInstallEligibility.devBuild,
      );

      final writableMac = DesktopUpdateInstaller(
        platformOverride: PikoUpdatePlatform.macos,
        resolvedExecutableOverride:
            '${tempDir.path}/Piko.app/Contents/MacOS/Piko',
      );
      expect(
        await writableMac.checkEligibility(buildInfo: releaseBuild),
        UpdateInstallEligibility.supported,
      );

      final writableWin = DesktopUpdateInstaller(
        platformOverride: PikoUpdatePlatform.windowsX64,
        resolvedExecutableOverride: '${tempDir.path}/piko.exe',
      );
      expect(
        await writableWin.checkEligibility(buildInfo: releaseBuild),
        UpdateInstallEligibility.supported,
      );

      final buildDirWin = DesktopUpdateInstaller(
        platformOverride: PikoUpdatePlatform.windowsX64,
        resolvedExecutableOverride:
            r'C:\src\piko\build\windows\x64\runner\Release\piko.exe',
      );
      expect(
        await buildDirWin.checkEligibility(buildInfo: releaseBuild),
        UpdateInstallEligibility.devBuild,
      );

      final linux = DesktopUpdateInstaller(
        platformOverride: PikoUpdatePlatform.linux,
        resolvedExecutableOverride: '/opt/piko/piko',
        environmentOverride: const <String, String>{},
      );
      expect(
        await linux.checkEligibility(buildInfo: releaseBuild),
        UpdateInstallEligibility.unsupportedPlatform,
      );

      final linuxAppImage = DesktopUpdateInstaller(
        platformOverride: PikoUpdatePlatform.linux,
        resolvedExecutableOverride: '/tmp/.mount_Piko/usr/bin/piko',
        environmentOverride: <String, String>{
          'APPIMAGE': '${tempDir.path}/Piko.AppImage',
        },
      );
      expect(
        await linuxAppImage.checkEligibility(buildInfo: releaseBuild),
        UpdateInstallEligibility.supported,
      );
    });

    test('extracts and validates macOS and Windows bundles', () async {
      final commands = <(String, List<String>, Map<String, String>?)>[];
      final installer = DesktopUpdateInstaller(
        platformOverride: PikoUpdatePlatform.macos,
        updatesRootOverride: tempDir,
        runProcessOverride: (exe, args, {environment}) async {
          commands.add((exe, args, environment));
          if (exe == '/usr/bin/ditto') {
            final extractPath = args.last;
            await Directory('$extractPath/Piko.app/Contents/MacOS')
                .create(recursive: true);
            await File('$extractPath/Piko.app/Contents/MacOS/Piko')
                .writeAsString('bin');
            await File('$extractPath/Piko.app/Contents/Info.plist')
                .writeAsString('<plist/>');
          }
          return ProcessResult(0, 0, '', '');
        },
      );

      final stagingDir = await installer.createStagingDirectory('alpha-6');
      final stagedApp = await installer.extractAndValidate(
        archivePath: '${stagingDir.path}/piko-macos.zip',
        stagingDir: stagingDir,
        platform: PikoUpdatePlatform.macos,
      );
      expect(stagedApp, endsWith('extracted/Piko.app'));
      expect(commands.first.$1, '/usr/bin/ditto');
      expect(commands[1].$1, '/usr/bin/xattr');

      final winInstaller = DesktopUpdateInstaller(
        platformOverride: PikoUpdatePlatform.windowsX64,
        updatesRootOverride: tempDir,
        runProcessOverride: (exe, args, {environment}) async {
          final extractPath = environment!['PIKO_DEST_PATH']!;
          await Directory('$extractPath/Piko/data').create(recursive: true);
          await File('$extractPath/Piko/piko.exe').writeAsString('exe');
          return ProcessResult(0, 0, '', '');
        },
      );
      final winStaging = await winInstaller.createStagingDirectory(
        'alpha-6-win',
      );
      final winStaged = await winInstaller.extractAndValidate(
        archivePath: '${winStaging.path}/piko-windows-x64.zip',
        stagingDir: winStaging,
        platform: PikoUpdatePlatform.windowsX64,
      );
      expect(winStaged, endsWith('extracted/Piko'));

      final linuxCommands = <(String, List<String>)>[];
      final linuxInstaller = DesktopUpdateInstaller(
        platformOverride: PikoUpdatePlatform.linux,
        updatesRootOverride: tempDir,
        runProcessOverride: (exe, args, {environment}) async {
          linuxCommands.add((exe, args));
          return ProcessResult(0, 0, '', '');
        },
      );
      final linuxStaging = await linuxInstaller.createStagingDirectory(
        'alpha-6-linux',
      );
      final appImageFile = File(
        '${linuxStaging.path}/piko-linux-x86_64.AppImage',
      );
      await appImageFile.writeAsString('appimage-bytes');
      final linuxStaged = await linuxInstaller.extractAndValidate(
        archivePath: appImageFile.path,
        stagingDir: linuxStaging,
        platform: PikoUpdatePlatform.linux,
      );
      expect(linuxStaged, appImageFile.path);
      expect(linuxCommands.single.$1, '/bin/chmod');
      expect(linuxCommands.single.$2, <String>['755', appImageFile.path]);
    });

    test('launches detached macOS and Windows apply scripts safely', () async {
      final started = <(String, List<String>, Map<String, String>?)>[];
      int? exitedWith;
      var nativeQuitCalled = false;

      final macInstaller = DesktopUpdateInstaller(
        platformOverride: PikoUpdatePlatform.macos,
        resolvedExecutableOverride:
            '${tempDir.path}/Piko.app/Contents/MacOS/Piko',
        updatesRootOverride: tempDir,
        currentPidOverride: 4242,
        runProcessOverride: (_, _, {environment}) async =>
            ProcessResult(0, 0, '', ''),
        startDetachedOverride: (exe, args, {environment}) async {
          started.add((exe, args, environment));
        },
        exitOverride: (code) => exitedWith = code,
      );
      final macStaging = await macInstaller.createStagingDirectory('alpha-6');
      await macInstaller.launchInstallerAndExit(
        staged: StagedUpdate(
          release: const PikoUpdateRelease(
            channel: 'alpha',
            tag: 'alpha-6',
            version: '0.1.0-alpha.6',
            buildNumber: 6,
          ),
          archivePath: '${macStaging.path}/piko-macos.zip',
          stagedAppPath: '${macStaging.path}/extracted/Piko.app',
          stagingDir: macStaging.path,
          verifiedSha256: 'a' * 64,
        ),
        requestNativeQuit: () async {
          nativeQuitCalled = true;
          return true;
        },
      );
      expect(nativeQuitCalled, isTrue);
      expect(exitedWith, isNull);
      expect(started.single.$1, '/bin/sh');
      expect(started.single.$2[1], '4242');
      expect(started.single.$2[2], '${tempDir.path}/Piko.app');
      expect(File(started.single.$2[0]).existsSync(), isTrue);

      started.clear();
      final winInstaller = DesktopUpdateInstaller(
        platformOverride: PikoUpdatePlatform.windowsX64,
        resolvedExecutableOverride: '${tempDir.path}/piko.exe',
        updatesRootOverride: tempDir,
        currentPidOverride: 99,
        startDetachedOverride: (exe, args, {environment}) async {
          started.add((exe, args, environment));
        },
        exitOverride: (code) => exitedWith = code,
      );
      final winStaging = await winInstaller.createStagingDirectory('alpha-7');
      await winInstaller.launchInstallerAndExit(
        staged: StagedUpdate(
          release: const PikoUpdateRelease(
            channel: 'alpha',
            tag: 'alpha-7',
            version: '0.1.0-alpha.7',
            buildNumber: 7,
          ),
          archivePath: '${winStaging.path}/piko-windows-x64.zip',
          stagedAppPath: '${winStaging.path}/extracted/Piko',
          stagingDir: winStaging.path,
          verifiedSha256: 'b' * 64,
        ),
        requestNativeQuit: () async => false,
      );
      expect(exitedWith, 0);
      expect(started.single.$1, 'powershell.exe');
      expect(started.single.$3?['PIKO_PARENT_PID'], '99');
      expect(started.single.$3?['PIKO_EXE_NAME'], 'piko.exe');

      started.clear();
      exitedWith = null;
      final linuxInstaller = DesktopUpdateInstaller(
        platformOverride: PikoUpdatePlatform.linux,
        resolvedExecutableOverride: '/tmp/.mount_Piko/usr/bin/piko',
        environmentOverride: <String, String>{
          'APPIMAGE': '${tempDir.path}/Piko.AppImage',
        },
        updatesRootOverride: tempDir,
        currentPidOverride: 777,
        runProcessOverride: (_, _, {environment}) async =>
            ProcessResult(0, 0, '', ''),
        startDetachedOverride: (exe, args, {environment}) async {
          started.add((exe, args, environment));
        },
        exitOverride: (code) => exitedWith = code,
      );
      final linuxStaging = await linuxInstaller.createStagingDirectory(
        'alpha-8',
      );
      await linuxInstaller.launchInstallerAndExit(
        staged: StagedUpdate(
          release: const PikoUpdateRelease(
            channel: 'alpha',
            tag: 'alpha-8',
            version: '0.1.0-alpha.8',
            buildNumber: 8,
          ),
          archivePath: '${linuxStaging.path}/piko-linux-x86_64.AppImage',
          stagedAppPath: '${linuxStaging.path}/piko-linux-x86_64.AppImage',
          stagingDir: linuxStaging.path,
          verifiedSha256: 'c' * 64,
        ),
        requestNativeQuit: () async => false,
      );
      expect(exitedWith, 0);
      expect(started.single.$1, '/bin/sh');
      expect(started.single.$2[1], '777');
      expect(started.single.$2[2], '${tempDir.path}/Piko.AppImage');
      expect(File(started.single.$2[0]).existsSync(), isTrue);
    });

    test(
      'cleans up stale staging directories while preserving keepTag',
      () async {
        final oldDir = Directory('${tempDir.path}/alpha-4')..createSync();
        final keepDir = Directory('${tempDir.path}/alpha-6')..createSync();
        final installer = DesktopUpdateInstaller(updatesRootOverride: tempDir);

        await installer.cleanupOldStagingDirectories(keepTag: 'alpha-6');
        expect(oldDir.existsSync(), isFalse);
        expect(keepDir.existsSync(), isTrue);
      },
    );
  });
}
