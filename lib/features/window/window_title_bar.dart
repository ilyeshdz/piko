import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/window_bridge.dart';
import '../../ui/piko_ui.dart';
import '../settings/settings_controller.dart';
import '../updates/update_widgets.dart';

final _windowMaximizedProvider = StreamProvider<bool>((ref) {
  return ref.watch(windowBridgeProvider).watchMaximized();
});

class WindowTitleBar extends ConsumerWidget {
  const WindowTitleBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final native = ref.watch(
      settingsControllerProvider.select(
        (settings) => settings.useNativeTitleBar,
      ),
    );
    final showControls = supportsCustomWindowControls;
    if (native ?? showControls) return const SizedBox.shrink();

    final bridge = ref.read(windowBridgeProvider);
    return PikoWindowTitleBar(
      trailing: const PikoUpdateTitlebarAction(),
      onStartDragging: bridge.startDragging,
      onDoubleTapZoom: bridge.zoom,
      onMinimize: showControls ? bridge.minimize : null,
      onToggleMaximize: showControls ? bridge.zoom : null,
      onClose: showControls ? bridge.close : null,
      maximized:
          showControls && (ref.watch(_windowMaximizedProvider).value ?? false),
    );
  }
}
