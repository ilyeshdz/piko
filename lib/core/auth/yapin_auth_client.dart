import 'package:dio/dio.dart';

import '../config/yapin_endpoints.dart';
import 'session_models.dart';

/// Client for Yapin's Supabase GoTrue auth endpoints and `/api/login`
/// username-login route.
class YapinAuthClient {
  YapinAuthClient({
    Dio? dio,
    this.supabaseUrl = YapinEndpoints.supabaseUrl,
    this.webBaseUrl = YapinEndpoints.webBaseUrl,
    this.anonKey = YapinEndpoints.supabaseAnonKey,
    DateTime Function()? clock,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 20),
                validateStatus: (_) => true,
              ),
            ),
        _clock = clock ?? DateTime.now;

  final Dio _dio;
  final String supabaseUrl;
  final String webBaseUrl;
  final String anonKey;
  final DateTime Function() _clock;

  Map<String, String> get _anonHeaders => <String, String>{
        'apikey': anonKey,
        'Authorization': 'Bearer $anonKey',
        'Content-Type': 'application/json;charset=UTF-8',
        'X-Client-Info': YapinEndpoints.clientInfoHeader,
        'X-Supabase-Api-Version': YapinEndpoints.supabaseApiVersion,
      };

  Future<YapinSession> signInWithEmail({
    required String email,
    required String password,
    String? captchaToken,
  }) async {
    final body = <String, dynamic>{
      'email': email.trim().toLowerCase(),
      'password': password,
      if (captchaToken != null && captchaToken.isNotEmpty)
        'gotrue_meta_security': <String, dynamic>{
          'captcha_token': captchaToken,
        },
    };

    final response = await _send(
      () => _dio.post<dynamic>(
        '$supabaseUrl/auth/v1/token?grant_type=password',
        data: body,
        options: Options(headers: _anonHeaders),
      ),
    );

    final map = _asMap(response.data);
    if (response.statusCode != 200) {
      throw _buildError(response.statusCode, map, 'Could not sign in.');
    }
    return _parseSession(map);
  }

  Future<YapinSession> signInWithUsername({
    required String username,
    required String password,
    String? captchaToken,
  }) async {
    final body = <String, dynamic>{
      'username': username.trim(),
      'password': password,
      if (captchaToken != null && captchaToken.isNotEmpty)
        'captchaToken': captchaToken,
    };

    final response = await _send(
      () => _dio.post<dynamic>(
        '$webBaseUrl/api/login',
        data: body,
        options: Options(
          headers: const <String, String>{
            'Content-Type': 'application/json',
          },
        ),
      ),
    );

    final map = _asMap(response.data);
    if (response.statusCode != 200 ||
        map['access_token'] is! String ||
        map['refresh_token'] is! String) {
      throw _buildError(
        response.statusCode,
        map,
        'Wrong username or password.',
      );
    }

    final accessToken = map['access_token'] as String;
    final refreshToken = map['refresh_token'] as String;
    final user = await getUser(accessToken);
    final claims = JwtClaims.tryParse(accessToken);
    final expiresAt = claims?.exp != null
        ? DateTime.fromMillisecondsSinceEpoch(claims!.exp! * 1000, isUtc: true)
        : _clock().toUtc().add(const Duration(hours: 1));

    return YapinSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: expiresAt,
      user: user,
    );
  }

  Future<YapinSession> refreshSession(String refreshToken) async {
    final response = await _send(
      () => _dio.post<dynamic>(
        '$supabaseUrl/auth/v1/token?grant_type=refresh_token',
        data: <String, dynamic>{'refresh_token': refreshToken},
        options: Options(headers: _anonHeaders),
      ),
    );

    final map = _asMap(response.data);
    if (response.statusCode != 200) {
      throw _buildError(
        response.statusCode,
        map,
        'Session expired. Please sign in again.',
      );
    }
    return _parseSession(map);
  }

  Future<YapinUser> getUser(String accessToken) async {
    final response = await _send(
      () => _dio.get<dynamic>(
        '$supabaseUrl/auth/v1/user',
        options: Options(
          headers: <String, String>{
            'apikey': anonKey,
            'Authorization': 'Bearer $accessToken',
            'X-Client-Info': YapinEndpoints.clientInfoHeader,
            'X-Supabase-Api-Version': YapinEndpoints.supabaseApiVersion,
          },
        ),
      ),
    );

    final map = _asMap(response.data);
    if (response.statusCode != 200) {
      throw _buildError(
        response.statusCode,
        map,
        'Unable to load user profile.',
      );
    }
    final user = YapinUser.fromJson(map);
    if (user.id.isEmpty) {
      throw const YapinAuthException('Auth server returned an invalid user.');
    }
    return user;
  }

  Future<void> signOut(String accessToken) async {
    try {
      await _dio.post<dynamic>(
        '$supabaseUrl/auth/v1/logout',
        options: Options(
          headers: <String, String>{
            'apikey': anonKey,
            'Authorization': 'Bearer $accessToken',
            'X-Client-Info': YapinEndpoints.clientInfoHeader,
            'X-Supabase-Api-Version': YapinEndpoints.supabaseApiVersion,
          },
        ),
      );
    } on DioException {
      // Sign-out always clears local state even if the network request fails.
    }
  }

  void close() => _dio.close(force: false);

  Future<Response<dynamic>> _send(
    Future<Response<dynamic>> Function() request,
  ) async {
    try {
      return await request();
    } on DioException catch (err) {
      throw YapinAuthException(
        err.message ?? 'Cannot reach Yapin\'. Check your internet connection.',
        code: 'network_error',
      );
    }
  }

  YapinSession _parseSession(Map<String, dynamic> map) {
    try {
      return YapinSession.fromJson(map, now: _clock());
    } on FormatException catch (err) {
      throw YapinAuthException(
        'Unexpected session response: ${err.message}',
        code: 'invalid_session',
        statusCode: 200,
      );
    }
  }

  Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map) return Map<String, dynamic>.from(data);
    return const <String, dynamic>{};
  }

  YapinAuthException _buildError(
    int? statusCode,
    Map<String, dynamic> map,
    String fallback,
  ) {
    final rawMessage = (map['error_description'] ??
            map['msg'] ??
            map['error'] ??
            map['message'])
        ?.toString()
        .trim();
    final code = (map['error_code'] ?? map['code'])?.toString();
    final message =
        (rawMessage != null && rawMessage.isNotEmpty) ? rawMessage : fallback;
    final lower = message.toLowerCase();

    final requiresCaptcha = lower.contains('captcha') ||
        lower.contains('turnstile') ||
        lower.contains('bot check') ||
        code == 'captcha_failed';
    final emailNotConfirmed = lower.contains('email not confirmed');
    final requiresMfa = lower.contains('2fa') || lower.contains('aal2');

    final normalized = statusCode == 429
        ? 'Too many sign-in attempts. Please wait a minute and try again.'
        : message;

    return YapinAuthException(
      normalized,
      code: code,
      statusCode: statusCode,
      requiresCaptcha: requiresCaptcha,
      requiresMfa: requiresMfa,
      emailNotConfirmed: emailNotConfirmed,
    );
  }
}
