import 'dart:async';

import 'package:flutter/services.dart';

import '../auth/session_models.dart';
import '../auth/yapper_storage_codec.dart';
import '../config/yapin_endpoints.dart';

/// Bridge to a real native macOS `NSWindow` + `WKWebView` (and system browser
/// launcher) via `MethodChannel('dev.piko/native_browser')`.
///
/// Using a top-level native window avoids Flutter macOS PlatformView focus and
/// mouse-hit-testing limitations so Turnstile, Google Sign-In popups, typing,
/// scrolling, and clipboard shortcuts behave natively.
class NativeBrowserBridge {
  NativeBrowserBridge({
    MethodChannel? channel,
  }) : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'dev.piko/native_browser';

  final MethodChannel _channel;
  Completer<YapinSession?>? _pendingAuth;

  /// Opens the native browser sign-in window and resolves with the captured
  /// [YapinSession] once authentication (including 2FA `aal2`, if enabled)
  /// finishes, or `null` if the user closes the window or the platform lacks
  /// native bridge support.
  Future<YapinSession?> signInWithAuthWindow({
    String url = '${YapinEndpoints.webBaseUrl}/?auth=in',
    String title = "Sign in to Yapin' — Piko",
  }) async {
    if (_pendingAuth != null && !_pendingAuth!.isCompleted) {
      return _pendingAuth!.future;
    }

    final completer = Completer<YapinSession?>();
    _pendingAuth = completer;

    _channel.setMethodCallHandler(_handleCallback);

    try {
      await _channel.invokeMethod<bool>(
        'openAuthWindow',
        <String, dynamic>{'url': url, 'title': title},
      );
    } on MissingPluginException {
      _finishAuth(null);
      return null;
    } on PlatformException {
      _finishAuth(null);
      return null;
    }

    return completer.future;
  }

  Future<void> closeAuthWindow() async {
    try {
      await _channel.invokeMethod<void>('closeAuthWindow');
    } on MissingPluginException {
      // Ignore on unsupported platforms.
    } on PlatformException {
      // Ignore native close failures.
    }
    _finishAuth(null);
  }

  Future<bool> openExternalUrl(String url) async {
    try {
      final opened = await _channel.invokeMethod<bool>(
        'openExternalUrl',
        <String, dynamic>{'url': url},
      );
      return opened ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<dynamic> _handleCallback(MethodCall call) async {
    switch (call.method) {
      case 'onStorageSnapshot':
        final args = call.arguments;
        if (args is! Map) return null;
        final obf = args['obf'] is String ? args['obf'] as String : null;
        final raw = args['raw'] is String ? args['raw'] as String : null;
        final session = YapperStorageCodec.extractSessionFromStorage(
          obfuscated: obf,
          legacyRaw: raw,
        );
        if (session == null) return null;

        if (session.requiresMfaAal2) {
          try {
            await _channel.invokeMethod<void>(
              'setAuthWindowTitle',
              const <String, dynamic>{
                'title': "Sign in to Yapin' — Complete 2FA",
              },
            );
          } on Object {
            // Keep waiting for the upgraded aal2 session.
          }
          return null;
        }

        try {
          await _channel.invokeMethod<void>('closeAuthWindow');
        } on Object {
          // Even if closing fails, deliver the captured session.
        }
        _finishAuth(session);
        return null;

      case 'onAuthWindowClosed':
        _finishAuth(null);
        return null;

      default:
        return null;
    }
  }

  void _finishAuth(YapinSession? session) {
    final completer = _pendingAuth;
    _pendingAuth = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete(session);
    }
    _channel.setMethodCallHandler(null);
  }
}
