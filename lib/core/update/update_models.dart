import 'dart:io';

import 'package:flutter/foundation.dart';

/// Error thrown when checking, downloading, verifying, or installing an update.
class UpdateException implements Exception {
  const UpdateException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}

/// Supported desktop targets for Piko auto-updates.
enum PikoUpdatePlatform {
  macos('macos'),
  windowsX64('windows-x64'),
  linux('linux'),
  unsupported('unsupported');

  const PikoUpdatePlatform(this.manifestKey);
  final String manifestKey;

  static PikoUpdatePlatform current() {
    if (kIsWeb) return PikoUpdatePlatform.unsupported;
    try {
      if (Platform.isMacOS) return PikoUpdatePlatform.macos;
      if (Platform.isWindows) return PikoUpdatePlatform.windowsX64;
      if (Platform.isLinux) return PikoUpdatePlatform.linux;
    } on Object {
      return PikoUpdatePlatform.unsupported;
    }
    return PikoUpdatePlatform.unsupported;
  }
}

/// Whether the current installation can replace itself in place.
enum UpdateInstallEligibility {
  supported,
  devBuild,
  translocated,
  readOnlyVolume,
  notWritable,
  unsupportedPlatform;

  bool get canInstallInPlace => this == UpdateInstallEligibility.supported;

  String? get reason => switch (this) {
    UpdateInstallEligibility.supported => null,
    UpdateInstallEligibility.devBuild =>
      'Automatic in-place updates are disabled in development builds.',
    UpdateInstallEligibility.translocated =>
      'Move Piko.app into Applications and reopen it to enable automatic updates.',
    UpdateInstallEligibility.readOnlyVolume =>
      'Piko is running from a read-only volume. Copy it to Applications to update automatically.',
    UpdateInstallEligibility.notWritable =>
      'Piko does not have write permission to its install folder. Download the update manually.',
    UpdateInstallEligibility.unsupportedPlatform =>
      'In-place auto-updates are available on macOS, Windows, and Linux AppImage builds.',
  };
}

/// Downloadable archive entry for a specific platform inside a release.
@immutable
class PikoUpdateAsset {
  const PikoUpdateAsset({
    required this.fileName,
    required this.downloadUrl,
    required this.sha256,
    this.sizeBytes = 0,
  });

  final String fileName;
  final String downloadUrl;
  final String sha256;
  final int sizeBytes;

  bool get hasValidSha256 => RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(sha256);

  Map<String, dynamic> toJson() => <String, dynamic>{
    'fileName': fileName,
    'url': downloadUrl,
    'sha256': sha256,
    'sizeBytes': sizeBytes,
  };

  static PikoUpdateAsset? fromJson(Map<String, dynamic> json) {
    final fileName = _stringValue(json['fileName'] ?? json['name']);
    final url = _stringValue(json['url'] ?? json['browser_download_url']);
    if (fileName == null || url == null) return null;
    final sha = _stringValue(json['sha256'])?.toLowerCase() ?? '';
    final sizeRaw = json['sizeBytes'] ?? json['size'];
    final size = sizeRaw is num ? sizeRaw.toInt() : 0;
    return PikoUpdateAsset(
      fileName: fileName,
      downloadUrl: url,
      sha256: sha,
      sizeBytes: size,
    );
  }
}

/// Metadata describing an available or recently installed Piko release.
@immutable
class PikoUpdateRelease {
  const PikoUpdateRelease({
    required this.channel,
    required this.tag,
    required this.version,
    required this.buildNumber,
    this.commitSha = '',
    this.publishedAt,
    this.releaseUrl = '',
    this.notes = '',
    this.changes = const <String>[],
    this.platforms = const <String, PikoUpdateAsset>{},
  });

  final String channel;
  final String tag;
  final String version;
  final int buildNumber;
  final String commitSha;
  final DateTime? publishedAt;
  final String releaseUrl;
  final String notes;
  final List<String> changes;
  final Map<String, PikoUpdateAsset> platforms;

  String get shortCommit =>
      commitSha.length > 7 ? commitSha.substring(0, 7) : commitSha;

