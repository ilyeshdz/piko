import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'update_models.dart';

/// Immutable build metadata embedded at release time via `--dart-define`.
@immutable
class PikoBuildInfo {
  const PikoBuildInfo({
    required this.channel,
    required this.version,
    required this.buildNumber,
    required this.releaseTag,
    required this.commitSha,
    required this.isDebug,
  });

  factory PikoBuildInfo.current() {
    return const PikoBuildInfo(
      channel: String.fromEnvironment(
        'PIKO_BUILD_CHANNEL',
        defaultValue: 'alpha',
      ),
      version: String.fromEnvironment(
        'PIKO_BUILD_VERSION',
        defaultValue: '0.1.0-dev',
      ),
      buildNumber: int.fromEnvironment('PIKO_BUILD_NUMBER', defaultValue: 0),
      releaseTag: String.fromEnvironment('PIKO_RELEASE_TAG', defaultValue: ''),
      commitSha: String.fromEnvironment('PIKO_COMMIT_SHA', defaultValue: ''),
      isDebug: kDebugMode,
    );
  }

  final String channel;
  final String version;
  final int buildNumber;
  final String releaseTag;
  final String commitSha;
  final bool isDebug;

  bool get isDevBuild => isDebug || buildNumber <= 0;

  String get shortCommit =>
      commitSha.length > 7 ? commitSha.substring(0, 7) : commitSha;

  String get displayVersion =>
      buildNumber > 0 ? 'Alpha · build $buildNumber' : 'Alpha · dev';

  String get fullVersionLabel {
    if (buildNumber > 0 && shortCommit.isNotEmpty) {
      return '$version ($shortCommit)';
    }
    return version;
  }

  bool isCandidateNewer({
    required int candidateBuildNumber,
    String? candidateTag,
  }) {
    final effectiveBuild = candidateBuildNumber > 0
        ? candidateBuildNumber
        : PikoUpdateRelease.parseAlphaBuildNumber(candidateTag ?? '');
    return effectiveBuild > 0 && effectiveBuild > buildNumber;
  }
}

final pikoBuildInfoProvider = Provider<PikoBuildInfo>(
  (ref) => PikoBuildInfo.current(),
);
