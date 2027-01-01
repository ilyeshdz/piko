// Current plugins retain these adapters for apps built around their stable
// single-window listener API while their nativeapi migration settles.
// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:tray_manager/tray_manager.dart' as tray;
import 'package:window_manager/window_manager.dart' as window;

/// Keeps the desktop process alive when the user closes its main window.
class DesktopTrayRuntime with window.WindowListener, tray.TrayListener {
  DesktopTrayRuntime._();

  static final DesktopTrayRuntime instance = DesktopTrayRuntime._();
  bool _initialized = false;
  bool _closingForQuit = false;
  bool Function()? _keepInTray;

  Future<void> initialize({required bool Function() keepInTray}) async {
    if (kIsWeb || Platform.environment.containsKey('FLUTTER_TEST') || _initialized) {
      return;
    }
    _keepInTray = keepInTray;
    final trayManager = tray.TrayManager.instance;
    try {
      await window.windowManager.setPreventClose(true);
      window.windowManager.addListener(this);
      trayManager.addListener(this);
      await trayManager.setIcon('assets/branding/piko_app_icon.svg');
      await trayManager.setToolTip('Piko');
      await trayManager.setContextMenu(
        tray.Menu(items: <tray.MenuItem>[
          tray.MenuItem(key: 'open', label: 'Open Piko'),
          tray.MenuItem.separator(),
          tray.MenuItem(key: 'quit', label: 'Quit Piko'),
        ]),
      );
      _initialized = true;
    } on Object {
      window.windowManager.removeListener(this);
      trayManager.removeListener(this);
    }
  }

  Future<void> showWindow() async {
    await window.windowManager.show();
    await window.windowManager.focus();
  }

  Future<void> quit() async {
    _closingForQuit = true;
    await window.windowManager.setPreventClose(false);
    await window.windowManager.destroy();
    await tray.TrayManager.instance.destroy();
  }

  @override
  void onWindowClose() {
    if (_closingForQuit || !(_keepInTray?.call() ?? true)) {
      unawaited(quit());
      return;
    }
    unawaited(window.windowManager.hide());
  }

  @override
  void onTrayIconMouseDown() => unawaited(showWindow());

  @override
  void onTrayMenuItemClick(tray.MenuItem menuItem) {
    if (menuItem.key == 'open') unawaited(showWindow());
    if (menuItem.key == 'quit') unawaited(quit());
  }
}
