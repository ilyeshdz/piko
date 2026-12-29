import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/session_models.dart';
import '../../core/auth/session_storage.dart';
import '../../core/auth/yapin_auth_client.dart';
import '../../core/auth/yapper_storage_codec.dart';
import '../../core/cache/piko_cache_store.dart';
import '../../core/platform/native_browser_bridge.dart';

enum AuthStatus {
  initializing,
  unauthenticated,
  authenticating,
  mfaRequired,
  authenticated,
  demo,
}

class AuthState {
  const AuthState({
    required this.status,
    this.session,
    this.deviceId,
    this.errorMessage,
  });

  final AuthStatus status;
  final YapinSession? session;
  final String? deviceId;
  final String? errorMessage;

  bool get isSignedIn =>
      status == AuthStatus.authenticated || status == AuthStatus.demo;

  AuthState copyWith({
    AuthStatus? status,
    YapinSession? session,
    bool clearSession = false,
    String? deviceId,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      session: clearSession ? null : (session ?? this.session),
      deviceId: deviceId ?? this.deviceId,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final sessionStorageProvider = Provider<SessionStorage>(
  (ref) => SharedPrefsSessionStorage(),
);

final yapinAuthClientProvider = Provider<YapinAuthClient>((ref) {
  final client = YapinAuthClient();
  ref.onDispose(client.close);
  return client;
});

final nativeBrowserBridgeProvider = Provider<NativeBrowserBridge>((ref) {
  final bridge = NativeBrowserBridge();
  ref.onDispose(bridge.dispose);
  return bridge;
});

final authClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

class AuthController extends Notifier<AuthState> {
  Future<String?>? _refreshInFlight;
  Timer? _proactiveRefreshTimer;

  SessionStorage get _storage => ref.read(sessionStorageProvider);
  YapinAuthClient get _authClient => ref.read(yapinAuthClientProvider);
  DateTime Function() get _clock => ref.read(authClockProvider);

  void _scheduleProactiveRefresh(YapinSession? session) {
    _proactiveRefreshTimer?.cancel();
    _proactiveRefreshTimer = null;
    if (session == null || state.status != AuthStatus.authenticated) return;
    final delay =
        session.expiresAt.difference(_clock().toUtc()) -
        const Duration(seconds: 90);
    if (delay > Duration.zero && delay < const Duration(days: 7)) {
      _proactiveRefreshTimer = Timer(delay, () {
        if (!ref.mounted) return;
        unawaited(refreshActiveSession());
      });
    }
  }

  Future<void> signInWithWebView() async {
    final previousStatus = state.status;
    final previousSession = state.session;
    state = state.copyWith(
      status: AuthStatus.authenticating,
      clearError: true,
    );

    try {
      final session = await ref
          .read(nativeBrowserBridgeProvider)
          .signInWithAuthWindow(clock: _clock);
      if (!ref.mounted) return;
      if (session == null) {
        if (previousStatus == AuthStatus.mfaRequired &&
            previousSession != null) {
          state = AuthState(
            status: AuthStatus.mfaRequired,
            session: previousSession,
            deviceId: state.deviceId,
          );
        } else {
          state = AuthState(
            status: AuthStatus.unauthenticated,
            deviceId: state.deviceId,
          );
        }
        return;
      }

      var activeSession = session;
      if (session.needsRefresh(_clock())) {
        try {
          activeSession = await _authClient.refreshSession(
            session.refreshToken,
          );
        } on YapinAuthException {
          if (session.isExpired(_clock())) rethrow;
          activeSession = session;
        }
      }
      if (!ref.mounted) return;
      await acceptSession(activeSession);
    } on AuthWindowException catch (err) {
      if (!ref.mounted) return;
      state = AuthState(
        status: previousStatus == AuthStatus.mfaRequired
            ? AuthStatus.mfaRequired
            : AuthStatus.unauthenticated,
        session: previousStatus == AuthStatus.mfaRequired
            ? previousSession
            : null,
        deviceId: state.deviceId,
        errorMessage: err.message,
      );
    } on YapinAuthException catch (err) {
      if (!ref.mounted) return;
      state = AuthState(
        status: AuthStatus.unauthenticated,
        deviceId: state.deviceId,
        errorMessage: err.message,
      );
    } on Object {
      if (!ref.mounted) return;
      state = AuthState(
        status: AuthStatus.unauthenticated,
        deviceId: state.deviceId,
        errorMessage: 'Sign-in could not be completed. Please try again.',
      );
    }
  }

  Future<void> cancelSignIn() async {
    await ref.read(nativeBrowserBridgeProvider).closeAuthWindow();
    if (ref.mounted && state.status == AuthStatus.authenticating) {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        deviceId: state.deviceId,
      );
    }
  }

  @override
  AuthState build() {
    ref.onDispose(() {
      _proactiveRefreshTimer?.cancel();
      _proactiveRefreshTimer = null;
    });
    Future<void>.microtask(restoreSession);
    return const AuthState(status: AuthStatus.initializing);
  }

  Future<void> restoreSession() async {
    final storage = _storage;
    final authClient = _authClient;
    final clock = _clock;

    final deviceId = await storage.readOrCreateDeviceId();
    if (!ref.mounted) return;
    final saved = await storage.readSession();
    if (!ref.mounted) return;
    if (saved == null) {
      state = AuthState(status: AuthStatus.unauthenticated, deviceId: deviceId);
      return;
    }

    var active = saved;
    if (saved.needsRefresh(clock())) {
      try {
        active = await authClient.refreshSession(saved.refreshToken);
        if (!ref.mounted) return;
        await storage.writeSession(active);
        if (!ref.mounted) return;
      } on YapinAuthException catch (err) {
        if (!ref.mounted) return;
        if (err.isNetworkError) {
          if (!saved.isExpired(clock())) {
            state = AuthState(
              status: AuthStatus.authenticated,
              session: saved,
              deviceId: deviceId,
            );
            _scheduleProactiveRefresh(saved);
            return;
          }
          state = AuthState(
            status: AuthStatus.unauthenticated,
            deviceId: deviceId,
            errorMessage: err.message,
          );
          return;
        }
        await storage.clearSession();
        if (!ref.mounted) return;
        state = AuthState(
          status: AuthStatus.unauthenticated,
          deviceId: deviceId,
          errorMessage: err.message,
        );
        return;
      }
    }

    if (active.requiresMfaAal2) {
      state = AuthState(
        status: AuthStatus.mfaRequired,
        session: active,
        deviceId: deviceId,
        errorMessage:
            'Your account has 2FA enabled. Please finish verifying via the sign-in window.',
      );
      return;
    }

    state = AuthState(
      status: AuthStatus.authenticated,
      session: active,
      deviceId: deviceId,
    );
    _scheduleProactiveRefresh(active);
  }

  Future<void> importRawSessionInput(String rawInput) async {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      state = state.copyWith(
        errorMessage:
            'Paste a session JSON, yp:1n00fw value, or refresh token.',
      );
      return;
    }

    state = state.copyWith(
      status: AuthStatus.authenticating,
      clearError: true,
    );

    try {
      // 1. Try obfuscated `yp:1n00fw` or legacy session JSON directly.
      final extracted = YapperStorageCodec.extractSessionFromStorage(
        obfuscated: trimmed.startsWith('{') ? null : trimmed,
        legacyRaw: trimmed.startsWith('{') ? trimmed : null,
        now: _clock(),
      );
      if (extracted != null) {
        await acceptSession(extracted);
        return;
      }

      // 2. If it looks like JSON but failed above, report format error.
      if (trimmed.startsWith('{')) {
        jsonDecode(trimmed);
        throw const YapinAuthException(
          'Session JSON must include access_token, refresh_token, and user.id.',
        );
      }

      // 3. Otherwise treat as a Supabase refresh token.
      final session = await _authClient.refreshSession(trimmed);
      if (!ref.mounted) return;
      await acceptSession(session);
    } on FormatException {
      if (!ref.mounted) return;
      state = AuthState(
        status: AuthStatus.unauthenticated,
        deviceId: state.deviceId,
        errorMessage: 'Could not parse session JSON or encoded storage value.',
      );
    } on YapinAuthException catch (err) {
      if (!ref.mounted) return;
      state = AuthState(
        status: AuthStatus.unauthenticated,
        deviceId: state.deviceId,
        errorMessage: err.message,
      );
    }
  }

  Future<void> acceptSession(YapinSession session) async {
    final deviceId = state.deviceId ?? await _storage.readOrCreateDeviceId();
    if (!ref.mounted) return;
    await _storage.writeSession(session);
    if (!ref.mounted) return;
    if (session.requiresMfaAal2) {
      _proactiveRefreshTimer?.cancel();
      _proactiveRefreshTimer = null;
      state = AuthState(
        status: AuthStatus.mfaRequired,
        session: session,
        deviceId: deviceId,
        errorMessage:
            '2FA verification is required (aal2). Complete sign-in in the sign-in window.',
      );
      return;
    }
    state = AuthState(
      status: AuthStatus.authenticated,
      session: session,
      deviceId: deviceId,
    );
    _scheduleProactiveRefresh(session);
  }

  Future<String?> refreshActiveSession() {
    final existing = _refreshInFlight;
    if (existing != null) return existing;
    final future = _runRefreshActiveSession();
    _refreshInFlight = future;
    return future;
  }

  Future<String?> _runRefreshActiveSession() async {
    try {
      final current = state.session;
      if (current == null) return null;
      final refreshed = await _authClient.refreshSession(current.refreshToken);
      if (!ref.mounted) return null;
      await _storage.writeSession(refreshed);
      if (!ref.mounted) return null;
      if (refreshed.requiresMfaAal2) {
        _proactiveRefreshTimer?.cancel();
        _proactiveRefreshTimer = null;
        state = state.copyWith(
          status: AuthStatus.mfaRequired,
          session: refreshed,
        );
        return null;
      }
      state = state.copyWith(
        status: AuthStatus.authenticated,
        session: refreshed,
        clearError: true,
      );
      _scheduleProactiveRefresh(refreshed);
      return refreshed.accessToken;
    } on YapinAuthException catch (err) {
      if (!ref.mounted) return null;
      if (err.isNetworkError ||
          (err.statusCode != null && err.statusCode! >= 500)) {
        return null;
      }
      if (err.isPermanentAuthFailure) {
        _proactiveRefreshTimer?.cancel();
        _proactiveRefreshTimer = null;
        await _storage.clearSession();
        if (!ref.mounted) return null;
        state = AuthState(
          status: AuthStatus.unauthenticated,
          deviceId: state.deviceId,
          errorMessage: 'Your session expired. Please sign in again.',
        );
      }
      return null;
    } finally {
      _refreshInFlight = null;
    }
  }

  void enterDemoMode() {
    _proactiveRefreshTimer?.cancel();
    _proactiveRefreshTimer = null;
    state = AuthState(status: AuthStatus.demo, deviceId: state.deviceId);
  }

  void markMfaRequired() {
    if (state.status == AuthStatus.demo) return;
    _proactiveRefreshTimer?.cancel();
    _proactiveRefreshTimer = null;
    state = state.copyWith(
      status: AuthStatus.mfaRequired,
      errorMessage:
          '2FA verification is required (aal2) before accessing Yapin\' data.',
    );
  }

  Future<void> signOut() async {
    _proactiveRefreshTimer?.cancel();
    _proactiveRefreshTimer = null;
    final token = state.session?.accessToken;
    if (token != null && token.isNotEmpty && state.status != AuthStatus.demo) {
      await _authClient.signOut(token);
      if (!ref.mounted) return;
    }
    await ref.read(pikoCacheStoreProvider).clearAll();
    if (!ref.mounted) return;
    await _storage.clearSession();
    if (!ref.mounted) return;
    state = AuthState(
      status: AuthStatus.unauthenticated,
      deviceId: state.deviceId,
    );
  }
}
