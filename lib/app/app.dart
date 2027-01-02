import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';

import '../core/keyboard/keybind_registry.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/auth_controller.dart';
import '../core/cache/piko_cache_store.dart';
import '../core/platform/desktop_tray.dart';
import '../core/platform/memory_budget.dart';
import '../core/platform/window_bridge.dart';
import '../features/auth/login_screen.dart';
import '../features/settings/custom_theme.dart';
import '../features/settings/settings_controller.dart';
import '../features/startup/alpha_notice_gate.dart';
import '../features/updates/update_widgets.dart';
import '../features/workspace/workspace_controller.dart';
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
  bool _windowVisible = true;
  StreamSubscription<bool>? _visibilitySub;
  StreamSubscription<String>? _memoryPressureSub;
  (
    PikoThemePreset,
    String,
    String,
    List<PikoCustomTheme>,
    String,
    bool,
  )? _themeKey;
  ThemeData? _cachedTheme;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        DesktopTrayRuntime.instance.initialize(
          keepInTray: () => ref.read(settingsControllerProvider).minimizeToTray,
        ),
      );
    });
    final bridge = ref.read(windowBridgeProvider);
    unawaited(
      bridge.systemMemoryBytes().then((bytes) {
        if (!mounted) return;
        final budget = PikoMemoryBudget.forPhysicalMemoryBytes(bytes);
        PikoImageCache.configureCaches(budget: budget);
        ref.read(workspaceControllerProvider.notifier).applyMemoryBudget(budget);
      }),
    );
    _visibilitySub = bridge.onWindowVisibilityChanged.listen((visible) {
      if (!visible) {
        PikoImageCache.trimBackgroundCaches();
        ref.read(pikoCacheStoreProvider).releaseInMemoryCache();
        unawaited(bridge.trimNativeMemory());
      } else {
        PikoImageCache.restoreForegroundCaches();
      }
      if (visible != _windowVisible && mounted) {
        setState(() => _windowVisible = visible);
      }
    });
    _memoryPressureSub = bridge.onMemoryPressure.listen((level) {
      final critical = level == 'critical';
      PikoImageCache.trimTransientCaches(clearSvg: true, aggressive: critical);
      ref.read(pikoCacheStoreProvider).releaseInMemoryCache();
      ref
          .read(workspaceControllerProvider.notifier)
          .handleMemoryPressure(critical: critical);
      unawaited(bridge.trimNativeMemory());
    });
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_handleZoomKey);
  }

  @override
  void dispose() {
    _visibilitySub?.cancel();
    _memoryPressureSub?.cancel();
    HardwareKeyboard.instance.removeHandler(_handleZoomKey);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool _handleZoomKey(KeyEvent event) {
    if (!mounted || event is! KeyDownEvent) return false;
    final keyboard = HardwareKeyboard.instance;
    if (defaultTargetPlatform == TargetPlatform.macOS
        ? !keyboard.isMetaPressed
        : !keyboard.isControlPressed) {
      return false;
    }
    final controller = ref.read(settingsControllerProvider.notifier);
    void change(int delta) => controller.setAppZoom(
      ref.read(settingsControllerProvider).appZoom + delta,
    );
    final overrides = ref.read(settingsControllerProvider).keybindOverrides;
    List<LogicalKeyboardKey> keys(
      String id,
      List<LogicalKeyboardKey> defaults,
    ) {
      final override = overrides[id];
      final key = override == null
          ? null
          : LogicalKeyboardKey.findKeyByKeyId(override);
      return key == null ? defaults : [key];
    }

    final registry = KeybindRegistry([
      for (final key in keys('zoomIn', [
        LogicalKeyboardKey.equal,
        LogicalKeyboardKey.add,
        LogicalKeyboardKey.numpadAdd,
      ]))
        for (final shift in [false, true])
          PikoKeybind(
            category: KeybindCategory.application,
            key: key,
            primary: true,
            shift: shift,
            action: () => change(10),
          ),
      for (final key in keys('zoomOut', [
        LogicalKeyboardKey.minus,
        LogicalKeyboardKey.numpadSubtract,
      ]))
        PikoKeybind(
          category: KeybindCategory.application,
          key: key,
          primary: true,
          action: () => change(-10),
        ),
      PikoKeybind(
        category: KeybindCategory.application,
        key: keys('zoomReset', [LogicalKeyboardKey.digit0]).first,
        primary: true,
        action: () => controller.setAppZoom(100),
      ),
    ]);
    return registry.handle(event);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final shouldPause =
        state == AppLifecycleState.hidden || state == AppLifecycleState.paused;
    if (shouldPause) {
      PikoImageCache.trimBackgroundCaches();
      ref.read(pikoCacheStoreProvider).releaseInMemoryCache();
      unawaited(ref.read(windowBridgeProvider).trimNativeMemory());
    } else if (state == AppLifecycleState.resumed) {
      PikoImageCache.restoreForegroundCaches();
    }
    if (shouldPause != _paused && mounted) {
      setState(() => _paused = shouldPause);
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeKey = ref.watch(
      settingsControllerProvider.select(
        (s) => (
          s.themePreset,
          s.primaryColorHex,
          s.activeCustomThemeId,
          s.customThemes,
          s.fontFamily,
          s.highContrast,
        ),
      ),
    );
    final emojiSet = ref.watch(
      settingsControllerProvider.select((s) => s.emojiSet),
    );
    final cosmeticsConfig = ref.watch(
      settingsControllerProvider.select((s) => s.cosmeticsConfig),
    );
    final appZoom = ref.watch(
      settingsControllerProvider.select((s) => s.appZoom),
    );
    final isSignedIn = ref.watch(
      authControllerProvider.select((a) => a.isSignedIn),
    );

    final (
      preset,
      primaryColorHex,
      activeCustomThemeId,
      customThemes,
      fontFamily,
      highContrast,
    ) = themeKey;

    if (_themeKey != themeKey || _cachedTheme == null) {
      final customTheme = customThemes
          .where((theme) => theme.id == activeCustomThemeId)
          .firstOrNull;
      _cachedTheme = PikoTheme.customized(
        customTheme?.basePreset ?? preset,
        primaryColor: parseHexColor(primaryColorHex) ?? PikoColors.defaultAccent,
        fontFamily: customTheme?.fontFamily ?? fontFamily,
        highContrast: highContrast,
        customColors: customTheme?.colors ?? const <String, String>{},
      );
      _themeKey = themeKey;
    }

    return PikoEmojiSetScope(
      emojiSet: emojiSet,
      child: PikoCosmeticsScope(
        config: cosmeticsConfig,
        child: MaterialApp(
          title: 'Piko',
          debugShowCheckedModeBanner: false,
          theme: _cachedTheme,
          builder: (context, child) {
            if (appZoom == 100) return child!;
            final zoom = appZoom / 100;
            return LayoutBuilder(
              builder: (context, constraints) {
                final size = Size(
                  constraints.maxWidth / zoom,
                  constraints.maxHeight / zoom,
                );
                // Keep the transform inside the overflow box so hit testing
                // still reaches content laid out beyond the unscaled viewport
                // when zoomed below 100%.
                return OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: size.width,
                  maxWidth: size.width,
                  minHeight: size.height,
                  maxHeight: size.height,
                  child: Transform.scale(
                    scale: zoom,
                    alignment: Alignment.topLeft,
                    child: MediaQuery(
                      data: MediaQuery.of(context).copyWith(size: size),
                      child: child!,
                    ),
                  ),
                );
              },
            );
          },
          home: TickerMode(
            enabled: !_paused && _windowVisible,
            child: PikoUpdateGate(
              child: AlphaNoticeGate(
                child: isSignedIn
                    ? const WorkspaceShell()
                    : const LoginScreen(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
