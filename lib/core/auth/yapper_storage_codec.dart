import 'dart:convert';

import '../config/yapin_endpoints.dart';
import 'session_models.dart';

/// Codec for Yapin's obfuscated browser `localStorage` session format
/// (`yp:1n00fw`) and fallback Supabase key
/// (`sb-dnfkuqzddwvtdojzgmdm-auth-token`).
abstract final class YapperStorageCodec {
  /// Reverses Yapin's inline script transformation:
  /// `decodeURIComponent(escape(atob(s.split('').reverse().join(''))))`
  /// followed by UTF-16 code unit XOR with `'yapper·v1'`.
  static String decodeObfuscated(
    String encoded, {
    String key = YapinEndpoints.xorKey,
  }) {
    if (encoded.isEmpty) {
      throw const FormatException('Encoded session string is empty.');
    }
    if (key.isEmpty) {
      throw const FormatException('XOR key must not be empty.');
    }

    final reversed = String.fromCharCodes(encoded.codeUnits.reversed);
    final bytes = base64.decode(reversed);
    final decoded = utf8.decode(bytes);

    final out = List<int>.filled(decoded.length, 0);
    for (var i = 0; i < decoded.length; i++) {
      out[i] = decoded.codeUnitAt(i) ^ key.codeUnitAt(i % key.length);
    }
    return String.fromCharCodes(out);
  }

  /// Exact inverse of [decodeObfuscated], useful for tests and verification.
  static String encodeObfuscated(
    String raw, {
    String key = YapinEndpoints.xorKey,
  }) {
    if (key.isEmpty) {
      throw const FormatException('XOR key must not be empty.');
    }

    final xoredUnits = List<int>.filled(raw.length, 0);
    for (var i = 0; i < raw.length; i++) {
      xoredUnits[i] = raw.codeUnitAt(i) ^ key.codeUnitAt(i % key.length);
    }
    final xored = String.fromCharCodes(xoredUnits);
    final b64 = base64.encode(utf8.encode(xored));
    return String.fromCharCodes(b64.codeUnits.reversed);
  }

  /// Extracts a [YapinSession] from either the obfuscated `yp:1n00fw` value
  /// or the legacy plaintext `sb-dnfkuqzddwvtdojzgmdm-auth-token` JSON value.
  ///
  /// Returns `null` if neither value is present or if they cannot be parsed as
  /// a valid session.
  static YapinSession? extractSessionFromStorage({
    String? obfuscated,
    String? legacyRaw,
    DateTime? now,
  }) {
    final candidates = <String>[];
    if (obfuscated != null && obfuscated.trim().isNotEmpty) {
      try {
        candidates.add(decodeObfuscated(obfuscated.trim()));
      } on FormatException {
        // Fall through to legacy key if the obfuscated slot is corrupted.
      }
    }
    if (legacyRaw != null && legacyRaw.trim().isNotEmpty) {
      candidates.add(legacyRaw.trim());
    }

    for (final raw in candidates) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          return YapinSession.fromJson(
            Map<String, dynamic>.from(decoded),
            now: now,
          );
        }
      } on FormatException {
        continue;
      } on TypeError {
        continue;
      }
    }
    return null;
  }
}
