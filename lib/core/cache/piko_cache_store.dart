import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/emoji.dart';
import '../models/profile.dart';

class PikoCacheStats {
  const PikoCacheStats({
    required this.profileCount,
    required this.emojiCount,
    required this.bytesOnDisk,
  });

  final int profileCount;
  final int emojiCount;
  final int bytesOnDisk;

  String get formattedSize => formatBytes(bytesOnDisk);

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
}

/// Lightweight JSON-backed disk cache (with an in-memory mode for tests)
/// storing profiles, custom emojis, and raw bootstrap snapshots so Piko starts
/// quickly and avoids redundant RPC lookups.
class PikoCacheStore {
  static const int maxCachedProfiles = 2000;
  static const int maxCachedEmojis = 1000;
  static const Duration idleReleaseDelay = Duration(seconds: 12);

  PikoCacheStore({Directory? directory})
    : _directory = directory ?? _defaultCacheDirectory(),
      _inMemoryOnly = false;

  PikoCacheStore.inMemory() : _directory = null, _inMemoryOnly = true;

  final Directory? _directory;
  final bool _inMemoryOnly;

  // Keep typed models instead of the raw decoded JSON maps so cached entries
  // share a single representation with the workspace state. Disk-backed stores
  // release these mirrors after idle periods or memory pressure.
  Map<String, YapinProfile>? _profiles;
  Map<String, YapinEmoji>? _emojis;
  Future<Map<String, YapinProfile>>? _profilesLoadFuture;
  Future<Map<String, YapinEmoji>>? _emojisLoadFuture;
  Timer? _idleReleaseTimer;
  Future<void> _writeChain = Future<void>.value();
  final Map<String, _CacheWriteJob> _writeJobs = <String, _CacheWriteJob>{};
  int _tmpCounter = 0;

  @visibleForTesting
  bool get hasInMemoryMirrors => _profiles != null || _emojis != null;

  /// Releases disk-backed in-memory profile/emoji mirrors immediately when no
  /// write job is pending. No-op in in-memory mode.
  void releaseInMemoryCache() {
    if (_inMemoryOnly) return;
    _idleReleaseTimer?.cancel();
    _idleReleaseTimer = null;
    if (_writeJobs.isNotEmpty ||
        _profilesLoadFuture != null ||
        _emojisLoadFuture != null) {
      return;
    }
    _profiles = null;
    _emojis = null;
  }

  void _scheduleIdleRelease() {
    if (_inMemoryOnly) return;
    _idleReleaseTimer?.cancel();
    _idleReleaseTimer = Timer(idleReleaseDelay, () {
      _idleReleaseTimer = null;
      releaseInMemoryCache();
    });
  }

  void dispose() {
    _idleReleaseTimer?.cancel();
    _idleReleaseTimer = null;
  }
  // Retained only in in-memory mode (used by tests) so disk-backed sessions
  // never hold duplicate raw bootstrap JSON maps in RAM after startup.
  final Map<String, Map<String, dynamic>> _inMemoryBootstraps =
      <String, Map<String, dynamic>>{};

  @visibleForTesting
  static Directory? resolveDefaultCacheDirectory({
    required bool isMacOS,
    required bool isLinux,
    required bool isWindows,
    required Map<String, String> env,
  }) {
    if (isWindows) {
      final localAppData = env['LOCALAPPDATA'];
      if (localAppData != null && localAppData.isNotEmpty) {
        return Directory('$localAppData\\Piko\\cache');
      }
      final userProfile = env['USERPROFILE'];
      if (userProfile != null && userProfile.isNotEmpty) {
        return Directory('$userProfile\\AppData\\Local\\Piko\\cache');
      }
      return null;
    }
    if (isMacOS) {
      final home = env['HOME'];
      if (home == null || home.isEmpty) return null;
      return Directory('$home/Library/Application Support/Piko/cache');
    }
    if (isLinux) {
      final xdg = env['XDG_CACHE_HOME'];
      if (xdg != null && xdg.isNotEmpty) {
        return Directory('$xdg/piko');
      }
      final home = env['HOME'];
      if (home == null || home.isEmpty) return null;
      return Directory('$home/.cache/piko');
    }
    return null;
  }

  static Directory? _defaultCacheDirectory() {
    try {
      return resolveDefaultCacheDirectory(
        isMacOS: Platform.isMacOS,
        isLinux: Platform.isLinux,
        isWindows: Platform.isWindows,
        env: Platform.environment,
      );
    } on Object {
      return null;
    }
  }

  Future<Map<String, YapinProfile>> getCachedProfiles() async {
    final profiles = await _loadProfiles();
    return Map<String, YapinProfile>.from(profiles);
  }

