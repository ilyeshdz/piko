import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/auth_controller.dart';
import '../features/auth/login_screen.dart';
import '../features/workspace/widgets/workspace_shell.dart';
import 'theme.dart';

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.dark;

  void toggle() {
    state = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
  }
}

class PikoApp extends ConsumerWidget {
  const PikoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final auth = ref.watch(authControllerProvider);
    final isDark = themeMode == ThemeMode.dark;

    return MaterialApp(
      title: 'Piko',
      debugShowCheckedModeBanner: false,
      theme: PikoTheme.light(),
      darkTheme: PikoTheme.dark(),
      themeMode: themeMode,
      home: auth.isSignedIn
          ? WorkspaceShell(
              isDarkMode: isDark,
              onToggleTheme: () =>
                  ref.read(themeModeProvider.notifier).toggle(),
            )
          : LoginScreen(
              isDarkMode: isDark,
              onToggleTheme: () =>
                  ref.read(themeModeProvider.notifier).toggle(),
            ),
    );
  }
}
