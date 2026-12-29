import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/auth_controller.dart';
import '../features/auth/login_screen.dart';
import '../features/settings/settings_controller.dart';
import '../features/startup/alpha_notice_gate.dart';
import '../features/updates/update_widgets.dart';
import '../features/workspace/widgets/workspace_shell.dart';
import '../features/workspace/widgets/message_formatters.dart';
import '../ui/piko_ui.dart';
import 'theme.dart';

class PikoApp extends ConsumerWidget {
  const PikoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider);
    final auth = ref.watch(authControllerProvider);
    final preset = settings.themePreset;

    return PikoCosmeticsScope(
      config: settings.cosmeticsConfig,
      child: MaterialApp(
        title: 'Piko',
        debugShowCheckedModeBanner: false,
        theme: PikoTheme.customized(
          preset,
          primaryColor:
              parseHexColor(settings.primaryColorHex) ??
              PikoColors.defaultAccent,
          fontFamily: settings.fontFamily,
          highContrast: settings.highContrast,
        ),
        home: PikoUpdateGate(
          child: AlphaNoticeGate(
            child: auth.isSignedIn
                ? const WorkspaceShell()
                : const LoginScreen(),
          ),
        ),
      ),
    );
  }
}