  Future<void> putProfileMaps(Iterable<Map<String, dynamic>> profiles) async {
    final map = await _loadProfiles();
    var changed = false;
    for (final raw in profiles) {
      final id = raw['id']?.toString();
      if (id == null || id.isEmpty) continue;
      map.remove(id);
      map[id] = YapinProfile.fromJson(Map<String, dynamic>.from(raw));
      changed = true;
    }
    _trimOldest(map, maxCachedProfiles);
    if (changed) {
      await _writeJsonFile('profiles.json', _encodeProfiles);
    }
  }

  Future<void> putProfiles(Iterable<YapinProfile> profiles) async {
    final map = await _loadProfiles();
    var changed = false;
    for (final profile in profiles) {
      if (profile.id.isEmpty) continue;
      map.remove(profile.id);
      map[profile.id] = profile;
      changed = true;
    }
    _trimOldest(map, maxCachedProfiles);
    if (changed) {
      await _writeJsonFile('profiles.json', _encodeProfiles);
    }
  }

  Future<Map<String, YapinEmoji>> getCachedEmojis() async {
    final emojis = await _loadEmojis();
    return Map<String, YapinEmoji>.from(emojis);
  }

  Future<Map<String, Map<String, dynamic>>> getCachedEmojiMaps() async {
    final emojis = await _loadEmojis();
    return <String, Map<String, dynamic>>{
      for (final entry in emojis.entries) entry.key: entry.value.toCacheJson(),
    };
  }

  Future<void> putEmojiMaps(Iterable<Map<String, dynamic>> emojis) async {
    final map = await _loadEmojis();
    var changed = false;
    for (final raw in emojis) {
      final id = raw['id']?.toString();
      if (id == null || id.isEmpty) continue;
      final emoji = YapinEmoji.fromJson(Map<String, dynamic>.from(raw));
      if (emoji.id.isEmpty) continue;
      map.remove(id);
      map[id] = emoji;
      changed = true;
    }
    _trimOldest(map, maxCachedEmojis);
    if (changed) {
      await _writeJsonFile('emojis.json', _encodeEmojis);
    }
  }

  Future<String> _encodeProfiles() async {
    final map = <String, dynamic>{
      for (final entry in (_profiles ?? const <String, YapinProfile>{}).entries)
        entry.key: entry.value.toCacheJson(),
    };
    return _encodeJson(map, offload: map.length > 200);
  }

  Future<String> _encodeEmojis() async {
    final map = <String, dynamic>{
      for (final entry in (_emojis ?? const <String, YapinEmoji>{}).entries)
        entry.key: entry.value.toCacheJson(),
    };
    return _encodeJson(map, offload: map.length > 200);
  }

  Future<String> _encodeJson(
    Map<String, dynamic> data, {
    required bool offload,
  }) async {
    if (!offload) return jsonEncode(data);
    try {
      return await Isolate.run(() => jsonEncode(data));
    } on ArgumentError {
      return jsonEncode(data);
    }
  }

  void _trimOldest<T>(Map<String, T> map, int maxEntries) {
    while (map.length > maxEntries) {
      map.remove(map.keys.first);
    }
  }

  Future<Map<String, dynamic>?> getBootstrapSnapshot(String userId) async {
    if (userId.isEmpty) return null;
    if (_inMemoryOnly) return _inMemoryBootstraps[userId];
    final data = await _readJsonFile('bootstrap_${_safeName(userId)}.json');
    if (data is Map) {
      return Map<String, dynamic>.from(data);
    }
    return null;
  }

  Future<void> putBootstrapSnapshot(
    String userId,
    Map<String, dynamic> payload,
  ) async {
    if (userId.isEmpty) return;
    if (_inMemoryOnly) {
      _inMemoryBootstraps[userId] = payload;
      return;
    }
    await _writeJsonFile(
      'bootstrap_${_safeName(userId)}.json',
      () => _encodeJson(payload, offload: true),
    );
  }

  Future<PikoCacheStats> getStats() async {
    final profiles = await _loadProfiles();
    final emojis = await _loadEmojis();
    var bytes = 0;
    if (!_inMemoryOnly && _directory != null) {
      try {
        if (await _directory.exists()) {
          await for (final entity in _directory.list(followLinks: false)) {
            if (entity is File) {
              bytes += await entity.length();
            }
          }
        }
      } on Object {
        // Ignore stat failures.
      }
    }
    return PikoCacheStats(
      profileCount: profiles.length,
      emojiCount: emojis.length,
      bytesOnDisk: bytes,
    );
  }

