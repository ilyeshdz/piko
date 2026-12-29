import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

  PikoCacheStore({Directory? directory})
    : _directory = directory ?? _defaultCacheDirectory(),
      _inMemoryOnly = false;

  PikoCacheStore.inMemory() : _directory = null, _inMemoryOnly = true;

  final Directory? _directory;
  final bool _inMemoryOnly;

  Map<String, Map<String, dynamic>>? _profiles;
  Map<String, Map<String, dynamic>>? _emojis;
  Future<Map<String, Map<String, dynamic>>>? _profilesLoadFuture;
  Future<Map<String, Map<String, dynamic>>>? _emojisLoadFuture;
  Future<void> _writeChain = Future<void>.value();
  final Map<String, _CacheWriteJob> _writeJobs = <String, _CacheWriteJob>{};
  int _tmpCounter = 0;
  final Map<String, Map<String, dynamic>> _bootstraps =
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
    final raw = await _loadProfilesMap();
    final out = <String, YapinProfile>{};
    raw.forEach((id, map) {
      final profile = YapinProfile.fromJson(map);
      if (profile.id.isNotEmpty) {
        out[profile.id] = profile;
      }
    });
    return out;
  }

  Future<void> putProfileMaps(Iterable<Map<String, dynamic>> profiles) async {
    final map = await _loadProfilesMap();
    var changed = false;
    for (final raw in profiles) {
      final id = raw['id']?.toString();
      if (id == null || id.isEmpty) continue;
      map.remove(id);
      map[id] = Map<String, dynamic>.from(raw);
      changed = true;
    }
    _trimOldest(map, maxCachedProfiles);
    if (changed) {
      await _writeJsonFile('profiles.json', map);
    }
  }

  Future<void> putProfiles(Iterable<YapinProfile> profiles) async {
    await putProfileMaps(profiles.map((p) => p.toCacheJson()));
  }

  Future<Map<String, Map<String, dynamic>>> getCachedEmojiMaps() async {
    final raw = await _loadEmojisMap();
    return Map<String, Map<String, dynamic>>.from(raw);
  }

  Future<void> putEmojiMaps(Iterable<Map<String, dynamic>> emojis) async {
    final map = await _loadEmojisMap();
    var changed = false;
    for (final raw in emojis) {
      final id = raw['id']?.toString();
      if (id == null || id.isEmpty) continue;
      map.remove(id);
      map[id] = Map<String, dynamic>.from(raw);
      changed = true;
    }
    _trimOldest(map, maxCachedEmojis);
    if (changed) {
      await _writeJsonFile('emojis.json', map);
    }
  }

  void _trimOldest(Map<String, Map<String, dynamic>> map, int maxEntries) {
    while (map.length > maxEntries) {
      map.remove(map.keys.first);
    }
  }

  Future<Map<String, dynamic>?> getBootstrapSnapshot(String userId) async {
    if (userId.isEmpty) return null;
    final cached = _bootstraps[userId];
    if (cached != null) return cached;
    final data = await _readJsonFile('bootstrap_${_safeName(userId)}.json');
    if (data is Map) {
      final typed = Map<String, dynamic>.from(data);
      _bootstraps[userId] = typed;
      return typed;
    }
    return null;
  }

  Future<void> putBootstrapSnapshot(
    String userId,
    Map<String, dynamic> payload,
  ) async {
    if (userId.isEmpty) return;
    _bootstraps[userId] = payload;
    await _writeJsonFile('bootstrap_${_safeName(userId)}.json', payload);
  }

  Future<PikoCacheStats> getStats() async {
    final profiles = await _loadProfilesMap();
    final emojis = await _loadEmojisMap();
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
    await _writeChain;
    _profiles = <String, Map<String, dynamic>>{};
    _emojis = <String, Map<String, dynamic>>{};
    _profilesLoadFuture = null;
    _emojisLoadFuture = null;
    _bootstraps.clear();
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

  Future<Map<String, Map<String, dynamic>>> _loadProfilesMap() {
    if (_profiles != null) {
      return Future<Map<String, Map<String, dynamic>>>.value(_profiles!);
    }
    final pending = _profilesLoadFuture;
    if (pending != null) return pending;
    final future = () async {
      final loaded = await _readJsonFile('profiles.json');
      final map = <String, Map<String, dynamic>>{};
      if (loaded is Map) {
        loaded.forEach((key, value) {
          if (value is Map) {
            map[key.toString()] = Map<String, dynamic>.from(value);
          }
        });
      }
      _profiles = map;
      _profilesLoadFuture = null;
      return map;
    }();
    _profilesLoadFuture = future;
    return future;
  }

  Future<Map<String, Map<String, dynamic>>> _loadEmojisMap() {
    if (_emojis != null) {
      return Future<Map<String, Map<String, dynamic>>>.value(_emojis!);
    }
    final pending = _emojisLoadFuture;
    if (pending != null) return pending;
    final future = () async {
      final loaded = await _readJsonFile('emojis.json');
      final map = <String, Map<String, dynamic>>{};
      if (loaded is Map) {
        loaded.forEach((key, value) {
          if (value is Map) {
            map[key.toString()] = Map<String, dynamic>.from(value);
          }
        });
      }
      _emojis = map;
      _emojisLoadFuture = null;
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
      return jsonDecode(content);
    } on Object {
      return null;
    }
  }

  Future<void> _writeJsonFile(String name, Object data) {
    if (_inMemoryOnly || _directory == null) return Future<void>.value();
    // Coalesce rapid updates (e.g. profile hydration chunks) into one in-flight
    // write loop that always serializes the latest snapshot once per burst.
    final existing = _writeJobs[name];
    if (existing != null) {
      existing.data = data;
      existing.dirty = true;
      return existing.done;
    }
    final job = _CacheWriteJob(data);
    _writeJobs[name] = job;
    job.done = _enqueueWrite(() async {
      try {
        while (true) {
          job.dirty = false;
          final encoded = jsonEncode(job.data);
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
  _CacheWriteJob(this.data);

  Object data;
  bool dirty = false;
  Future<void> done = Future<void>.value();
}

final pikoCacheStoreProvider = Provider<PikoCacheStore>(
  (ref) => PikoCacheStore(),
);
