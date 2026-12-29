import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/auth/session_models.dart';
import 'package:piko/core/auth/session_storage.dart';

String _unpaddedJwt(Map<String, dynamic> claims) {
  final header = base64Url
      .encode(utf8.encode('{"alg":"HS256"}'))
      .replaceAll('=', '');
  final payload = base64Url
      .encode(utf8.encode(jsonEncode(claims)))
      .replaceAll('=', '');
  return '$header.$payload.signature';
}

void main() {
  group('JwtClaims', () {
    test('decodes unpadded base64url JWT payloads', () {
      final token = _unpaddedJwt(<String, dynamic>{
        'sub': 'u-123',
        'exp': 1800000000,
        'aal': 'aal2',
        'email': 'test@yapin.gg',
      });
      final claims = JwtClaims.tryParse(token);
      expect(claims, isNotNull);
      expect(claims!.sub, 'u-123');
      expect(claims.exp, 1800000000);
      expect(claims.aal, 'aal2');
      expect(claims.email, 'test@yapin.gg');
      expect(
        claims.isExpired(
          DateTime.fromMillisecondsSinceEpoch(1799999000 * 1000, isUtc: true),
        ),
        isFalse,
      );
      expect(
        claims.isExpired(
          DateTime.fromMillisecondsSinceEpoch(1800000001 * 1000, isUtc: true),
        ),
        isTrue,
      );
    });

    test('returns null for malformed JWTs', () {
      expect(JwtClaims.tryParse('not-a-jwt'), isNull);
      expect(JwtClaims.tryParse('a.%%%bad%%%.c'), isNull);
      expect(
        JwtClaims.tryParse('a.${base64Url.encode(utf8.encode('[1,2]'))}.c'),
        isNull,
      );
    });
  });

  group('YapinSession', () {
    final baseTime = DateTime.utc(2026, 12, 29, 12, 0, 0);

    test('supports expires_at epoch seconds and round-trips toJson', () {
      final expSec =
          baseTime.add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000;
      final session = YapinSession.fromJson(<String, dynamic>{
        'access_token': _unpaddedJwt(<String, dynamic>{
          'sub': 'u-1',
          'aal': 'aal1',
          'exp': expSec,
        }),
        'refresh_token': 'ref-1',
        'expires_at': expSec,
        'user': <String, dynamic>{
          'id': 'u-1',
          'email': 'demo@yapin.gg',
          'factors': <Map<String, dynamic>>[
            <String, dynamic>{'status': 'unverified'},
          ],
        },
      });

      expect(session.user.id, 'u-1');
      expect(session.user.hasVerifiedMfa, isFalse);
      expect(session.requiresMfaAal2, isFalse);
      expect(session.isExpired(baseTime), isFalse);
      expect(session.needsRefresh(baseTime), isFalse);
      expect(
        session.needsRefresh(baseTime.add(const Duration(minutes: 59))),
        isTrue,
      );

      final roundTripped = YapinSession.fromJson(session.toJson());
      expect(roundTripped.accessToken, session.accessToken);
      expect(roundTripped.refreshToken, session.refreshToken);
      expect(roundTripped.user.id, session.user.id);
      expect(roundTripped.expiresAt, session.expiresAt);
    });

    test('supports expires_in relative to provided clock', () {
      final session = YapinSession.fromJson(<String, dynamic>{
        'access_token': _unpaddedJwt(<String, dynamic>{'sub': 'u-2'}),
        'refresh_token': 'ref-2',
        'expires_in': 300,
      }, now: baseTime);

      expect(session.user.id, 'u-2');
      expect(session.expiresAt, baseTime.add(const Duration(seconds: 300)));
    });

    test('detects MFA aal2 requirement when verified factor present', () {
      final aal1Session = YapinSession.fromJson(<String, dynamic>{
        'access_token': _unpaddedJwt(<String, dynamic>{
          'sub': 'u-3',
          'aal': 'aal1',
        }),
        'refresh_token': 'ref-3',
        'expires_at': 2000000000,
        'user': <String, dynamic>{
          'id': 'u-3',
          'factors': <Map<String, dynamic>>[
            <String, dynamic>{'status': 'verified'},
          ],
        },
      });
      final aal2Session = aal1Session.copyWith(
        accessToken: _unpaddedJwt(<String, dynamic>{
          'sub': 'u-3',
          'aal': 'aal2',
        }),
      );

      expect(aal1Session.requiresMfaAal2, isTrue);
      expect(aal2Session.requiresMfaAal2, isFalse);
    });

    test('throws FormatException when required fields missing', () {
      expect(
        () => YapinSession.fromJson(<String, dynamic>{'refresh_token': 'r'}),
        throwsFormatException,
      );
      expect(
        () => YapinSession.fromJson(<String, dynamic>{'access_token': 'a'}),
        throwsFormatException,
      );
      expect(
        () => YapinSession.fromJson(<String, dynamic>{
          'access_token': 'a.e30.c',
          'refresh_token': 'r',
        }),
        throwsFormatException,
      );
    });
  });

  group('SessionStorage device ID', () {
    test('generates ID matching Yapin regex', () {
      final id = SessionStorage.generateDeviceId();
      expect(RegExp(r'^d_[0-9a-f]{32}$').hasMatch(id), isTrue);
      expect(RegExp(r'^[A-Za-z0-9_-]{16,64}$').hasMatch(id), isTrue);
    });

    test('InMemorySessionStorage persists session and device ID', () async {
      final storage = InMemorySessionStorage();
      final dev1 = await storage.readOrCreateDeviceId();
      final dev2 = await storage.readOrCreateDeviceId();
      expect(dev1, dev2);
      expect(await storage.readSession(), isNull);

      final session = YapinSession.fromJson(<String, dynamic>{
        'access_token': _unpaddedJwt(<String, dynamic>{'sub': 'u-9'}),
        'refresh_token': 'ref-9',
        'expires_at': 2000000000,
      });
      await storage.writeSession(session);
      expect((await storage.readSession())?.user.id, 'u-9');

      await storage.clearSession();
      expect(await storage.readSession(), isNull);
    });
  });
}