  Future<void> clearAll() async {
    _idleReleaseTimer?.cancel();
    _idleReleaseTimer = null;
    await _writeChain;
    _profiles = <String, YapinProfile>{};
    _emojis = <String, YapinEmoji>{};
    _profilesLoadFuture = null;
    _emojisLoadFuture = null;
    _inMemoryBootstraps.clear();
    if (!_inMemoryOnly && _directory != null) {
      try {
        if (await _directory.exists()) {
          await _directory.delete(recursive: true);
        }
      } on Object {
        // Ignore cleanup failures.
      }
    }
  }

  Future<Map<String, YapinProfile>> _loadProfiles() {
    if (_profiles != null) {
      _scheduleIdleRelease();
      return Future<Map<String, YapinProfile>>.value(_profiles!);
    }
    final pending = _profilesLoadFuture;
    if (pending != null) return pending;
    final future = () async {
      final loaded = await _readJsonFile('profiles.json');
      final map = <String, YapinProfile>{};
      if (loaded is Map) {
        loaded.forEach((key, value) {
          if (value is Map) {
            final profile = YapinProfile.fromJson(
              Map<String, dynamic>.from(value),
            );
            if (profile.id.isNotEmpty) {
              map[profile.id] = profile;
            }
          }
        });
      }
      _profiles = map;
      _profilesLoadFuture = null;
      _scheduleIdleRelease();
      return map;
    }();
    _profilesLoadFuture = future;
    return future;
  }

  Future<Map<String, YapinEmoji>> _loadEmojis() {
    if (_emojis != null) {
      _scheduleIdleRelease();
      return Future<Map<String, YapinEmoji>>.value(_emojis!);
    }
    final pending = _emojisLoadFuture;
    if (pending != null) return pending;
    final future = () async {
      final loaded = await _readJsonFile('emojis.json');
      final map = <String, YapinEmoji>{};
      if (loaded is Map) {
        loaded.forEach((key, value) {
          if (value is Map) {
            final emoji = YapinEmoji.fromJson(Map<String, dynamic>.from(value));
            if (emoji.id.isNotEmpty) {
              map[emoji.id] = emoji;
            }
          }
        });
      }
      _emojis = map;
      _emojisLoadFuture = null;
      _scheduleIdleRelease();
      return map;
    }();
    _emojisLoadFuture = future;
    return future;
  }

  Future<dynamic> _readJsonFile(String name) async {
    if (_inMemoryOnly || _directory == null) return null;
    try {
      final file = File('${_directory.path}${Platform.pathSeparator}$name');
      if (!await file.exists()) return null;
      final content = await file.readAsString();
      if (content.length > 32768) {
        return await Isolate.run(() => jsonDecode(content));
      }
      return jsonDecode(content);
    } on Object {
      return null;
    }
  }

  Future<void> _writeJsonFile(String name, Future<String> Function() encode) {
    if (_inMemoryOnly || _directory == null) return Future<void>.value();
    // Coalesce rapid updates (e.g. profile hydration chunks) into one in-flight
    // write loop that always serializes the latest snapshot once per burst.
    final existing = _writeJobs[name];
    if (existing != null) {
      existing.encode = encode;
      existing.dirty = true;
      return existing.done;
    }
    final job = _CacheWriteJob(encode);
    _writeJobs[name] = job;
    job.done = _enqueueWrite(() async {
      try {
        while (true) {
          job.dirty = false;
          final encoded = await job.encode();
          try {
            if (!await _directory.exists()) {
              await _directory.create(recursive: true);
            }
            final target = File(
              '${_directory.path}${Platform.pathSeparator}$name',
            );
            final tmp = File(
              '${_directory.path}${Platform.pathSeparator}$name.tmp.${++_tmpCounter}',
            );
            await tmp.writeAsString(encoded, flush: true);
            try {
              await tmp.rename(target.path);
            } on FileSystemException {
              if (await tmp.exists()) {
                await tmp.copy(target.path);
                await tmp.delete();
              }
            }
          } on Object {
            // Ignore write failures so UX is never disrupted.
          }
          if (!job.dirty) break;
        }
      } finally {
        _writeJobs.remove(name);
        if (_writeJobs.isEmpty) {
          _scheduleIdleRelease();
        }
      }
    });
    return job.done;
  }

  Future<void> _enqueueWrite(Future<void> Function() task) {
    final next = _writeChain.then((_) => task()).catchError((_) {});
    _writeChain = next;
    return next;
  }

  String _safeName(String raw) {
    return raw.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
  }
}

class _CacheWriteJob {
  _CacheWriteJob(this.encode);

  Future<String> Function() encode;
  bool dirty = false;
  Future<void> done = Future<void>.value();
}

final pikoCacheStoreProvider = Provider<PikoCacheStore>((ref) {
  final store = PikoCacheStore();
  ref.onDispose(store.dispose);
  return store;
});
