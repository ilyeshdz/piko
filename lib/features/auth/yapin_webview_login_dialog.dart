import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../app/theme.dart';
import '../../core/auth/session_models.dart';
import '../../core/auth/yapper_storage_codec.dart';
import '../../core/config/yapin_endpoints.dart';

/// Embedded browser dialog used on macOS to complete Yapin' login, Cloudflare
/// Turnstile, passkeys, Google Sign-In, and 2FA natively against `yapin.gg`,
/// then capture the resulting Supabase session from `localStorage`.
class YapinWebViewLoginDialog extends StatefulWidget {
  const YapinWebViewLoginDialog({super.key});

  static bool get isSupported => WebViewPlatform.instance != null;

  static Future<YapinSession?> show(BuildContext context) {
    return showDialog<YapinSession>(
      context: context,
      barrierDismissible: true,
      builder: (_) => const YapinWebViewLoginDialog(),
    );
  }

  @override
  State<YapinWebViewLoginDialog> createState() =>
      _YapinWebViewLoginDialogState();
}

class _YapinWebViewLoginDialogState extends State<YapinWebViewLoginDialog> {
  WebViewController? _controller;
  Timer? _pollTimer;
  bool _capturing = false;
  bool _completed = false;
  bool _loading = true;
  String _statusMessage =
      "Sign in on Yapin' — Piko will capture your session automatically.";

  @override
  void initState() {
    super.initState();
    if (!YapinWebViewLoginDialog.isSupported) return;

    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) setState(() => _loading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
            unawaited(_probeLocalStorage());
          },
        ),
      )
      ..loadRequest(Uri.parse('${YapinEndpoints.webBaseUrl}/'));

    _controller = controller;
    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 1200),
      (_) => unawaited(_probeLocalStorage()),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _probeLocalStorage() async {
    final controller = _controller;
    if (controller == null || _capturing || _completed) return;
    _capturing = true;
    try {
      final result = await controller.runJavaScriptReturningResult('''
        (function() {
          try {
            return JSON.stringify({
              obf: localStorage.getItem('${YapinEndpoints.storageKeyObfuscated}'),
              raw: localStorage.getItem('${YapinEndpoints.storageKeyLegacy}')
            });
          } catch (e) {
            return '{}';
          }
        })()
      ''');

      final jsonString = _unwrapJsString(result);
      if (jsonString == null || jsonString.isEmpty) return;

      final payload = jsonDecode(jsonString);
      if (payload is! Map) return;
      final session = YapperStorageCodec.extractSessionFromStorage(
        obfuscated: payload['obf'] is String ? payload['obf'] as String : null,
        legacyRaw: payload['raw'] is String ? payload['raw'] as String : null,
      );
      if (session == null) return;

      if (session.requiresMfaAal2) {
        if (mounted) {
          setState(() {
            _statusMessage =
                '2FA required — please enter your authenticator code on the page.';
          });
        }
        return;
      }

      _completed = true;
      _pollTimer?.cancel();
      if (mounted) {
        Navigator.of(context).pop(session);
      }
    } on Object {
      // Ignore transient JS errors while the page navigates.
    } finally {
      _capturing = false;
    }
  }

  String? _unwrapJsString(Object result) {
    final raw = result.toString();
    if (raw == 'null' || raw == 'undefined') return null;
    if (raw.startsWith('{')) return raw;
    if (raw.startsWith('"') && raw.endsWith('"')) {
      try {
        final decoded = jsonDecode(raw);
        return decoded is String ? decoded : null;
      } on FormatException {
        return null;
      }
    }
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final controller = _controller;

    return Dialog(
      backgroundColor: colors.sidebarBg,
      insetPadding: const EdgeInsets.all(28),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.border),
      ),
      child: SizedBox(
        width: 960,
        height: 680,
        child: Column(
          children: <Widget>[
            Container(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: colors.border)),
              ),
              child: Row(
                children: <Widget>[
                  Icon(Icons.lock_outline, size: 17, color: colors.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _statusMessage,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (_loading)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colors.accent,
                        ),
                      ),
                    ),
                  if (controller != null)
                    IconButton(
                      tooltip: 'Reload',
                      icon: Icon(
                        Icons.refresh,
                        size: 18,
                        color: colors.textSecondary,
                      ),
                      onPressed: () => controller.reload(),
                    ),
                  IconButton(
                    tooltip: 'Close',
                    icon: Icon(
                      Icons.close,
                      size: 18,
                      color: colors.textSecondary,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: controller == null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              Icons.web_asset_off_outlined,
                              size: 40,
                              color: colors.textMuted,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'Embedded browser login is unavailable on this platform.',
                              style: TextStyle(
                                color: colors.textPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Use the "Import Session" tab to paste your session JSON or refresh token.',
                              style: TextStyle(
                                color: colors.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(14),
                      ),
                      child: WebViewWidget(controller: controller),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
