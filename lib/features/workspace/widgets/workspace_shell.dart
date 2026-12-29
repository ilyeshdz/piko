import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../auth/auth_controller.dart';
import '../workspace_controller.dart';
import 'channel_sidebar.dart';
import 'chat_pane.dart';
import 'member_list_pane.dart';
import 'server_rail.dart';

class WorkspaceShell extends ConsumerWidget {
  const WorkspaceShell({
    super.key,
    required this.isDarkMode,
    required this.onToggleTheme,
  });

  final bool isDarkMode;
  final VoidCallback onToggleTheme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(workspaceControllerProvider);
    final controller = ref.read(workspaceControllerProvider.notifier);
    final colors = context.pikoColors;

    if (state.isBootstrapping) {
      return Scaffold(
        backgroundColor: colors.chatBg,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              CircularProgressIndicator(color: colors.accent),
              const SizedBox(height: 14),
              Text(
                'Loading workspace…',
                style: TextStyle(color: colors.textSecondary, fontSize: 13.5),
              ),
            ],
          ),
        ),
      );
    }

    if (state.errorMessage != null) {
      return Scaffold(
        backgroundColor: colors.chatBg,
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(Icons.cloud_off, size: 40, color: colors.danger),
                  const SizedBox(height: 12),
                  Text(
                    'Failed to load Yapin\' workspace',
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    state.errorMessage!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.textSecondary, fontSize: 13),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      FilledButton(
                        onPressed: controller.reload,
                        child: const Text('Retry'),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton(
                        onPressed: () =>
                            ref.read(authControllerProvider.notifier).signOut(),
                        child: const Text('Sign out'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: colors.chatBg,
      body: Row(
        children: <Widget>[
          ServerRail(
            servers: state.servers,
            activeServerId: state.activeServerId,
            unreadForServer: state.unreadCountForServer,
            unreadForDms: state.unreadCountForDms,
            isDemo: state.isDemo,
            isDarkMode: isDarkMode,
            onSelectServer: controller.selectServer,
            onToggleTheme: onToggleTheme,
            onSignOut: () =>
                ref.read(authControllerProvider.notifier).signOut(),
          ),
          ChannelSidebar(
            state: state,
            onSelectChannel: controller.selectChannel,
            onFilterChanged: controller.setChannelFilter,
          ),
          Expanded(
            child: ChatPane(
              state: state,
              onSendMessage: (content, {replyToId}) =>
                  controller.sendMessage(content, replyToId: replyToId),
              onEditMessage: (messageId, channelId, content) =>
                  controller.editMessage(
                messageId: messageId,
                channelId: channelId,
                newContent: content,
              ),
              onDeleteMessage: (messageId, channelId) =>
                  controller.deleteMessage(
                messageId: messageId,
                channelId: channelId,
              ),
              onRetryMessage: controller.retryMessage,
              onDiscardMessage: controller.discardFailedMessage,
              onToggleReaction: (messageId, emoji) =>
                  controller.toggleReaction(
                messageId: messageId,
                emoji: emoji,
              ),
              onLoadOlder: () {
                final cid = state.activeChannelId;
                if (cid != null) {
                  controller.loadMessages(cid, older: true);
                }
              },
              onToggleMembers: controller.toggleMembersPane,
              onSearchChanged: controller.setMessageSearchQuery,
              onDismissUnreadBanner: controller.dismissUnreadBanner,
              onTyping: controller.notifyTyping,
              onDismissNotice: controller.dismissNotice,
            ),
          ),
          if (state.showMembers) MemberListPane(state: state),
        ],
      ),
    );
  }
}
