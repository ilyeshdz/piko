import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Native desktop notifications with a safe no-op fallback in tests and web.
class DesktopNotifications {
  DesktopNotifications._();

  static final DesktopNotifications instance = DesktopNotifications._();
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _ready = false;

  Future<void> initialize() async {
    if (kIsWeb || _ready) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          macOS: DarwinInitializationSettings(),
          linux: LinuxInitializationSettings(defaultActionName: 'Open Piko'),
          windows: WindowsInitializationSettings(
            appName: 'Piko',
            appUserModelId: 'dev.piko.desktop',
            guid: '5A93CA3E-DA35-4F91-A7E7-559D71C5B28D',
          ),
        ),
      );
      _ready = true;
    } on Object {
      // Some test runners and Linux environments do not expose a notifier.
    }
  }

  Future<void> showMessage({
    required int id,
    required String title,
    required String body,
  }) async {
    if (!_ready) await initialize();
    if (!_ready) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          macOS: DarwinNotificationDetails(),
          linux: LinuxNotificationDetails(),
          windows: WindowsNotificationDetails(),
        ),
      );
    } on Object {
      // Notifications are best-effort; the in-app unread state remains intact.
    }
  }
}
