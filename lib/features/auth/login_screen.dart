import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/yapin_endpoints.dart';
import '../../core/platform/window_bridge.dart';
import '../../ui/piko_ui.dart';
import '../auth/auth_controller.dart';
import '../settings/settings_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();
  final _importController = TextEditingController();
  bool _showOtherOptions = false;
  int _optionTab = 0;
  bool _waitingBrowserAuth = false;

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    _importController.dispose();
    super.dispose();
  }

  Future<void> _openNativeAuthWindow() async {
    setState(() => _waitingBrowserAuth = true);
    try {
      final session = await ref
          .read(nativeBrowserBridgeProvider)
          .signInWithAuthWindow();
      if (!mounted) return;
      if (session != null) {
        await ref.read(authControllerProvider.notifier).acceptSession(session);
      }
    } finally {
      if (mounted) {
        setState(() => _waitingBrowserAuth = false);
      }
    }
  }

  Future<void> _openSystemBrowser() async {
    await ref
        .read(nativeBrowserBridgeProvider)
        .openExternalUrl('${YapinEndpoints.webBaseUrl}/?auth=in');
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
    final windowBridge = ref.read(windowBridgeProvider);
    final settings = ref.watch(settingsControllerProvider);
    final colors = context.pikoColors;
    final isBusy = _waitingBrowserAuth ||
        auth.status == AuthStatus.authenticating ||
        auth.status == AuthStatus.initializing;

    return Scaffold(
      backgroundColor: colors.railBg,
      body: Column(
        children: <Widget>[
          PikoWindowTitleBar(
            title: 'Piko',
            onStartDragging: windowBridge.startDragging,
            onDoubleTapZoom: windowBridge.zoom,
          ),
          Expanded(
            child: Stack(
              children: <Widget>[
                Positioned(
                  top: 12,
                  right: 16,
                  child: PikoIconButton(
                    icon: settings.themePreset.isDark
                        ? Icons.light_mode_outlined
                        : Icons.dark_mode_outlined,
                    tooltip: 'Cycle theme (${settings.themePreset.label})',
                    tooltipDirection: PikoTooltipDirection.bottom,
                    onPressed: () => ref
                        .read(settingsControllerProvider.notifier)
                        .cycleTheme(),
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
                          borderRadius: BorderRadius.circular(PikoRadii.xl),
                          border: Border.all(color: colors.borderStrong),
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
                                    gradient: const LinearGradient(
                                      colors: <Color>[
                                        Color(0xFF4E5CF6),
                                        Color(0xFF2B3595),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    borderRadius: BorderRadius.circular(11),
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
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
                                        "Alternative desktop client for Yapin'",
                                        style: TextStyle(
                                          color: colors.textMuted,
                                          fontSize: 12.5,
                                        ),
                                        overflow: TextOverflow.ellipsis,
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
                                  borderRadius:
                                      BorderRadius.circular(PikoRadii.md),
                                  border: Border.all(
                                    color:
                                        colors.danger.withValues(alpha: 0.35),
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
                            PikoButton(
                              label: _waitingBrowserAuth
                                  ? 'Waiting for sign-in window…'
                                  : "Sign in with Yapin'",
                              icon: Icons.open_in_new_rounded,
                              loading: _waitingBrowserAuth,
                              expand: true,
                              onPressed: isBusy ? null : _openNativeAuthWindow,
                            ),
                            const SizedBox(height: 10),
                            PikoButton(
                              label: 'Explore Demo Workspace',
                              icon: Icons.play_arrow_rounded,
                              variant: PikoButtonVariant.secondary,
                              expand: true,
                              onPressed: isBusy
                                  ? null
                                  : () => ref
                                      .read(authControllerProvider.notifier)
                                      .enterDemoMode(),
                            ),
                            const SizedBox(height: 18),
                            InkWell(
                              borderRadius: BorderRadius.circular(PikoRadii.sm),
                              onTap: () => setState(
                                () => _showOtherOptions = !_showOtherOptions,
                              ),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 6),
                                child: Row(
                                  children: <Widget>[
                                    Icon(
                                      _showOtherOptions
                                          ? Icons.expand_less
                                          : Icons.expand_more,
                                      size: 18,
                                      color: colors.textMuted,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        'Other Sign-In Options',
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
                            if (_showOtherOptions) ...<Widget>[
                              const SizedBox(height: 10),
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: _TabPill(
                                      label: 'Import Session',
                                      selected: _optionTab == 0,
                                      onTap: () =>
                                          setState(() => _optionTab = 0),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _TabPill(
                                      label: 'Credentials',
                                      selected: _optionTab == 1,
                                      onTap: () =>
                                          setState(() => _optionTab = 1),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              if (_optionTab == 0) ...<Widget>[
                                PikoButton(
                                  label: 'Open yapin.gg in Default Browser',
                                  icon: Icons.public_rounded,
                                  variant: PikoButtonVariant.secondary,
                                  size: PikoButtonSize.sm,
                                  expand: true,
                                  onPressed: _openSystemBrowser,
                                ),
                                const SizedBox(height: 10),
                                PikoInput(
                                  controller: _importController,
                                  enabled: !isBusy,
                                  maxLines: 3,
                                  monospace: true,
                                  hintText:
                                      'Paste session JSON, yp:1n00fw value, or refresh token',
                                ),
                                const SizedBox(height: 10),
                                PikoButton(
                                  label: 'Import & Continue',
                                  variant: PikoButtonVariant.secondary,
                                  expand: true,
                                  onPressed: isBusy ? null : _submitImport,
                                ),
                              ] else ...<Widget>[
                                PikoInput(
                                  controller: _identifierController,
                                  enabled: !isBusy,
                                  hintText: 'Email or username',
                                ),
                                const SizedBox(height: 10),
                                PikoInput(
                                  controller: _passwordController,
                                  enabled: !isBusy,
                                  obscureText: true,
                                  hintText: 'Password',
                                  onSubmitted: (_) => _submitCredentials(),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Note: Direct login may require Cloudflare Turnstile. Use "Sign in with Yapin\'" for a native macOS browser window.',
                                  style: TextStyle(
                                    color: colors.textMuted,
                                    fontSize: 11.5,
                                    height: 1.35,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                PikoButton(
                                  label: 'Sign in',
                                  variant: PikoButtonVariant.secondary,
                                  expand: true,
                                  loading: isBusy,
                                  onPressed: isBusy ? null : _submitCredentials,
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
      borderRadius: BorderRadius.circular(PikoRadii.sm + 1),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? colors.accentSoft : colors.composerBg,
          borderRadius: BorderRadius.circular(PikoRadii.sm + 1),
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
