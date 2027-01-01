import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../voice/voice_controller.dart';
import 'workspace_controller.dart';

typedef OpenWorkspaceChannel = Future<void> Function(
  String channelId, {
  bool keepFavorites,
});

/// Routes workspace actions without coupling the text and voice controllers.
final workspaceChannelNavigationProvider = Provider<OpenWorkspaceChannel>(
  (ref) => (channelId, {keepFavorites = false}) {
    final workspace = ref.read(workspaceControllerProvider);
    final channel = workspace.channels
        .where((channel) => channel.id == channelId)
        .firstOrNull;
    if (channel != null && channel.isVoice) {
      final workspaceController = ref.read(
        workspaceControllerProvider.notifier,
      );
      return workspaceController
          .selectChannel(channelId, keepFavorites: keepFavorites)
          .then(
            (_) => ref.read(voiceControllerProvider.notifier).join(channel),
          );
    }
    return ref
        .read(workspaceControllerProvider.notifier)
        .selectChannel(channelId, keepFavorites: keepFavorites);
  },
);
