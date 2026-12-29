import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/auth_controller.dart';
import '../features/auth/login_screen.dart';
import '../features/settings/settings_controller.dart';
import '../features/workspace/widgets/workspace_shell.dart';
import 'theme.dart';

class PikoApp extends ConsumerWidget {
  const PikoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider);
    final auth = ref.watch(authControllerProvider);
    final preset = settings.themePreset;

    return MaterialApp(
      title: 'Piko',
      debugShowCheckedModeBanner: false,
      theme: PikoTheme.forPreset(preset),
      home: auth.isSignedIn
          ? const WorkspaceShell()
          : const LoginScreen(),
    );
  }
}
