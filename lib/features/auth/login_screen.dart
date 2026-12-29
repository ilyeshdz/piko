import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import 'auth_controller.dart';
import 'yapin_webview_login_dialog.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
  });

  final VoidCallback onToggleTheme;
  final bool isDarkMode;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();
  final _importController = TextEditingController();
  bool _showAdvanced = false;
  int _advancedTab = 0;

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    _importController.dispose();
    super.dispose();
  }

  Future<void> _openBrowserLogin() async {
    final session = await YapinWebViewLoginDialog.show(context);
    if (session != null && mounted) {
      await ref.read(authControllerProvider.notifier).acceptSession(session);
    }
  }

  void _submitCredentials() {
    ref.read(authControllerProvider.notifier).signInWithCredentials(
          identifier: _identifierController.text,
          password: _passwordController.text,
        );
  }

  void _submitImport() {
    ref
        .read(authControllerProvider.notifier)
        .importRawSessionInput(_importController.text);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final colors = context.pikoColors;
    final isBusy = auth.status == AuthStatus.authenticating ||
        auth.status == AuthStatus.initializing;

    return Scaffold(
      backgroundColor: colors.railBg,
      body: Stack(
        children: <Widget>[
          Positioned(
            top: 16,
            right: 20,
            child: IconButton(
              tooltip: widget.isDarkMode
                  ? 'Switch to light theme'
                  : 'Switch to dark theme',
              onPressed: widget.onToggleTheme,
              icon: Icon(
                widget.isDarkMode
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined,
                color: colors.textSecondary,
                size: 20,
              ),
            ),
          ),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Container(
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    color: colors.sidebarBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: colors.border),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: colors.accent,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Center(
                              child: Text(
                                'P',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 21,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  'Piko',
                                  style: TextStyle(
                                    color: colors.textPrimary,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                Text(
                                  "Fast, lightweight desktop client for Yapin'",
                                  style: TextStyle(
                                    color: colors.textMuted,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      if (auth.errorMessage != null) ...<Widget>[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colors.danger.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: colors.danger.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Icon(
                                Icons.info_outline,
                                size: 17,
                                color: colors.danger,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  auth.errorMessage!,
                                  style: TextStyle(
                                    color: colors.textPrimary,
                                    fontSize: 12.5,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      FilledButton.icon(
                        onPressed: isBusy ? null : _openBrowserLogin,
                        style: FilledButton.styleFrom(
                          backgroundColor: colors.accent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(Icons.open_in_browser, size: 18),
                        label: const Text(
                          "Sign in with Yapin' (Browser Window)",
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: isBusy
                            ? null
                            : () => ref
                                .read(authControllerProvider.notifier)
                                .enterDemoMode(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.textPrimary,
                          side: BorderSide(color: colors.border),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: Icon(
                          Icons.play_arrow_rounded,
                          size: 19,
                          color: colors.accent,
                        ),
                        label: const Text(
                          'Explore Demo Workspace',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(height: 18),
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () =>
                            setState(() => _showAdvanced = !_showAdvanced),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: <Widget>[
                              Icon(
                                _showAdvanced
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                                size: 18,
                                color: colors.textMuted,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Direct Login / Import Session',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: colors.textSecondary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_showAdvanced) ...<Widget>[
                        const SizedBox(height: 10),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: _TabPill(
                                label: 'Credentials',
                                selected: _advancedTab == 0,
                                onTap: () => setState(() => _advancedTab = 0),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _TabPill(
                                label: 'Import Session',
                                selected: _advancedTab == 1,
                                onTap: () => setState(() => _advancedTab = 1),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (_advancedTab == 0) ...<Widget>[
                          TextField(
                            controller: _identifierController,
                            enabled: !isBusy,
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 13.5,
                            ),
                            decoration: const InputDecoration(
                              hintText: 'Email or username',
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _passwordController,
                            enabled: !isBusy,
                            obscureText: true,
                            onSubmitted: (_) => _submitCredentials(),
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 13.5,
                            ),
                            decoration: const InputDecoration(
                              hintText: 'Password',
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Note: Direct login may ask for Cloudflare Turnstile. Use the browser window if prompted.',
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 11.5,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: isBusy ? null : _submitCredentials,
                            style: FilledButton.styleFrom(
                              backgroundColor: colors.activeItemBg,
                              foregroundColor: colors.textPrimary,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: isBusy
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('Sign in'),
                          ),
                        ] else ...<Widget>[
                          TextField(
                            controller: _importController,
                            enabled: !isBusy,
                            maxLines: 4,
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 12.5,
                              fontFamily: 'monospace',
                            ),
                            decoration: const InputDecoration(
                              hintText:
                                  'Paste session JSON, yp:1n00fw value, or refresh token',
                            ),
                          ),
                          const SizedBox(height: 10),
                          FilledButton(
                            onPressed: isBusy ? null : _submitImport,
                            style: FilledButton.styleFrom(
                              backgroundColor: colors.activeItemBg,
                              foregroundColor: colors.textPrimary,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: const Text('Import & Continue'),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? colors.accentSoft : colors.composerBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? colors.accent : colors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? colors.accent : colors.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
