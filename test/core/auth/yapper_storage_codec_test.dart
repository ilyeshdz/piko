import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/auth/yapper_storage_codec.dart';

String _makeJwt({required String sub, String aal = 'aal1', int? exp}) {
  final header = base64Url.encode(utf8.encode('{"alg":"HS256"}'));
  final payload = base64Url.encode(
    utf8.encode(
      jsonEncode(<String, dynamic>{
        'sub': sub,
        'aal': aal,
        'exp': exp ?? 2000000000,
      }),
    ),
  );
  return '$header.$payload.sig';
}

void main() {
  group('YapperStorageCodec', () {
    test('round-trips ASCII JSON payloads', () {
      const raw = '{"access_token":"abc","refresh_token":"xyz"}';
      final encoded = YapperStorageCodec.encodeObfuscated(raw);
      expect(encoded, isNot(raw));
      expect(YapperStorageCodec.decodeObfuscated(encoded), raw);
    });

    test('round-trips Unicode and emoji characters', () {
      const raw = '{"name":"Piko · café 🚀 日本語"}';
      final encoded = YapperStorageCodec.encodeObfuscated(raw);
      expect(YapperStorageCodec.decodeObfuscated(encoded), raw);
    });

    test('matches exact JavaScript encoding algorithm', () {
      // Same algorithm as Yapin' inline script:
      // btoa(unescape(encodeURIComponent(xor(raw, 'yapper·v1')))).split('').reverse().join('')
      const raw = '{"hello":"yapin"}';
      const key = 'yapper·v1';
      final xored = String.fromCharCodes(
        List<int>.generate(
          raw.length,
          (i) => raw.codeUnitAt(i) ^ key.codeUnitAt(i % key.length),
        ),
      );
      final jsEncoded = base64
          .encode(utf8.encode(xored))
          .split('')
          .reversed
          .join();

      expect(YapperStorageCodec.encodeObfuscated(raw), jsEncoded);
      expect(YapperStorageCodec.decodeObfuscated(jsEncoded), raw);
    });

    test('throws FormatException on empty or invalid input', () {
      expect(
        () => YapperStorageCodec.decodeObfuscated(''),
        throwsFormatException,
      );
      expect(
        () => YapperStorageCodec.decodeObfuscated('%%%not-base64%%%'),
        throwsFormatException,
      );
      expect(
        () => YapperStorageCodec.decodeObfuscated('abc', key: ''),
        throwsFormatException,
      );
      expect(
        () => YapperStorageCodec.encodeObfuscated('abc', key: ''),
        throwsFormatException,
      );
    });

    test('extractSessionFromStorage prefers obfuscated key over legacy', () {
      final tokenA = _makeJwt(sub: 'user-obf');
      final tokenB = _makeJwt(sub: 'user-legacy');
      final obfJson = jsonEncode(<String, dynamic>{
        'access_token': tokenA,
        'refresh_token': 'ref-obf',
        'expires_at': 2000000000,
        'user': <String, dynamic>{'id': 'user-obf', 'email': 'a@yapin.gg'},
      });
      final legacyJson = jsonEncode(<String, dynamic>{
        'access_token': tokenB,
        'refresh_token': 'ref-legacy',
        'expires_at': 2000000000,
        'user': <String, dynamic>{'id': 'user-legacy', 'email': 'b@yapin.gg'},
      });

      final session = YapperStorageCodec.extractSessionFromStorage(
        obfuscated: YapperStorageCodec.encodeObfuscated(obfJson),
        legacyRaw: legacyJson,
      );

      expect(session, isNotNull);
      expect(session!.user.id, 'user-obf');
      expect(session.refreshToken, 'ref-obf');
    });

    test(
      'extractSessionFromStorage falls back to legacy when obfuscated corrupt',
      () {
        final tokenB = _makeJwt(sub: 'user-legacy');
        final legacyJson = jsonEncode(<String, dynamic>{
          'access_token': tokenB,
          'refresh_token': 'ref-legacy',
          'expires_at': 2000000000,
          'user': <String, dynamic>{'id': 'user-legacy'},
        });

        final session = YapperStorageCodec.extractSessionFromStorage(
          obfuscated: '!!!corrupt!!!',
          legacyRaw: legacyJson,
        );

        expect(session, isNotNull);
        expect(session!.user.id, 'user-legacy');
      },
    );

    test(
      'extractSessionFromStorage returns null when both invalid or absent',
      () {
        expect(
          YapperStorageCodec.extractSessionFromStorage(
            obfuscated: null,
            legacyRaw: null,
          ),
          isNull,
        );
        expect(
          YapperStorageCodec.extractSessionFromStorage(
            obfuscated: '   ',
            legacyRaw: '{"not":"a session"}',
          ),
          isNull,
        );
        expect(
          YapperStorageCodec.extractSessionFromStorage(
            obfuscated: YapperStorageCodec.encodeObfuscated('[1,2,3]'),
            legacyRaw: 'not-json',
          ),
          isNull,
        );
      },
    );
  });
}