  String get displayTitle =>
      buildNumber > 0 ? 'Alpha · build $buildNumber' : tag;

  PikoUpdateAsset? assetFor(PikoUpdatePlatform platform) {
    final direct = platforms[platform.manifestKey];
    if (direct != null) return direct;
    if (platform == PikoUpdatePlatform.macos) {
      return platforms['macos-universal'] ??
          platforms['macos-arm64'] ??
          platforms['macos-intel'];
    }
    if (platform == PikoUpdatePlatform.linux) {
      return platforms['linux-appimage'] ?? platforms['linux'];
    }
    return null;
  }

  static int parseAlphaBuildNumber(String tag) {
    final match = RegExp(
      r'^alpha-(\d+)$',
      caseSensitive: false,
    ).firstMatch(tag.trim());
    if (match == null) return 0;
    return int.tryParse(match.group(1) ?? '') ?? 0;
  }

  static Map<String, String> parseSha256Sums(String raw) {
    final out = <String, String>{};
    final linePattern = RegExp(r'^([a-fA-F0-9]{64})\s+\*?(.+)$');
    for (final rawLine in raw.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final match = linePattern.firstMatch(line);
      if (match == null) continue;
      final hash = match.group(1)!.toLowerCase();
      var fileName = match.group(2)!.trim();
      if (fileName.startsWith('./')) {
        fileName = fileName.substring(2);
      }
      if (fileName.isNotEmpty) {
        out[fileName] = hash;
      }
    }
    return out;
  }

  static List<String> extractChangesFromNotes(String notes) {
    final changes = <String>[];
    final lines = notes.split(RegExp(r'\r?\n'));
    var inSection = false;
    for (final raw in lines) {
      final line = raw.trim();
      if (line.toLowerCase().startsWith("### what's changed")) {
        inSection = true;
        continue;
      }
      if (inSection && line.startsWith('### ')) {
        break;
      }
      if (inSection && (line.startsWith('- ') || line.startsWith('* '))) {
        final item = line.substring(2).trim();
        if (item.isNotEmpty) changes.add(item);
      }
    }
    return changes;
  }

  static String extractCommitShaFromNotes(String notes) {
    final patterns = <RegExp>[
      RegExp(r'commit/([a-fA-F0-9]{7,40})'),
      RegExp(r'commit\s+`([a-fA-F0-9]{7,40})`', caseSensitive: false),
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(notes);
      if (match != null) return match.group(1) ?? '';
    }
    return '';
  }

  static PikoUpdateRelease? fromManifestJson(Map<String, dynamic> json) {
    final tag = _stringValue(json['tag']);
    if (tag == null) return null;
    final buildNumberRaw = json['buildNumber'];
    final buildNumber = buildNumberRaw is num
        ? buildNumberRaw.toInt()
        : parseAlphaBuildNumber(tag);
    if (buildNumber <= 0) return null;
    final channel = _stringValue(json['channel']) ?? 'alpha';
    final version = _stringValue(json['version']) ?? '0.1.0-alpha.$buildNumber';
    final commitSha = _stringValue(json['commitSha']) ?? '';
    final publishedRaw = _stringValue(json['publishedAt']);
    final publishedAt = publishedRaw != null
        ? DateTime.tryParse(publishedRaw)?.toUtc()
        : null;
    final releaseUrl = _stringValue(json['releaseUrl']) ?? '';
    final notes = json['notes'] is String ? json['notes'] as String : '';
    final rawChanges = json['changes'];
    final changes = rawChanges is List
        ? rawChanges
              .whereType<String>()
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList(growable: false)
        : extractChangesFromNotes(notes);

    final platforms = <String, PikoUpdateAsset>{};
    final rawPlatforms = json['platforms'];
    if (rawPlatforms is Map) {
      rawPlatforms.forEach((key, value) {
        if (value is Map) {
          final parsed = PikoUpdateAsset.fromJson(
            Map<String, dynamic>.from(value),
          );
          if (parsed != null) {
            platforms[key.toString()] = parsed;
          }
        }
      });
    }

    return PikoUpdateRelease(
      channel: channel,
      tag: tag,
      version: version,
      buildNumber: buildNumber,
      commitSha: commitSha,
      publishedAt: publishedAt,
      releaseUrl: releaseUrl,
      notes: notes,
      changes: changes,
      platforms: platforms,
    );
  }

