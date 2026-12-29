import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'session_models.dart';

/// Persistence interface for Yapin' sessions and the anonymous device ID used
/// by `rpc("note_device", { p_dev })`.
abstract class SessionStorage {
  Future<YapinSession?> readSession();
  Future<void> writeSession(YapinSession session);
  Future<void> clearSession();
  Future<String> readOrCreateDeviceId();

  /// Generates a random device identifier matching Yapin's format
  /// (`d_<32 lowercase hex chars>`, validated against `^[A-Za-z0-9_-]{16,64}$`).
  static String generateDeviceId([Random? random]) {
    final rng = random ?? Random.secure();
    final buffer = StringBuffer('d_');
    for (var i = 0; i < 16; i++) {
      buffer.write(rng.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}

/// Default desktop storage backed by `SharedPreferences`.
///
/// Uses `SharedPreferences` so unsigned local macOS debug builds run cleanly
/// without Keychain prompt issues; swap to Keychain / `flutter_secure_storage`
/// once the desktop bundle is code-signed for distribution.
class SharedPrefsSessionStorage implements SessionStorage {
  SharedPrefsSessionStorage({this._prefs});

  static const String _sessionKey = 'piko:session:v1';
  static const String _deviceIdKey = 'piko:device_id:v1';

  SharedPreferences? _prefs;

  Future<SharedPreferences> _instance() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  @override
  Future<YapinSession?> readSession() async {
    final prefs = await _instance();
    final raw = prefs.getString(_sessionKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw);
      if (map is! Map) return null;
      return YapinSession.fromJson(Map<String, dynamic>.from(map));
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  @override
  Future<void> writeSession(YapinSession session) async {
    final prefs = await _instance();
    await prefs.setString(_sessionKey, jsonEncode(session.toJson()));
  }

  @override
  Future<void> clearSession() async {
    final prefs = await _instance();
    await prefs.remove(_sessionKey);
  }

  @override
  Future<String> readOrCreateDeviceId() async {
    final prefs = await _instance();
    final existing = prefs.getString(_deviceIdKey);
    if (existing != null &&
        RegExp(r'^[A-Za-z0-9_-]{16,64}$').hasMatch(existing)) {
      return existing;
    }
    final created = SessionStorage.generateDeviceId();
    await prefs.setString(_deviceIdKey, created);
    return created;
  }
}

/// Pure in-memory [SessionStorage] implementation for unit and widget tests.
class InMemorySessionStorage implements SessionStorage {
  InMemorySessionStorage({YapinSession? initialSession, this._deviceId})
      : _session = initialSession;

  YapinSession? _session;
  String? _deviceId;

  @override
  Future<YapinSession?> readSession() async => _session;

  @override
  Future<void> writeSession(YapinSession session) async {
    _session = session;
  }

  @override
  Future<void> clearSession() async {
    _session = null;
  }

  @override
  Future<String> readOrCreateDeviceId() async {
    return _deviceId ??= SessionStorage.generateDeviceId();
  }
}
