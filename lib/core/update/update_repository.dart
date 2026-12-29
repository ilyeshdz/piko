import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'update_models.dart';

/// Fetches release metadata and downloads verified update archives.
abstract class UpdateRepository {
  Future<UpdateFetchResult> fetchLatestRelease({
    required String channel,
    String? etag,
  });

  Future<String> downloadAndVerifyAsset({
    required PikoUpdateAsset asset,
    required Directory stagingDir,
    required void Function(double progress) onProgress,
    CancelToken? cancelToken,
  });

  void dispose();
}

/// Zero-secret updater backend backed by GitHub Releases.
class GitHubUpdateRepository implements UpdateRepository {
  GitHubUpdateRepository({
    this.owner = 'ilyeshdz',
    this.repo = 'piko',
    Dio? dio,
  }) : _dio = dio ?? _createDefaultDio(),
       _ownsDio = dio == null;

  final String owner;
  final String repo;
  final Dio _dio;
  final bool _ownsDio;

  static const Set<String> _assetHosts = <String>{
    'objects.githubusercontent.com',
    'release-assets.githubusercontent.com',
    'github-releases.githubusercontent.com',
  };

  static Dio _createDefaultDio() {
    return Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 20),
        validateStatus: (status) =>
            status != null &&
            ((status >= 200 && status < 300) || status == 304),
      ),
    );
  }

  /// Ensures update metadata and archive URLs only come from allowed HTTPS
  /// GitHub origins for this repository.
  @visibleForTesting
  static bool isAllowedUpdateUrl(
    Uri uri, {
    String owner = 'ilyeshdz',
    String repo = 'piko',
  }) {
    if (uri.scheme.toLowerCase() != 'https') return false;
    final host = uri.host.toLowerCase();
    final path = uri.path;
    final ownerLower = owner.toLowerCase();
    final repoLower = repo.toLowerCase();
    final pathLower = path.toLowerCase();

    if (host == 'api.github.com') {
      return pathLower.startsWith('/repos/$ownerLower/$repoLower/');
    }
    if (host == 'github.com') {
      return pathLower.startsWith('/$ownerLower/$repoLower/');
    }
    return _assetHosts.contains(host);
  }

  @override
  Future<UpdateFetchResult> fetchLatestRelease({
    required String channel,
    String? etag,
  }) async {
    final uri = Uri.https(
      'api.github.com',
      '/repos/$owner/$repo/releases',
      const <String, String>{'per_page': '15'},
    );
    final headers = <String, String>{
      'Accept': 'application/vnd.github+json',
      'X-GitHub-Api-Version': '2022-11-28',
      'User-Agent': 'Piko-Desktop-Updater',
      if (etag != null && etag.trim().isNotEmpty) 'If-None-Match': etag.trim(),
    };

    Response<dynamic> response;
    try {
      response = await _dio.getUri<dynamic>(
        uri,
        options: Options(
          headers: headers,
          responseType: ResponseType.json,
          receiveTimeout: const Duration(seconds: 20),
          validateStatus: (status) =>
              status != null &&
              ((status >= 200 && status < 300) || status == 304),
        ),
      );
    } on DioException catch (err) {
      throw _mapDioError(err, action: 'check for updates');
    }

    if (response.statusCode == 304) {
      return UpdateFetchResult(notModified: true, etag: etag);
    }
    if (response.statusCode != 200) {
      throw _mapHttpStatus(response.statusCode, action: 'check for updates');
    }

    final responseEtag = response.headers.value('etag');
    final body = response.data;
    if (body is! List) {
      throw const UpdateException(
        'Received an unexpected response while checking for updates.',
        code: 'invalid_response',
      );
    }

    final selected = _selectLatestRelease(body, channel: channel);
    if (selected == null) {
      return UpdateFetchResult(etag: responseEtag);
    }

    final assets = selected['assets'];
    Map<String, dynamic>? manifestAsset;
    Map<String, dynamic>? checksumsAsset;
    if (assets is List) {
      for (final item in assets) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final name = (map['name']?.toString() ?? '').toLowerCase();
        if (name == 'update-manifest.json') {
          manifestAsset = map;
        } else if (name == 'sha256sums.txt') {
          checksumsAsset = map;
        }
      }
    }

    if (manifestAsset != null) {
      final url = _validatedAssetUri(manifestAsset['browser_download_url']);
      if (url != null) {
        final parsed = await _fetchManifest(url);
        if (parsed != null) {
          return UpdateFetchResult(release: parsed, etag: responseEtag);
        }
      }
    }

    var checksums = const <String, String>{};
    if (checksumsAsset != null) {
      final url = _validatedAssetUri(checksumsAsset['browser_download_url']);
      if (url != null) {
        checksums = await _fetchChecksums(url);
      }
    }

    final parsed = PikoUpdateRelease.fromGitHubReleaseJson(
      selected,
      checksumsByFile: checksums,
    );
    return UpdateFetchResult(release: parsed, etag: responseEtag);
  }

  @override
  Future<String> downloadAndVerifyAsset({
    required PikoUpdateAsset asset,
    required Directory stagingDir,
    required void Function(double progress) onProgress,
    CancelToken? cancelToken,
  }) async {
    final uri = Uri.tryParse(asset.downloadUrl);
    if (uri == null || !isAllowedUpdateUrl(uri, owner: owner, repo: repo)) {
      throw const UpdateException(
        'Update download URL is not allowed.',
        code: 'disallowed_url',
      );
    }
    if (!asset.hasValidSha256) {
      throw const UpdateException(
        'Update package is missing a SHA-256 checksum.',
        code: 'missing_checksum',
      );
    }

    await stagingDir.create(recursive: true);
    final safeName = _sanitizeFileName(asset.fileName);
    final sep = Platform.pathSeparator;
    final finalPath = '${stagingDir.path}$sep$safeName';
    final partPath = '$finalPath.part';
    final partFile = File(partPath);
    final finalFile = File(finalPath);

    try {
      final response = await _dio.downloadUri(
        uri,
        partPath,
        cancelToken: cancelToken,
        deleteOnError: true,
        options: Options(
          headers: const <String, String>{
            'Accept': 'application/octet-stream',
            'User-Agent': 'Piko-Desktop-Updater',
          },
          receiveTimeout: const Duration(seconds: 120),
          validateStatus: (status) =>
              status != null && status >= 200 && status < 300,
        ),
        onReceiveProgress: (received, total) {
          final denominator = total > 0 ? total : asset.sizeBytes;
          if (denominator > 0) {
            onProgress((received / denominator).clamp(0.0, 1.0));
          }
        },
      );

      final realUri = response.realUri;
      if (!isAllowedUpdateUrl(realUri, owner: owner, repo: repo)) {
        await _deleteSilently(partFile);
        throw const UpdateException(
          'Update download redirected to an untrusted host.',
          code: 'disallowed_redirect',
        );
      }

      final digest = await sha256.bind(partFile.openRead()).first;
      final actualHash = digest.toString().toLowerCase();
      if (actualHash != asset.sha256.toLowerCase()) {
        await _deleteSilently(partFile);
        throw const UpdateException(
          'Update checksum verification failed.',
          code: 'checksum_mismatch',
        );
      }

      if (await finalFile.exists()) {
        await finalFile.delete();
      }
      await partFile.rename(finalPath);
      onProgress(1.0);
      return finalPath;
    } on DioException catch (err) {
      await _deleteSilently(partFile);
      if (err.type == DioExceptionType.cancel) rethrow;
      throw _mapDioError(err, action: 'download the update');
    } on UpdateException {
      await _deleteSilently(partFile);
      rethrow;
    } on Object {
      await _deleteSilently(partFile);
      throw const UpdateException(
        'Could not save the downloaded update package.',
        code: 'io_error',
      );
    }
  }

  @override
  void dispose() {
    if (_ownsDio) {
      _dio.close(force: true);
    }
  }

  Map<String, dynamic>? _selectLatestRelease(
    List<dynamic> releases, {
    required String channel,
  }) {
    final normalizedChannel = channel.toLowerCase();
    Map<String, dynamic>? best;
    var bestBuild = -1;
    DateTime? bestDate;

    for (final item in releases) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      if (map['draft'] == true) continue;

      final tag = (map['tag_name']?.toString() ?? '').trim();
      final isPrerelease = map['prerelease'] == true;
      final matchesChannel = normalizedChannel == 'alpha'
          ? (tag.toLowerCase().startsWith('alpha-') || isPrerelease)
          : !isPrerelease;
      if (!matchesChannel) continue;

      final build = PikoUpdateRelease.parseAlphaBuildNumber(tag);
      if (build <= 0) continue;

      final publishedRaw = map['published_at']?.toString();
      final publishedAt = publishedRaw != null
          ? DateTime.tryParse(publishedRaw)?.toUtc()
          : null;

      final isBetter =
          build > bestBuild ||
          (build == bestBuild &&
              publishedAt != null &&
              (bestDate == null || publishedAt.isAfter(bestDate)));
      if (isBetter) {
        best = map;
        bestBuild = build;
        bestDate = publishedAt;
      }
    }
    return best;
  }

  Uri? _validatedAssetUri(Object? rawUrl) {
    if (rawUrl is! String) return null;
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || !isAllowedUpdateUrl(uri, owner: owner, repo: repo)) {
      return null;
    }
    return uri;
  }

  Future<PikoUpdateRelease?> _fetchManifest(Uri url) async {
    try {
      final response = await _dio.getUri<dynamic>(
        url,
        options: Options(
          headers: const <String, String>{
            'Accept': 'application/json',
            'User-Agent': 'Piko-Desktop-Updater',
          },
          responseType: ResponseType.plain,
          receiveTimeout: const Duration(seconds: 20),
        ),
      );
      if (!isAllowedUpdateUrl(response.realUri, owner: owner, repo: repo)) {
        return null;
      }
      final raw = response.data;
      final decoded = raw is String ? jsonDecode(raw) : raw;
      if (decoded is Map) {
        return PikoUpdateRelease.fromManifestJson(
          Map<String, dynamic>.from(decoded),
        );
      }
    } on Object {
      // Fall back to release metadata + SHA256SUMS.txt.
    }
    return null;
  }

  Future<Map<String, String>> _fetchChecksums(Uri url) async {
    try {
      final response = await _dio.getUri<String>(
        url,
        options: Options(
          headers: const <String, String>{
            'Accept': 'text/plain',
            'User-Agent': 'Piko-Desktop-Updater',
          },
          responseType: ResponseType.plain,
          receiveTimeout: const Duration(seconds: 20),
        ),
      );
      if (!isAllowedUpdateUrl(response.realUri, owner: owner, repo: repo)) {
        return const <String, String>{};
      }
      final text = response.data;
      if (text == null) return const <String, String>{};
      return PikoUpdateRelease.parseSha256Sums(text);
    } on Object {
      return const <String, String>{};
    }
  }

  UpdateException _mapHttpStatus(int? status, {required String action}) {
    if (status == 403 || status == 429) {
      return const UpdateException(
        'GitHub rate limit reached. Try checking again in a few minutes.',
        code: 'rate_limited',
      );
    }
    return UpdateException(
      'Could not $action (HTTP ${status ?? 'error'}).',
      code: 'http_$status',
    );
  }

  UpdateException _mapDioError(DioException err, {required String action}) {
    final status = err.response?.statusCode;
    if (status == 403 || status == 429) {
      return const UpdateException(
        'GitHub rate limit reached. Try checking again in a few minutes.',
        code: 'rate_limited',
      );
    }
    if (err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.receiveTimeout ||
        err.type == DioExceptionType.sendTimeout) {
      return UpdateException(
        'Timed out while trying to $action.',
        code: 'timeout',
      );
    }
    return UpdateException(
      'Could not $action. Check your internet connection and try again.',
      code: 'network_error',
    );
  }

  String _sanitizeFileName(String raw) {
    final stripped = raw.split(RegExp(r'[/\\]')).last.trim();
    final safe = stripped.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return safe.isEmpty ? 'piko-update.zip' : safe;
  }

  Future<void> _deleteSilently(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } on Object {
      // Best-effort cleanup.
    }
  }
}

final updateRepositoryProvider = Provider<UpdateRepository>((ref) {
  final repo = GitHubUpdateRepository();
  ref.onDispose(repo.dispose);
  return repo;
});
