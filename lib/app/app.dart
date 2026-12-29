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

class PikoApp extends ConsumerStatefulWidget {
  const PikoApp({super.key});

  @override
  ConsumerState<PikoApp> createState() => _PikoAppState();
}

class _PikoAppState extends ConsumerState<PikoApp> with WidgetsBindingObserver {
  bool _paused = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final shouldPause =
        state == AppLifecycleState.hidden || state == AppLifecycleState.paused;
    if (shouldPause) {
      PikoImageCache.trimKeepAlive();
    }
    if (shouldPause != _paused && mounted) {
      setState(() => _paused = shouldPause);
    }
  }

  @override
  Widget build(BuildContext context) {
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
        home: TickerMode(
          enabled: !_paused,
          child: PikoUpdateGate(
            child: AlphaNoticeGate(
              child: auth.isSignedIn
                  ? const WorkspaceShell()
                  : const LoginScreen(),
            ),
          ),
        ),
      ),
    );
  }
}
