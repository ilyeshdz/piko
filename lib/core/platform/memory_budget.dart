import 'dart:io';

import 'package:flutter/foundation.dart';

/// Adaptive memory tier chosen from reported physical RAM.
enum PikoMemoryTier { low, balanced, standard }

/// Runtime cache limits applied to image, Skia GPU, SVG, and workspace stores.
@immutable
class PikoMemoryBudget {
  const PikoMemoryBudget({
    required this.tier,
    this.physicalMemoryBytes,
    required this.imageCacheMaxEntries,
    required this.imageCacheMaxBytes,
    required this.skiaActiveMaxBytes,
    required this.skiaBackgroundMaxBytes,
    required this.svgMaxEntries,
    required this.svgMaxBytes,
    required this.maxCachedChannels,
    required this.maxMessagesPerInactiveChannel,
    required this.maxRetainedServerMemberLists,
    required this.maxRetainedProfiles,
    required this.profilePruneSlack,
    required this.maxInviteCards,
  });

  static const int _gib = 1024 * 1024 * 1024;
  static const int _mib = 1024 * 1024;

  static const PikoMemoryBudget low = PikoMemoryBudget(
    tier: PikoMemoryTier.low,
    imageCacheMaxEntries: 32,
    imageCacheMaxBytes: 5 * _mib,
    skiaActiveMaxBytes: 8 * _mib,
    skiaBackgroundMaxBytes: 2 * _mib,
    svgMaxEntries: 48,
    svgMaxBytes: 2 * _mib,
    maxCachedChannels: 4,
    maxMessagesPerInactiveChannel: 50,
    maxRetainedServerMemberLists: 2,
    maxRetainedProfiles: 600,
    profilePruneSlack: 100,
    maxInviteCards: 10,
  );

  static const PikoMemoryBudget balanced = PikoMemoryBudget(
    tier: PikoMemoryTier.balanced,
    imageCacheMaxEntries: 48,
    imageCacheMaxBytes: 8 * _mib,
    skiaActiveMaxBytes: 12 * _mib,
    skiaBackgroundMaxBytes: 3 * _mib,
    svgMaxEntries: 64,
    svgMaxBytes: 3 * _mib,
    maxCachedChannels: 6,
    maxMessagesPerInactiveChannel: 60,
    maxRetainedServerMemberLists: 3,
    maxRetainedProfiles: 800,
    profilePruneSlack: 150,
    maxInviteCards: 12,
  );

  static const PikoMemoryBudget standard = PikoMemoryBudget(
    tier: PikoMemoryTier.standard,
    imageCacheMaxEntries: 56,
    imageCacheMaxBytes: 8 * _mib,
    skiaActiveMaxBytes: 12 * _mib,
    skiaBackgroundMaxBytes: 3 * _mib,
    svgMaxEntries: 80,
    svgMaxBytes: 3 * _mib,
    maxCachedChannels: 6,
    maxMessagesPerInactiveChannel: 60,
    maxRetainedServerMemberLists: 3,
    maxRetainedProfiles: 900,
    profilePruneSlack: 150,
    maxInviteCards: 16,
  );

  final PikoMemoryTier tier;
  final int? physicalMemoryBytes;
  final int imageCacheMaxEntries;
  final int imageCacheMaxBytes;
  final int skiaActiveMaxBytes;
  final int skiaBackgroundMaxBytes;
  final int svgMaxEntries;
  final int svgMaxBytes;
  final int maxCachedChannels;
  final int maxMessagesPerInactiveChannel;
  final int maxRetainedServerMemberLists;
  final int maxRetainedProfiles;
  final int profilePruneSlack;
  final int maxInviteCards;

  factory PikoMemoryBudget.forPhysicalMemoryBytes(int? bytes) {
    final base = (bytes != null && bytes > 0 && bytes <= 4 * _gib)
        ? low
        : (bytes == null || bytes <= 8 * _gib)
        ? balanced
        : standard;
    return PikoMemoryBudget(
      tier: base.tier,
      physicalMemoryBytes: bytes,
      imageCacheMaxEntries: base.imageCacheMaxEntries,
      imageCacheMaxBytes: base.imageCacheMaxBytes,
      skiaActiveMaxBytes: base.skiaActiveMaxBytes,
      skiaBackgroundMaxBytes: base.skiaBackgroundMaxBytes,
      svgMaxEntries: base.svgMaxEntries,
      svgMaxBytes: base.svgMaxBytes,
      maxCachedChannels: base.maxCachedChannels,
      maxMessagesPerInactiveChannel: base.maxMessagesPerInactiveChannel,
      maxRetainedServerMemberLists: base.maxRetainedServerMemberLists,
      maxRetainedProfiles: base.maxRetainedProfiles,
      profilePruneSlack: base.profilePruneSlack,
      maxInviteCards: base.maxInviteCards,
    );
  }

  /// Parses `MemTotal` from Linux `/proc/meminfo` when a native bridge is
  /// unavailable. Returns `null` on non-Linux hosts or read errors.
  static int? detectLinuxPhysicalMemoryBytes({
    String path = '/proc/meminfo',
    bool? isLinuxOverride,
  }) {
    final onLinux = isLinuxOverride ?? (!kIsWeb && Platform.isLinux);
    if (!onLinux) return null;
    try {
      final contents = File(path).readAsStringSync();
      return parseProcMeminfoTotalBytes(contents);
    } on Object {
      return null;
    }
  }

  @visibleForTesting
  static int? parseProcMeminfoTotalBytes(String contents) {
    final match = RegExp(
      r'^MemTotal:\s+(\d+)\s*kB',
      multiLine: true,
    ).firstMatch(contents);
    if (match == null) return null;
    final kb = int.tryParse(match.group(1)!);
    if (kb == null || kb <= 0) return null;
    return kb * 1024;
  }
}