  static PikoUpdateRelease? fromGitHubReleaseJson(
    Map<String, dynamic> json, {
    Map<String, String> checksumsByFile = const <String, String>{},
  }) {
    final tag = _stringValue(json['tag_name']);
    if (tag == null) return null;
    final buildNumber = parseAlphaBuildNumber(tag);
    if (buildNumber <= 0) return null;

    final body = json['body'] is String ? json['body'] as String : '';
    final publishedRaw = _stringValue(json['published_at']);
    final publishedAt = publishedRaw != null
        ? DateTime.tryParse(publishedRaw)?.toUtc()
        : null;
    final htmlUrl = _stringValue(json['html_url']) ?? '';
    final commitSha = extractCommitShaFromNotes(body);
    final changes = extractChangesFromNotes(body);

    final platforms = <String, PikoUpdateAsset>{};
    final rawAssets = json['assets'];
    if (rawAssets is List) {
      for (final item in rawAssets) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final name = _stringValue(map['name']);
        final url = _stringValue(map['browser_download_url']);
        if (name == null || url == null) continue;
        final lower = name.toLowerCase();
        String? key;
        if (lower == 'piko-macos.zip') {
          key = 'macos';
        } else if (lower.startsWith('piko-macos') &&
            lower.endsWith('.zip') &&
            !platforms.containsKey('macos')) {
          key = 'macos';
        } else if (lower == 'piko-windows-x64.zip') {
          key = 'windows-x64';
        } else if (lower.startsWith('piko-linux') &&
            lower.endsWith('.appimage')) {
          key = 'linux-appimage';
        }
        if (key == null) continue;

        final shaFromDigest = _parseDigestSha256(map['digest']);
        final sha = (checksumsByFile[name] ?? shaFromDigest ?? '').toLowerCase();
        final size = map['size'] is num ? (map['size'] as num).toInt() : 0;
        platforms[key] = PikoUpdateAsset(
          fileName: name,
          downloadUrl: url,
          sha256: sha,
          sizeBytes: size,
        );
      }
    }

    return PikoUpdateRelease(
      channel: 'alpha',
      tag: tag,
      version: '0.1.0-alpha.$buildNumber',
      buildNumber: buildNumber,
      commitSha: commitSha,
      publishedAt: publishedAt,
      releaseUrl: htmlUrl,
      notes: body,
      changes: changes,
      platforms: platforms,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'channel': channel,
    'tag': tag,
    'version': version,
    'buildNumber': buildNumber,
    'commitSha': commitSha,
    'publishedAt': publishedAt?.toUtc().toIso8601String(),
    'releaseUrl': releaseUrl,
    'notes': notes,
    'changes': changes,
    'platforms': <String, dynamic>{
      for (final entry in platforms.entries) entry.key: entry.value.toJson(),
    },
  };

  static PikoUpdateRelease? fromJson(Map<String, dynamic> json) =>
      fromManifestJson(json);

  static String? _parseDigestSha256(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    if (trimmed.toLowerCase().startsWith('sha256:')) {
      final candidate = trimmed.substring(7).trim();
      if (RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(candidate)) {
        return candidate.toLowerCase();
      }
    }
    return null;
  }
}

/// Verified and extracted update package ready to replace the current app.
@immutable
class StagedUpdate {
  const StagedUpdate({
    required this.release,
    required this.archivePath,
    required this.stagedAppPath,
    required this.stagingDir,
    required this.verifiedSha256,
  });

  final PikoUpdateRelease release;
  final String archivePath;
  final String stagedAppPath;
  final String stagingDir;
  final String verifiedSha256;
}

/// Result of checking GitHub Releases for an update.
@immutable
class UpdateFetchResult {
  const UpdateFetchResult({
    this.release,
    this.etag,
    this.notModified = false,
  });

  final PikoUpdateRelease? release;
  final String? etag;
  final bool notModified;
}

String? _stringValue(Object? raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}
