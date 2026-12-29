import 'dart:convert';
import 'dart:io';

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

  PikoCacheStore.inMemory()
      : _directory = null,
        _inMemoryOnly = true;

  final Directory? _directory;
  final bool _inMemoryOnly;

  Map<String, Map<String, dynamic>>? _profiles;
  Map<String, Map<String, dynamic>>? _emojis;
  final Map<String, Map<String, dynamic>> _bootstraps =
      <String, Map<String, dynamic>>{};

  static Directory? _defaultCacheDirectory() {
    try {
      final home = Platform.environment['HOME'];
      if (home == null || home.isEmpty) return null;
      if (Platform.isMacOS) {
        return Directory('$home/Library/Application Support/Piko/cache');
      }
      if (Platform.isLinux) {
        return Directory('$home/.cache/piko');
      }
      if (Platform.isWindows) {
        final appData = Platform.environment['LOCALAPPDATA'];
        if (appData != null && appData.isNotEmpty) {
          return Directory('$appData\\Piko\\cache');
        }
      }
    } on Object {
      return null;
    }
    return null;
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
    _profiles = <String, Map<String, dynamic>>{};
    _emojis = <String, Map<String, dynamic>>{};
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

  Future<Map<String, Map<String, dynamic>>> _loadProfilesMap() async {
    if (_profiles != null) return _profiles!;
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
    return map;
  }

  Future<Map<String, Map<String, dynamic>>> _loadEmojisMap() async {
    if (_emojis != null) return _emojis!;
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
    return map;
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

  Future<void> _writeJsonFile(String name, Object data) async {
    if (_inMemoryOnly || _directory == null) return;
    try {
      if (!await _directory.exists()) {
        await _directory.create(recursive: true);
      }
      final file = File('${_directory.path}${Platform.pathSeparator}$name');
      await file.writeAsString(jsonEncode(data), flush: false);
    } on Object {
      // Ignore write failures so UX is never disrupted.
    }
  }

  String _safeName(String raw) {
    return raw.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
  }
}

final pikoCacheStoreProvider = Provider<PikoCacheStore>(
  (ref) => PikoCacheStore(),
);
