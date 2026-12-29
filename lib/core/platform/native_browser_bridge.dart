import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../auth/session_models.dart';
import '../auth/yapper_storage_codec.dart';
import '../config/yapin_endpoints.dart';

/// Error thrown when the native desktop authentication WebView window cannot
/// open or fails during sign-in.
class AuthWindowException implements Exception {
  const AuthWindowException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}

/// Bridge to a native desktop authentication WebView window via
/// `MethodChannel('dev.piko/native_browser')`, plus system browser launching
/// for ordinary external links.
class NativeBrowserBridge {
  NativeBrowserBridge({
    MethodChannel? channel,
    Future<bool> Function(Uri uri)? externalUrlLauncher,
    bool? isLinux,
  }) : _channel = channel ?? const MethodChannel(channelName),
       _externalUrlLauncher = externalUrlLauncher ?? _launchExternalUrl,
       _isLinux = isLinux ?? Platform.isLinux;

  static const String channelName = 'dev.piko/native_browser';

  static const Set<String> _allowedAuthHosts = <String>{
    'www.yapin.gg',
    'yapin.gg',
    'www.yapper.website',
    'yapper.website',
  };

  final MethodChannel _channel;
  final Future<bool> Function(Uri uri) _externalUrlLauncher;
  final bool _isLinux;
  Completer<YapinSession?>? _pendingAuth;
  DateTime Function() _clock = DateTime.now;

  static Future<bool> _launchExternalUrl(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);

  static bool _isAllowedOrigin(String origin) {
    final uri = Uri.tryParse(origin);
    if (uri == null || uri.scheme != 'https') return false;
    return _allowedAuthHosts.contains(uri.host.toLowerCase());
  }

  Future<bool> openExternalUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return false;
    }
    try {
      return await _externalUrlLauncher(uri);
    } on Object {
      return false;
    }
  }

  /// Opens the native desktop WebView sign-in window and resolves with the
  /// captured [YapinSession] once authentication (including 2FA `aal2`, if
  /// enabled) finishes, or `null` if the user closes the window.
  Future<YapinSession?> signInWithAuthWindow({
    String url = '',
    String title = "Sign in to Yapin' — Piko",
    DateTime Function()? clock,
  }) async {
    final existing = _pendingAuth;
    if (existing != null && !existing.isCompleted) {
      return existing.future;
    }

    final completer = Completer<YapinSession?>();
    _pendingAuth = completer;
    _clock = clock ?? DateTime.now;
    _channel.setMethodCallHandler(_handleCallback);

    try {
      final opened = await _channel.invokeMethod<bool>(
        'openAuthWindow',
        <String, dynamic>{
          'url': url.isNotEmpty
              ? url
              : '${_isLinux ? 'https://www.yapper.website' : YapinEndpoints.webBaseUrl}/?auth=in',
          'title': title,
        },
      );
      if (opened == false && !completer.isCompleted) {
        _pendingAuth = null;
        _channel.setMethodCallHandler(null);
        throw const AuthWindowException('Could not open the sign-in window.');
      }
    } on MissingPluginException {
      _pendingAuth = null;
      _channel.setMethodCallHandler(null);
      throw const AuthWindowException(
        'In-app sign-in window is not available on this platform.',
        code: 'webview_unavailable',
      );
    } on PlatformException catch (err) {
      _pendingAuth = null;
      _channel.setMethodCallHandler(null);
      throw AuthWindowException(
        err.message ?? 'Could not open the sign-in window.',
        code: err.code,
      );
    }

    return completer.future;
  }

  Future<void> closeAuthWindow() async {
    final completer = _pendingAuth;
    _pendingAuth = null;
    _channel.setMethodCallHandler(null);
    if (completer != null && !completer.isCompleted) {
      completer.complete(null);
    }
    await _closeNativeWindowSilently();
  }

  Future<void> setAuthWindowTitle(String title) async {
    try {
      await _channel.invokeMethod<void>(
        'setAuthWindowTitle',
        <String, dynamic>{'title': title},
      );
    } on MissingPluginException {
      // Ignore on platforms without a native auth window.
    } on PlatformException {
      // Ignore transient window title errors.
    }
  }

  void dispose() {
    unawaited(closeAuthWindow());
    _channel.setMethodCallHandler(null);
  }

  Future<void> _closeNativeWindowSilently() async {
    try {
      await _channel.invokeMethod<void>('closeAuthWindow');
    } on MissingPluginException {
      // Ignore on platforms without a native auth window.
    } on PlatformException {
      // Ignore transient window close errors.
    }
  }

  Future<dynamic> _handleCallback(MethodCall call) async {
    switch (call.method) {
      case 'onStorageSnapshot':
        await _handleStorageSnapshot(call.arguments);
        return null;
      case 'onAuthWindowClosed':
        final completer = _pendingAuth;
        _pendingAuth = null;
        _channel.setMethodCallHandler(null);
        if (completer != null && !completer.isCompleted) {
          completer.complete(null);
        }
        return null;
      case 'onAuthError':
        final message = _extractErrorMessage(call.arguments);
        final completer = _pendingAuth;
        _pendingAuth = null;
        _channel.setMethodCallHandler(null);
        await _closeNativeWindowSilently();
        if (completer != null && !completer.isCompleted) {
          completer.completeError(AuthWindowException(message));
        }
        return null;
      default:
        return null;
    }
  }

  Future<void> _handleStorageSnapshot(dynamic arguments) async {
    if (arguments is! Map) return;

    String? obf;
    String? raw;
    String? origin;

    final jsonPayload = arguments['json'];
    if (jsonPayload is String && jsonPayload.isNotEmpty) {
      try {
        dynamic decoded = jsonDecode(jsonPayload);
        // Windows WebView2 ExecuteScript JSON-encodes string return values.
        if (decoded is String) {
          decoded = jsonDecode(decoded);
        }
        if (decoded is! Map) return;
        obf = decoded['obf'] is String ? decoded['obf'] as String : null;
        raw = decoded['raw'] is String ? decoded['raw'] as String : null;
        origin = decoded['origin'] is String
            ? decoded['origin'] as String
            : null;
      } on FormatException {
        return;
      }
    } else {
      obf = arguments['obf'] is String ? arguments['obf'] as String : null;
      raw = arguments['raw'] is String ? arguments['raw'] as String : null;
      origin = arguments['origin'] is String
          ? arguments['origin'] as String
          : null;
    }

    if (origin != null && origin.isNotEmpty && !_isAllowedOrigin(origin)) {
      return;
    }

    final now = _clock();
    final session = YapperStorageCodec.extractSessionFromStorage(
      obfuscated: obf,
      legacyRaw: raw,
      now: now,
    );
    if (session == null || session.isExpired(now)) return;

    if (session.requiresMfaAal2) {
      unawaited(setAuthWindowTitle('Finish 2FA verification — Piko'));
      return;
    }

    final completer = _pendingAuth;
    _pendingAuth = null;
    _channel.setMethodCallHandler(null);
    await _closeNativeWindowSilently();
    if (completer != null && !completer.isCompleted) {
      completer.complete(session);
    }
  }

  String _extractErrorMessage(dynamic arguments) {
    if (arguments is Map && arguments['message'] is String) {
      final msg = (arguments['message'] as String).trim();
      if (msg.isNotEmpty) return msg;
    }
    if (arguments is String && arguments.trim().isNotEmpty) {
      return arguments.trim();
    }
    return 'Sign-in could not be completed. Please try again.';
  }
}
