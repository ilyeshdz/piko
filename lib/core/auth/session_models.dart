import 'dart:convert';

/// Decoded payload claims extracted from a Supabase JWT access token.
class JwtClaims {
  const JwtClaims({
    this.sub,
    this.exp,
    this.aal,
    this.email,
    this.raw = const <String, dynamic>{},
  });

  final String? sub;
  final int? exp;
  final String? aal;
  final String? email;
  final Map<String, dynamic> raw;

  bool isExpired(DateTime now) {
    final expSec = exp;
    if (expSec == null) return false;
    return DateTime.fromMillisecondsSinceEpoch(expSec * 1000, isUtc: true)
        .isBefore(now.toUtc());
  }

  /// Safely decodes the middle base64url segment of a JWT without verifying
  /// the cryptographic signature (signature verification happens server-side).
  static JwtClaims? tryParse(String token) {
    final parts = token.split('.');
    if (parts.length < 2) return null;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final decoded = utf8.decode(base64Url.decode(normalized));
      final json = jsonDecode(decoded);
      if (json is! Map) return null;
      final map = Map<String, dynamic>.from(json);
      final rawExp = map['exp'];
      return JwtClaims(
        sub: map['sub'] is String ? map['sub'] as String : null,
        exp: rawExp is num ? rawExp.toInt() : null,
        aal: map['aal'] is String ? map['aal'] as String : null,
        email: map['email'] is String ? map['email'] as String : null,
        raw: map,
      );
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }
}

/// Minimal authenticated user metadata returned by Supabase GoTrue.
class YapinUser {
  const YapinUser({
    required this.id,
    this.email,
    this.verifiedFactorCount = 0,
  });

  final String id;
  final String? email;
  final int verifiedFactorCount;

  bool get hasVerifiedMfa => verifiedFactorCount > 0;

  factory YapinUser.fromJson(Map<String, dynamic> json) {
    var verifiedCount = 0;
    final factors = json['factors'];
    if (factors is List) {
      for (final item in factors) {
        if (item is Map && item['status'] == 'verified') {
          verifiedCount++;
        }
      }
    } else if (json['verified_factor_count'] is num) {
      verifiedCount = (json['verified_factor_count'] as num).toInt();
    }

    return YapinUser(
      id: (json['id'] as String?) ?? '',
      email: json['email'] is String ? json['email'] as String : null,
      verifiedFactorCount: verifiedCount,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      if (email != null) 'email': email,
      if (verifiedFactorCount > 0)
        'factors': List<Map<String, String>>.generate(
          verifiedFactorCount,
          (_) => const <String, String>{'status': 'verified'},
        ),
    };
  }
}

/// Active Yapin' authentication session backed by Supabase GoTrue tokens.
class YapinSession {
  const YapinSession({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.user,
  });

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final YapinUser user;

  JwtClaims? get claims => JwtClaims.tryParse(accessToken);

  bool isExpired(DateTime now) {
    return !expiresAt.toUtc().isAfter(now.toUtc());
  }

  bool needsRefresh(
    DateTime now, {
    Duration leeway = const Duration(minutes: 2),
  }) {
    final threshold = now.toUtc().add(leeway);
    return !expiresAt.toUtc().isAfter(threshold);
  }

  /// Mirrors Yapin's MFA enforcement: if the user has a verified MFA factor,
  /// PostgREST rejects `/rest/v1/*` requests until the JWT carries `aal2`.
  bool get requiresMfaAal2 {
    if (!user.hasVerifiedMfa) return false;
    return claims?.aal != 'aal2';
  }

  factory YapinSession.fromJson(
    Map<String, dynamic> json, {
    DateTime? now,
  }) {
    final accessToken = json['access_token'];
    final refreshToken = json['refresh_token'];
    if (accessToken is! String || accessToken.isEmpty) {
      throw const FormatException('Session JSON is missing access_token.');
    }
    if (refreshToken is! String || refreshToken.isEmpty) {
      throw const FormatException('Session JSON is missing refresh_token.');
    }

    final clock = (now ?? DateTime.now()).toUtc();
    DateTime expiresAt;
    final rawExpiresAt = json['expires_at'];
    final rawExpiresIn = json['expires_in'];
    if (rawExpiresAt is num) {
      expiresAt = DateTime.fromMillisecondsSinceEpoch(
        (rawExpiresAt * 1000).round(),
        isUtc: true,
      );
    } else if (rawExpiresAt is String && rawExpiresAt.isNotEmpty) {
      final parsed = DateTime.tryParse(rawExpiresAt);
      expiresAt = parsed?.toUtc() ?? clock.add(const Duration(hours: 1));
    } else if (rawExpiresIn is num) {
      expiresAt = clock.add(Duration(seconds: rawExpiresIn.round()));
    } else {
      final expClaim = JwtClaims.tryParse(accessToken)?.exp;
      expiresAt = expClaim != null
          ? DateTime.fromMillisecondsSinceEpoch(expClaim * 1000, isUtc: true)
          : clock.add(const Duration(hours: 1));
    }

    YapinUser user;
    final rawUser = json['user'];
    if (rawUser is Map) {
      user = YapinUser.fromJson(Map<String, dynamic>.from(rawUser));
    } else {
      final claims = JwtClaims.tryParse(accessToken);
      user = YapinUser(
        id: claims?.sub ?? '',
        email: claims?.email,
      );
    }
    if (user.id.isEmpty) {
      throw const FormatException('Session JSON is missing user.id.');
    }

    return YapinSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: expiresAt,
      user: user,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'access_token': accessToken,
      'refresh_token': refreshToken,
      'expires_at': expiresAt.toUtc().millisecondsSinceEpoch ~/ 1000,
      'user': user.toJson(),
    };
  }

  YapinSession copyWith({
    String? accessToken,
    String? refreshToken,
    DateTime? expiresAt,
    YapinUser? user,
  }) {
    return YapinSession(
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      expiresAt: expiresAt ?? this.expiresAt,
      user: user ?? this.user,
    );
  }
}

/// Typed exception thrown by [YapinAuthClient] for authentication failures.
class YapinAuthException implements Exception {
  const YapinAuthException(
    this.message, {
    this.code,
    this.statusCode,
    this.requiresCaptcha = false,
    this.requiresMfa = false,
    this.emailNotConfirmed = false,
  });

  final String message;
  final String? code;
  final int? statusCode;
  final bool requiresCaptcha;
  final bool requiresMfa;
  final bool emailNotConfirmed;

  bool get isNetworkError => code == 'network_error' || statusCode == null;

  bool get isPermanentAuthFailure =>
      !isNetworkError &&
      (statusCode == 400 || statusCode == 401 || statusCode == 403);

  @override
  String toString() => 'YapinAuthException($statusCode, $code): $message';
}
