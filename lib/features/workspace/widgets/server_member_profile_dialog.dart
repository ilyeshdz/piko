import 'package:flutter/widgets.dart';

import '../../../core/models/server.dart';
import '../../settings/settings_modal.dart';

/// Routes server profile editing through the in-place profile settings editor.
abstract final class ServerMemberProfileDialog {
  static Future<void> show(BuildContext context, YapinServer server) =>
      SettingsModal.show(
        context,
        initialTab: SettingsTab.profile,
        initialServerId: server.id,
      );
}
