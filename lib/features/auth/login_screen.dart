import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/window_bridge.dart';
import '../../ui/piko_ui.dart';
import '../auth/auth_controller.dart';
import '../settings/settings_controller.dart';
import '../updates/update_widgets.dart';

class LoginScreen extends ConsumerWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final settings = ref.watch(settingsControllerProvider);
    final colors = context.pikoColors;
    final windowBridge = ref.read(windowBridgeProvider);
    final isBusy =
        auth.status == AuthStatus.authenticating ||
        auth.status == AuthStatus.initializing;

    final subtitle = switch (auth.status) {
      AuthStatus.authenticating => "Complete sign-in in the Yapin' window.",
      AuthStatus.mfaRequired => 'Finish 2FA verification to continue.',
      _ => 'Sign in with email, username, or Google.',
    };

    final buttonLabel = switch (auth.status) {
      AuthStatus.initializing => 'Loading account…',
      AuthStatus.authenticating => 'Waiting for sign-in…',
      AuthStatus.mfaRequired => 'Continue 2FA sign-in',
      _ => "Sign in to Yapin'",
    };

    return Scaffold(
      backgroundColor: colors.railBg,
      body: Column(
        children: <Widget>[
          PikoWindowTitleBar(
            title: 'Piko',
            trailing: const PikoUpdateTitlebarAction(),
            onStartDragging: windowBridge.startDragging,
            onDoubleTapZoom: windowBridge.zoom,
          ),
          const PikoUpdateBar(),
          Expanded(
            child: Stack(
              children: <Widget>[
                Positioned(
                  top: 12,
                  right: 16,
                  child: PikoIconButton(
                    icon: settings.themePreset.isDark
                        ? LucideIcons.sun
                        : LucideIcons.moon,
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
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          const Center(
                            child: PikoLogo(size: 92),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            "Sign in to Yapin'",
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 23,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            subtitle,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 13,
                            ),
                          ),
                          if (auth.errorMessage != null) ...<Widget>[
                            const SizedBox(height: 20),
                            Text(
                              auth.errorMessage!,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: colors.danger,
                                fontSize: 12.5,
                                height: 1.4,
                              ),
                            ),
                          ],
                          const SizedBox(height: 24),
                          PikoButton(
                            label: buttonLabel,
                            icon: LucideIcons.logIn,
                            loading: isBusy,
                            expand: true,
                            onPressed: isBusy
                                ? null
                                : () => ref
                                      .read(authControllerProvider.notifier)
                                      .signInWithWebView(),
                          ),
                          if (auth.status ==
                              AuthStatus.authenticating) ...<Widget>[
                            const SizedBox(height: 12),
                            Center(
                              child: PikoButton(
                                label: 'Cancel',
                                variant: PikoButtonVariant.ghost,
                                size: PikoButtonSize.sm,
                                onPressed: () => ref
                                    .read(authControllerProvider.notifier)
                                    .cancelSignIn(),
                              ),
                            ),
                          ],
                        ],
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
