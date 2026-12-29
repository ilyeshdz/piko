import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/update/update_models.dart';
import 'package:piko/core/update/update_repository.dart';

class _StubHttpAdapter implements HttpClientAdapter {
  _StubHttpAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return handler(options);
  }
}

void main() {
  group('GitHubUpdateRepository URL allowlist', () {
    test('allows only HTTPS URLs for this repo or GitHub release hosts', () {
      expect(
        GitHubUpdateRepository.isAllowedUpdateUrl(
          Uri.parse('https://api.github.com/repos/ilyeshdz/piko/releases'),
        ),
        isTrue,
      );
      expect(
        GitHubUpdateRepository.isAllowedUpdateUrl(
          Uri.parse(
            'https://github.com/ilyeshdz/piko/releases/download/alpha-6/piko-macos.zip',
          ),
        ),
        isTrue,
      );
      expect(
        GitHubUpdateRepository.isAllowedUpdateUrl(
          Uri.parse('https://objects.githubusercontent.com/some/asset'),
        ),
        isTrue,
      );
      expect(
        GitHubUpdateRepository.isAllowedUpdateUrl(
          Uri.parse('http://github.com/ilyeshdz/piko/releases/download/a/b'),
        ),
        isFalse,
      );
      expect(
        GitHubUpdateRepository.isAllowedUpdateUrl(
          Uri.parse('https://api.github.com/repos/other/repo/releases'),
        ),
        isFalse,
      );
      expect(
        GitHubUpdateRepository.isAllowedUpdateUrl(
          Uri.parse('https://evil.example.com/piko-macos.zip'),
        ),
        isFalse,
      );
    });
  });

  group('GitHubUpdateRepository.fetchLatestRelease', () {
    test('handles ETag 304 Not Modified responses', () async {
      String? sentEtag;
      final dio = Dio();
      dio.httpClientAdapter = _StubHttpAdapter((options) async {
        sentEtag = options.headers['If-None-Match']?.toString();
        return ResponseBody.fromString('', 304);
      });

      final repo = GitHubUpdateRepository(dio: dio);
      final result = await repo.fetchLatestRelease(
        channel: 'alpha',
        etag: '"etag-123"',
      );
      expect(sentEtag, '"etag-123"');
      expect(result.notModified, isTrue);
      expect(result.etag, '"etag-123"');
    });

    test(
      'selects highest alpha release ignoring drafts and prefers manifest',
      () async {
        final hash = 'a' * 64;
        final manifest = jsonEncode(<String, dynamic>{
          'channel': 'alpha',
          'tag': 'alpha-7',
          'version': '0.1.0-alpha.7',
          'buildNumber': 7,
          'commitSha': 'abcdef123456',
          'changes': <String>['Manifest changelog entry'],
          'platforms': <String, dynamic>{
            'macos': <String, dynamic>{
              'fileName': 'piko-macos.zip',
              'url': 'https://github.com/ilyeshdz/piko/releases/download/alpha-7/piko-macos.zip',
              'sha256': hash,
              'sizeBytes': 42,
            },
          },
        });

        final dio = Dio();
        dio.httpClientAdapter = _StubHttpAdapter((options) async {
          if (options.uri.host == 'api.github.com') {
            return ResponseBody.fromString(
              jsonEncode(<Map<String, dynamic>>[
                <String, dynamic>{
                  'tag_name': 'alpha-99',
                  'draft': true,
                  'prerelease': true,
                  'assets': const [],
                },
                <String, dynamic>{
                  'tag_name': 'alpha-5',
                  'draft': false,
                  'prerelease': true,
                  'assets': const [],
                },
                <String, dynamic>{
                  'tag_name': 'alpha-7',
                  'draft': false,
                  'prerelease': true,
                  'assets': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'name': 'update-manifest.json',
                      'browser_download_url': 'https://github.com/ilyeshdz/piko/releases/download/alpha-7/update-manifest.json',
                    },
                  ],
                },
              ]),
              200,
              headers: <String, List<String>>{
                Headers.contentTypeHeader: <String>['application/json'],
                'etag': <String>['"etag-7"'],
              },
            );
          }
          return ResponseBody.fromString(
            manifest,
            200,
            headers: <String, List<String>>{
              Headers.contentTypeHeader: <String>['text/plain'],
            },
          );
        });

        final repo = GitHubUpdateRepository(dio: dio);
        final result = await repo.fetchLatestRelease(channel: 'alpha');
        expect(result.notModified, isFalse);
        expect(result.etag, '"etag-7"');
        expect(result.release?.buildNumber, 7);
        expect(result.release?.changes, <String>['Manifest changelog entry']);
        expect(
          result.release?.assetFor(PikoUpdatePlatform.macos)?.sha256,
          hash,
        );
      },
    );

    test('falls back to SHA256SUMS.txt when manifest is missing', () async {
      final hash = 'e' * 64;
      final dio = Dio();
      dio.httpClientAdapter = _StubHttpAdapter((options) async {
        if (options.uri.host == 'api.github.com') {
          return ResponseBody.fromString(
            jsonEncode(<Map<String, dynamic>>[
              <String, dynamic>{
                'tag_name': 'alpha-6',
                'draft': false,
                'prerelease': true,
                'body': 'Built from commit `1234567`',
                'assets': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'name': 'piko-macos-intel.zip',
                    'browser_download_url': 'https://github.com/ilyeshdz/piko/releases/download/alpha-6/piko-macos-intel.zip',
                    'size': 500,
                  },
                  <String, dynamic>{
                    'name': 'SHA256SUMS.txt',
                    'browser_download_url': 'https://github.com/ilyeshdz/piko/releases/download/alpha-6/SHA256SUMS.txt',
                  },
                ],
              },
            ]),
            200,
            headers: <String, List<String>>{
              Headers.contentTypeHeader: <String>['application/json'],
            },
          );
        }
        return ResponseBody.fromString('$hash  piko-macos-intel.zip\n', 200);
      });

      final repo = GitHubUpdateRepository(dio: dio);
      final result = await repo.fetchLatestRelease(channel: 'alpha');
      expect(result.release?.buildNumber, 6);
      expect(result.release?.assetFor(PikoUpdatePlatform.macos)?.sha256, hash);
    });

    test('reports rate limiting cleanly', () async {
      final dio = Dio();
      dio.httpClientAdapter = _StubHttpAdapter(
        (_) async => ResponseBody.fromString('rate limited', 403),
      );

      final repo = GitHubUpdateRepository(dio: dio);
      expect(
        () => repo.fetchLatestRelease(channel: 'alpha'),
        throwsA(
          isA<UpdateException>().having((e) => e.code, 'code', 'rate_limited'),
        ),
      );
    });
  });

  group('GitHubUpdateRepository.downloadAndVerifyAsset', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('piko_update_repo_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'downloads archive, verifies SHA-256, and renames from .part',
      () async {
        final payload = Uint8List.fromList(utf8.encode('fake-zip-contents'));
        final expectedHash = sha256.convert(payload).toString();
        final dio = Dio();
        dio.httpClientAdapter = _StubHttpAdapter(
          (_) async => ResponseBody.fromBytes(
            payload,
            200,
            headers: <String, List<String>>{
              Headers.contentLengthHeader: <String>['${payload.length}'],
            },
          ),
        );

        final repo = GitHubUpdateRepository(dio: dio);
        final progressValues = <double>[];
        final archivePath = await repo.downloadAndVerifyAsset(
          asset: PikoUpdateAsset(
            fileName: 'piko-macos.zip',
            downloadUrl: 'https://github.com/ilyeshdz/piko/releases/download/alpha-6/piko-macos.zip',
            sha256: expectedHash,
            sizeBytes: payload.length,
          ),
          stagingDir: tempDir,
          onProgress: progressValues.add,
        );

        expect(File(archivePath).existsSync(), isTrue);
        expect(File('$archivePath.part').existsSync(), isFalse);
        expect(progressValues.last, 1.0);
      },
    );

    test('deletes .part and throws on SHA-256 mismatch', () async {
      final payload = Uint8List.fromList(utf8.encode('corrupted-zip'));
      final dio = Dio();
      dio.httpClientAdapter = _StubHttpAdapter(
        (_) async => ResponseBody.fromBytes(payload, 200),
      );

      final repo = GitHubUpdateRepository(dio: dio);
      await expectLater(
        () => repo.downloadAndVerifyAsset(
          asset: PikoUpdateAsset(
            fileName: 'piko-macos.zip',
            downloadUrl: 'https://github.com/ilyeshdz/piko/releases/download/alpha-6/piko-macos.zip',
            sha256: '0' * 64,
            sizeBytes: payload.length,
          ),
          stagingDir: tempDir,
          onProgress: (_) {},
        ),
        throwsA(
          isA<UpdateException>().having(
            (e) => e.code,
            'code',
            'checksum_mismatch',
          ),
        ),
      );
      expect(tempDir.listSync(), isEmpty);
    });

    test('rejects disallowed URLs and missing checksums', () async {
      final repo = GitHubUpdateRepository(dio: Dio());
      await expectLater(
        () => repo.downloadAndVerifyAsset(
          asset: PikoUpdateAsset(
            fileName: 'piko-macos.zip',
            downloadUrl: 'https://evil.example.com/piko-macos.zip',
            sha256: 'a' * 64,
          ),
          stagingDir: tempDir,
          onProgress: (_) {},
        ),
        throwsA(
          isA<UpdateException>().having(
            (e) => e.code,
            'code',
            'disallowed_url',
          ),
        ),
      );
      await expectLater(
        () => repo.downloadAndVerifyAsset(
          asset: const PikoUpdateAsset(
            fileName: 'piko-macos.zip',
            downloadUrl: 'https://github.com/ilyeshdz/piko/releases/download/alpha-6/piko-macos.zip',
            sha256: '',
          ),
          stagingDir: tempDir,
          onProgress: (_) {},
        ),
        throwsA(
          isA<UpdateException>().having(
            (e) => e.code,
            'code',
            'missing_checksum',
          ),
        ),
      );
    });
  });
}
