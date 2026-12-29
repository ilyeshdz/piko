import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/session_models.dart';
import '../../core/auth/session_storage.dart';
import '../../core/auth/yapin_auth_client.dart';
import '../../core/auth/yapper_storage_codec.dart';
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
    this.captchaRequired = false,
  });

  final AuthStatus status;
  final YapinSession? session;
  final String? deviceId;
  final String? errorMessage;
  final bool captchaRequired;

  bool get isSignedIn =>
      status == AuthStatus.authenticated || status == AuthStatus.demo;

  AuthState copyWith({
    AuthStatus? status,
    YapinSession? session,
    bool clearSession = false,
    String? deviceId,
    String? errorMessage,
    bool clearError = false,
    bool? captchaRequired,
  }) {
    return AuthState(
      status: status ?? this.status,
      session: clearSession ? null : (session ?? this.session),
      deviceId: deviceId ?? this.deviceId,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      captchaRequired: captchaRequired ?? this.captchaRequired,
    );
  }
}

final sessionStorageProvider = Provider<SessionStorage>(
  (ref) => SharedPrefsSessionStorage(),
);

final yapinAuthClientProvider = Provider<YapinAuthClient>(
  (ref) => YapinAuthClient(),
);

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
  SessionStorage get _storage => ref.read(sessionStorageProvider);
  YapinAuthClient get _authClient => ref.read(yapinAuthClientProvider);
  DateTime Function() get _clock => ref.read(authClockProvider);

  Future<void> signInWithWebView() async {
    final previousStatus = state.status;
    final previousSession = state.session;
    state = state.copyWith(
      status: AuthStatus.authenticating,
      clearError: true,
      captchaRequired: false,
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
        errorMessage: 'Your account has 2FA enabled. Please finish verifying via the sign-in window.',
      );
      return;
    }

    state = AuthState(
      status: AuthStatus.authenticated,
      session: active,
      deviceId: deviceId,
    );
  }

  Future<void> signInWithCredentials({
    required String identifier,
    required String password,
    String? captchaToken,
  }) async {
    final trimmed = identifier.trim();
    if (trimmed.isEmpty || password.isEmpty) {
      state = state.copyWith(
        errorMessage: 'Please enter both your email/username and password.',
        captchaRequired: false,
      );
      return;
    }

    state = state.copyWith(
      status: AuthStatus.authenticating,
      clearError: true,
      captchaRequired: false,
    );

    try {
      final isEmail = trimmed.contains('@') && trimmed.contains('.');
      final session = isEmail
          ? await _authClient.signInWithEmail(
              email: trimmed,
              password: password,
              captchaToken: captchaToken,
            )
          : await _authClient.signInWithUsername(
              username: trimmed,
              password: password,
              captchaToken: captchaToken,
            );
      await acceptSession(session);
    } on YapinAuthException catch (err) {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        deviceId: state.deviceId,
        errorMessage: err.requiresCaptcha
            ? 'Cloudflare Turnstile bot check is required for direct login. Use the sign-in window instead.'
            : err.message,
        captchaRequired: err.requiresCaptcha,
      );
    }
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
      captchaRequired: false,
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
      await acceptSession(session);
    } on FormatException {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        deviceId: state.deviceId,
        errorMessage: 'Could not parse session JSON or encoded storage value.',
      );
    } on YapinAuthException catch (err) {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        deviceId: state.deviceId,
        errorMessage: err.message,
      );
    }
  }

  Future<void> acceptSession(YapinSession session) async {
    final deviceId = state.deviceId ?? await _storage.readOrCreateDeviceId();
    await _storage.writeSession(session);
    if (session.requiresMfaAal2) {
      state = AuthState(
        status: AuthStatus.mfaRequired,
        session: session,
        deviceId: deviceId,
        errorMessage: '2FA verification is required (aal2). Complete sign-in in the sign-in window.',
      );
      return;
    }
    state = AuthState(
      status: AuthStatus.authenticated,
      session: session,
      deviceId: deviceId,
    );
  }

  Future<String?> refreshActiveSession() async {
    final current = state.session;
    if (current == null) return null;
    try {
      final refreshed = await _authClient.refreshSession(current.refreshToken);
      await _storage.writeSession(refreshed);
      if (refreshed.requiresMfaAal2) {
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
      return refreshed.accessToken;
    } on YapinAuthException {
      await _storage.clearSession();
      state = AuthState(
        status: AuthStatus.unauthenticated,
        deviceId: state.deviceId,
        errorMessage: 'Your session expired. Please sign in again.',
      );
      return null;
    }
  }

  void enterDemoMode() {
    state = AuthState(status: AuthStatus.demo, deviceId: state.deviceId);
  }

  void markMfaRequired() {
    if (state.status == AuthStatus.demo) return;
    state = state.copyWith(
      status: AuthStatus.mfaRequired,
      errorMessage:
          '2FA verification is required (aal2) before accessing Yapin\' data.',
    );
  }

  void clearError() {
    state = state.copyWith(clearError: true, captchaRequired: false);
  }

  Future<void> signOut() async {
    final token = state.session?.accessToken;
    if (token != null && token.isNotEmpty && state.status != AuthStatus.demo) {
      await _authClient.signOut(token);
    }
    await _storage.clearSession();
    state = AuthState(
      status: AuthStatus.unauthenticated,
      deviceId: state.deviceId,
    );
  }
}
