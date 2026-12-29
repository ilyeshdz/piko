import 'dart:convert';

import 'package:dio/dio.dart';

import '../config/yapin_endpoints.dart';

/// Structured error returned by PostgREST, Postgres RPCs, or Yapin' web APIs.
class YapinApiException implements Exception {
  const YapinApiException(
    this.message, {
    this.statusCode,
    this.code,
    this.hint,
    this.details,
    this.requiresMfa = false,
  });

  final String message;
  final int? statusCode;
  final String? code;
  final String? hint;
  final String? details;
  final bool requiresMfa;

  bool get isMissingFunction =>
      code == 'PGRST202' || code == '42883' || statusCode == 404;

  @override
  String toString() =>
      'YapinApiException($statusCode, code=$code, hint=$hint): $message';
}

/// Callback returning the active access token (or `null` when signed out).
typedef AccessTokenGetter = String? Function();

/// Callback attempting to refresh an expired JWT and returning the new access
/// token (or `null` when refresh fails).
typedef AccessTokenRefresher = Future<String?> Function();

/// HTTP client speaking directly to Yapin's Supabase PostgREST/RPC layer
/// (with optional Hetzner API mirror failover) and `www.yapin.gg/api/*`.
class YapinHttpClient {
  YapinHttpClient({
    Dio? dio,
    required AccessTokenGetter getAccessToken,
    required AccessTokenRefresher refreshAccessToken,
    void Function()? onMfaRequired,
    this.supabaseUrl = YapinEndpoints.supabaseUrl,
    this.hetznerApiUrl = YapinEndpoints.hetznerApiUrl,
    this.webBaseUrl = YapinEndpoints.webBaseUrl,
    this.anonKey = YapinEndpoints.supabaseAnonKey,
    this.useHetznerProxy = true,
    bool Function()? useHetznerProxyGetter,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 25),
                validateStatus: (_) => true,
              ),
            ),
        // ignore: prefer_initializing_formals
        _getAccessToken = getAccessToken,
        // ignore: prefer_initializing_formals
        _refreshAccessToken = refreshAccessToken,
        // ignore: prefer_initializing_formals
        _onMfaRequired = onMfaRequired,
        // ignore: prefer_initializing_formals
        _useHetznerProxyGetter = useHetznerProxyGetter;

  final Dio _dio;
  final AccessTokenGetter _getAccessToken;
  final AccessTokenRefresher _refreshAccessToken;
  final void Function()? _onMfaRequired;
  final bool Function()? _useHetznerProxyGetter;

  final String supabaseUrl;
  final String hetznerApiUrl;
  final String webBaseUrl;
  final String anonKey;
  final bool useHetznerProxy;

  Future<dynamic> rpc(
    String functionName, {
    Map<String, dynamic>? params,
  }) async {
    final response = await _restRequest(
      method: 'POST',
      path: '/rest/v1/rpc/$functionName',
      body: params ?? const <String, dynamic>{},
      extraHeaders: const <String, String>{
        'Content-Profile': 'public',
      },
    );
    return response.data;
  }

  Future<dynamic> restGet(
    String table, {
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
  }) async {
    final response = await _restRequest(
      method: 'GET',
      path: '/rest/v1/$table',
      queryParameters: queryParameters,
      extraHeaders: headers,
    );
    return response.data;
  }

  Future<dynamic> restPost(
    String table, {
    required Object body,
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
  }) async {
    final response = await _restRequest(
      method: 'POST',
      path: '/rest/v1/$table',
      body: body,
      queryParameters: queryParameters,
      extraHeaders: <String, String>{
        'Prefer': 'return=representation',
        ...?headers,
      },
    );
    return response.data;
  }

  Future<dynamic> restPatch(
    String table, {
    required Object body,
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
  }) async {
    final response = await _restRequest(
      method: 'PATCH',
      path: '/rest/v1/$table',
      body: body,
      queryParameters: queryParameters,
      extraHeaders: <String, String>{
        'Prefer': 'return=representation',
        ...?headers,
      },
    );
    return response.data;
  }

  Future<void> restDelete(
    String table, {
    Map<String, dynamic>? queryParameters,
  }) async {
    await _restRequest(
      method: 'DELETE',
      path: '/rest/v1/$table',
      queryParameters: queryParameters,
    );
  }

  Future<Map<String, dynamic>> webApiPost(
    String path,
    Map<String, dynamic> body,
  ) async {
    final response = await _sendWithRefresh(
      (token) => _sendDirect(
        () => _dio.post<dynamic>(
          '$webBaseUrl$path',
          data: body,
          options: Options(
            headers: <String, String>{
              'Content-Type': 'application/json',
              if (token != null && token.isNotEmpty)
                'Authorization': 'Bearer $token',
            },
          ),
        ),
      ),
      checkMfa: false,
    );

    if (response.data is Map) {
      return Map<String, dynamic>.from(response.data as Map);
    }
    return const <String, dynamic>{};
  }

  Future<dynamic> webApiGet(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    final response = await _sendWithRefresh(
      (token) => _sendDirect(
        () => _dio.get<dynamic>(
          '$webBaseUrl$path',
          queryParameters: queryParameters,
          options: Options(
            headers: <String, String>{
              if (token != null && token.isNotEmpty)
                'Authorization': 'Bearer $token',
            },
          ),
        ),
      ),
      checkMfa: false,
    );
    return response.data;
  }

  Future<void> putBinary(
    String url,
    Stream<List<int>> body, {
    required int contentLength,
    Map<String, String>? headers,
    void Function(double progress)? onProgress,
  }) async {
    final response = await _sendDirect(
      () => _dio.put<dynamic>(
        url,
        data: body,
        options: Options(
          headers: <String, dynamic>{
            ...?headers,
            'Content-Length': contentLength,
          },
          responseType: ResponseType.plain,
        ),
        onSendProgress: onProgress == null
            ? null
            : (sent, total) {
                if (total > 0) {
                  onProgress((sent / total).clamp(0.0, 1.0));
                }
              },
      ),
    );
    final status = response.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      throw YapinApiException(
        'Upload failed (HTTP $status).',
        statusCode: status,
      );
    }
  }

  void dispose() => _dio.close(force: false);

  Future<Response<dynamic>> _sendDirect(
    Future<Response<dynamic>> Function() request,
  ) async {
    try {
      return await request();
    } on DioException catch (err) {
      throw YapinApiException(
        err.message ?? 'Network request failed.',
        code: 'network_error',
      );
    }
  }

  /// Mirrors Yapin's link-safety retry flow:
  /// when a message insert/update fails with PostgREST `hint: "link_check"`,
  /// call `POST /api/links/check` and retry the mutation once.
  Future<T> executeWithLinkCheck<T>(
    String channelId,
    String content,
    Future<T> Function() action,
  ) async {
    try {
      return await action();
    } on YapinApiException catch (err) {
      if (err.hint != 'link_check') rethrow;
      final check = await webApiPost(
        '/api/links/check',
        <String, dynamic>{
          'channelId': channelId,
          'content': content,
        },
      );
      if (check['ok'] != true) {
        final msg = (check['error'] as String?) ??
            "Links to that site aren't allowed.";
        throw YapinApiException(msg, code: 'link_blocked');
      }
      return action();
    }
  }

  Future<Response<dynamic>> _restRequest({
    required String method,
    required String path,
    Object? body,
    Map<String, dynamic>? queryParameters,
    Map<String, String>? extraHeaders,
  }) async {
    return _sendWithRefresh(
      (token) => _requestWithFailover(
        method: method,
        path: path,
        body: body,
        queryParameters: queryParameters,
        headers: <String, String>{
          'apikey': anonKey,
          if (token != null && token.isNotEmpty)
            'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'X-Client-Info': YapinEndpoints.clientInfoHeader,
          ...?extraHeaders,
        },
      ),
      checkMfa: true,
    );
  }

  Future<Response<dynamic>> _requestWithFailover({
    required String method,
    required String path,
    Object? body,
    Map<String, dynamic>? queryParameters,
    required Map<String, String> headers,
  }) async {
    final proxyEnabled = _useHetznerProxyGetter?.call() ?? useHetznerProxy;
    final origins = proxyEnabled && hetznerApiUrl != supabaseUrl
        ? <String>[hetznerApiUrl, supabaseUrl]
        : <String>[supabaseUrl];

    DioException? lastNetworkError;
    Response<dynamic>? lastResponse;

    for (var i = 0; i < origins.length; i++) {
      final url = '${origins[i]}$path';
      try {
        final response = await _dio.request<dynamic>(
          url,
          data: body,
          queryParameters: queryParameters,
          options: Options(method: method, headers: headers),
        );
        lastResponse = response;
        final status = response.statusCode ?? 0;
        if (i < origins.length - 1 && status >= 500) {
          continue;
        }
        return response;
      } on DioException catch (err) {
        lastNetworkError = err;
        if (i < origins.length - 1) {
          continue;
        }
      }
    }

    if (lastResponse != null) return lastResponse;
    throw YapinApiException(
      lastNetworkError?.message ?? 'Network request failed.',
      code: 'network_error',
    );
  }

  Future<Response<dynamic>> _sendWithRefresh(
    Future<Response<dynamic>> Function(String? token) execute, {
    required bool checkMfa,
  }) async {
    final token = _getAccessToken();
    var response = await execute(token);
    if (token != null && token.isNotEmpty && _isUnauthorizedResponse(response)) {
      final refreshedToken = await _refreshAccessToken();
      if (refreshedToken != null && refreshedToken.isNotEmpty) {
        response = await execute(refreshedToken);
      }
    }

    final status = response.statusCode ?? 0;
    if (status >= 200 && status < 300) {
      return response;
    }

    final err = _parseApiError(response, checkMfa: checkMfa);
    if (err.requiresMfa) {
      _onMfaRequired?.call();
    }
    throw err;
  }

  bool _isUnauthorizedResponse(Response<dynamic> response) {
    return response.statusCode == 401;
  }

  YapinApiException _parseApiError(
    Response<dynamic> response, {
    required bool checkMfa,
  }) {
    final status = response.statusCode;
    final data = response.data;
    String message = 'Request failed ($status).';
    String? code;
    String? hint;
    String? details;

    if (data is Map) {
      code = data['code']?.toString();
      hint = data['hint']?.toString();
      details = data['details']?.toString();
      final msg = data['message'] ?? data['error'];
      if (msg != null && msg.toString().isNotEmpty) {
        message = msg.toString();
      }
    } else if (data is String && data.trim().isNotEmpty) {
      message = data.trim();
    }

    final bodyText = _stringifyBody(data);
    final requiresMfa = checkMfa &&
        status == 403 &&
        bodyText.contains('Finish signing in with your 2FA code');

    return YapinApiException(
      message,
      statusCode: status,
      code: code,
      hint: hint,
      details: details,
      requiresMfa: requiresMfa,
    );
  }

  String _stringifyBody(dynamic data) {
    if (data == null) return '';
    if (data is String) return data;
    try {
      return jsonEncode(data);
    } on Object {
      return data.toString();
    }
  }
}
