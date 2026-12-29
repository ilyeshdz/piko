import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/update/build_info.dart';
import 'package:piko/core/update/update_models.dart';

void main() {
  group('PikoBuildInfo', () {
    test('identifies dev builds and formats labels', () {
      const dev = PikoBuildInfo(
        channel: 'alpha',
        version: '0.1.0-dev',
        buildNumber: 0,
        releaseTag: '',
        commitSha: '',
        isDebug: false,
      );
      expect(dev.isDevBuild, isTrue);
      expect(dev.displayVersion, 'Alpha · dev');
      expect(dev.fullVersionLabel, '0.1.0-dev');
      expect(dev.isCandidateNewer(candidateBuildNumber: 5), isTrue);

      const alphaDebug = PikoBuildInfo(
        channel: 'alpha',
        version: '0.1.0-alpha.5',
        buildNumber: 5,
        releaseTag: 'alpha-5',
        commitSha: '22c30efabcdef',
        isDebug: true,
      );
      expect(alphaDebug.isDevBuild, isTrue);

      const alphaRelease = PikoBuildInfo(
        channel: 'alpha',
        version: '0.1.0-alpha.5',
        buildNumber: 5,
        releaseTag: 'alpha-5',
        commitSha: '22c30efabcdef',
        isDebug: false,
      );
      expect(alphaRelease.isDevBuild, isFalse);
      expect(alphaRelease.shortCommit, '22c30ef');
      expect(alphaRelease.displayVersion, 'Alpha · build 5');
      expect(alphaRelease.fullVersionLabel, '0.1.0-alpha.5 (22c30ef)');
      expect(alphaRelease.isCandidateNewer(candidateBuildNumber: 5), isFalse);
      expect(alphaRelease.isCandidateNewer(candidateBuildNumber: 4), isFalse);
      expect(alphaRelease.isCandidateNewer(candidateBuildNumber: 6), isTrue);
      expect(
        alphaRelease.isCandidateNewer(
          candidateBuildNumber: 0,
          candidateTag: 'alpha-7',
        ),
        isTrue,
      );
    });
  });

  group('PikoUpdateRelease parsing', () {
    test('parses alpha build numbers and SHA256SUMS.txt', () {
      expect(PikoUpdateRelease.parseAlphaBuildNumber('alpha-12'), 12);
      expect(PikoUpdateRelease.parseAlphaBuildNumber('ALPHA-3'), 3);
      expect(PikoUpdateRelease.parseAlphaBuildNumber('v1.0.0'), 0);

      final hashA = 'a' * 64;
      final hashB = 'B' * 64;
      final sums = PikoUpdateRelease.parseSha256Sums('''
$hashA  piko-macos.zip
$hashB *./piko-windows-x64.zip
not-a-valid-line
''');
      expect(sums['piko-macos.zip'], hashA);
      expect(sums['piko-windows-x64.zip'], 'b' * 64);
    });

    test('parses update-manifest.json and resolves assets with fallbacks', () {
      final hash = '1' * 64;
      final release = PikoUpdateRelease.fromManifestJson(<String, dynamic>{
        'channel': 'alpha',
        'tag': 'alpha-9',
        'version': '0.1.0-alpha.9',
        'buildNumber': 9,
        'commitSha': '1234567890abcdef',
        'publishedAt': '2026-12-29T12:00:00Z',
        'releaseUrl': 'https://github.com/ilyeshdz/piko/releases/tag/alpha-9',
        'changes': <String>['Faster startup', 'Better update indicator'],
        'platforms': <String, dynamic>{
          'macos-universal': <String, dynamic>{
            'fileName': 'piko-macos.zip',
            'url': 'https://github.com/ilyeshdz/piko/releases/download/alpha-9/piko-macos.zip',
            'sha256': hash,
            'sizeBytes': 1024,
          },
          'windows-x64': <String, dynamic>{
            'fileName': 'piko-windows-x64.zip',
            'url': 'https://github.com/ilyeshdz/piko/releases/download/alpha-9/piko-windows-x64.zip',
            'sha256': hash,
            'sizeBytes': 2048,
          },
        },
      });

      expect(release, isNotNull);
      expect(release!.displayTitle, 'Alpha · build 9');
      expect(release.shortCommit, '1234567');
      expect(release.changes, <String>[
        'Faster startup',
        'Better update indicator',
      ]);
      expect(
        release.assetFor(PikoUpdatePlatform.macos)?.fileName,
        'piko-macos.zip',
      );
      expect(
        release.assetFor(PikoUpdatePlatform.windowsX64)?.fileName,
        'piko-windows-x64.zip',
      );
      expect(release.assetFor(PikoUpdatePlatform.linux), isNull);
    });

    test(
      'resolves linux-appimage assets from manifest and GitHub releases',
      () {
        final hash = '2' * 64;
        final manifestRelease = PikoUpdateRelease.fromManifestJson(
          <String, dynamic>{
            'channel': 'alpha',
            'tag': 'alpha-10',
            'version': '0.1.0-alpha.10',
            'buildNumber': 10,
            'platforms': <String, dynamic>{
              'linux-appimage': <String, dynamic>{
                'fileName': 'piko-linux-x86_64.AppImage',
                'url': 'https://github.com/ilyeshdz/piko/releases/download/alpha-10/piko-linux-x86_64.AppImage',
                'sha256': hash,
                'sizeBytes': 4096,
              },
            },
          },
        );
        expect(
          manifestRelease?.assetFor(PikoUpdatePlatform.linux)?.fileName,
          'piko-linux-x86_64.AppImage',
        );

        final ghRelease = PikoUpdateRelease.fromGitHubReleaseJson(
          <String, dynamic>{
            'tag_name': 'alpha-10',
            'assets': <Map<String, dynamic>>[
              <String, dynamic>{
                'name': 'piko-linux-x86_64.AppImage',
                'browser_download_url': 'https://github.com/ilyeshdz/piko/releases/download/alpha-10/piko-linux-x86_64.AppImage',
                'size': 4096,
                'digest': 'sha256:$hash',
              },
            ],
          },
        );
        expect(
          ghRelease?.assetFor(PikoUpdatePlatform.linux)?.fileName,
          'piko-linux-x86_64.AppImage',
        );
        expect(ghRelease?.assetFor(PikoUpdatePlatform.linux)?.sha256, hash);
      },
    );

    test('parses GitHub release JSON preferring piko-macos.zip and extracting notes', () {
      final digestHash = 'c' * 64;
      final sumHash = 'd' * 64;
      final release = PikoUpdateRelease.fromGitHubReleaseJson(
        <String, dynamic>{
          'tag_name': 'alpha-6',
          'html_url': 'https://github.com/ilyeshdz/piko/releases/tag/alpha-6',
          'published_at': '2026-12-29T10:00:00Z',
          'body': '''
## Piko Alpha · build 6

Built from commit [`abcdef1`](https://github.com/ilyeshdz/piko/commit/abcdef1234567890).

### What's changed

- Added automatic updates
- Fixed layout jitter

### Downloads
- macOS
''',
          'assets': <Map<String, dynamic>>[
            <String, dynamic>{
              'name': 'piko-macos-intel.zip',
              'browser_download_url': 'https://github.com/ilyeshdz/piko/releases/download/alpha-6/piko-macos-intel.zip',
              'size': 100,
              'digest': 'sha256:$digestHash',
            },
            <String, dynamic>{
              'name': 'piko-macos.zip',
              'browser_download_url': 'https://github.com/ilyeshdz/piko/releases/download/alpha-6/piko-macos.zip',
              'size': 200,
            },
            <String, dynamic>{
              'name': 'piko-windows-x64.zip',
              'browser_download_url': 'https://github.com/ilyeshdz/piko/releases/download/alpha-6/piko-windows-x64.zip',
              'size': 300,
            },
          ],
        },
        checksumsByFile: <String, String>{
          'piko-macos.zip': sumHash,
          'piko-windows-x64.zip': digestHash,
        },
      );

      expect(release, isNotNull);
      expect(release!.buildNumber, 6);
      expect(release.commitSha, 'abcdef1234567890');
      expect(release.changes, <String>[
        'Added automatic updates',
        'Fixed layout jitter',
      ]);
      expect(
        release.assetFor(PikoUpdatePlatform.macos)?.fileName,
        'piko-macos.zip',
      );
      expect(release.assetFor(PikoUpdatePlatform.macos)?.sha256, sumHash);
      expect(
        release.assetFor(PikoUpdatePlatform.windowsX64)?.sha256,
        digestHash,
      );
    });
  });

  group('UpdateInstallEligibility', () {
    test('exposes clear user-facing reasons for ineligible states', () {
      expect(UpdateInstallEligibility.supported.canInstallInPlace, isTrue);
      expect(UpdateInstallEligibility.supported.reason, isNull);
      for (final value in UpdateInstallEligibility.values) {
        if (value == UpdateInstallEligibility.supported) continue;
        expect(value.canInstallInPlace, isFalse);
        expect(value.reason, isNotEmpty);
      }
    });
  });
}
