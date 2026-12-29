import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/yapin_media_url.dart';
import '../../../core/platform/window_bridge.dart';
import '../../../ui/piko_ui.dart';
import '../../auth/auth_controller.dart';
import '../../settings/settings_controller.dart';
import '../../settings/settings_modal.dart';
import '../workspace_controller.dart';
import '../workspace_state.dart';
import 'channel_sidebar.dart';
import 'chat_pane.dart';
import 'member_list_pane.dart';
import 'message_formatters.dart';
import 'profile_popover.dart';
import 'quick_switcher_dialog.dart';
import 'server_rail.dart';

class WorkspaceShell extends ConsumerWidget {
  const WorkspaceShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(workspaceControllerProvider);
    final controller = ref.read(workspaceControllerProvider.notifier);
    final settings = ref.watch(settingsControllerProvider);
    final settingsCtrl = ref.read(settingsControllerProvider.notifier);
    final windowBridge = ref.read(windowBridgeProvider);
    final colors = context.pikoColors;

    void openQuickSwitcher() {
      QuickSwitcherDialog.show(
        context: context,
        state: ref.read(workspaceControllerProvider),
        onSelectChannel: (cid) => controller.selectChannel(cid),
        onSelectServer: (sid) => controller.selectServer(sid),
      );
    }

    void openSettings([SettingsTab tab = SettingsTab.profile]) {
      SettingsModal.show(context, initialTab: tab);
    }

    void openMemberCard(String userId, Offset anchor) {
      final profile = state.profiles[userId];
      if (profile == null) return;
      final serverId = state.activeServerId ?? state.activeChannel?.serverId;
      final roles = serverId != null
          ? state.rolesForMember(serverId, userId)
          : const [];
      final isSelf = userId == state.currentUserId;

      showMemberProfilePopover(
        context: context,
        profile: profile,
        presenceStatus: state.presenceByUser[userId],
        roles: List.unmodifiable(roles),
        isSelf: isSelf,
        anchor: anchor,
        onMessage: () {
          if (isSelf) {
            openSettings(SettingsTab.profile);
          } else {
            controller.openDmWithUser(userId);
          }
        },
      );
    }

    void openSelfCard() {
      final profile = state.currentProfile;
      if (profile == null) return;
      showSelfProfilePopover(
        context: context,
        profile: profile,
        presenceStatus: settings.presenceStatus,
        onChangePresence: (st) {
          settingsCtrl.setPresenceStatus(st);
          controller.updateMyPresence(st);
        },
        onEditProfile: () => openSettings(SettingsTab.profile),
        onSignOut: () => ref.read(authControllerProvider.notifier).signOut(),
      );
    }

    final shortcuts = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
          openQuickSwitcher,
      const SingleActivator(LogicalKeyboardKey.comma, meta: true): () =>
          openSettings(SettingsTab.profile),
      const SingleActivator(LogicalKeyboardKey.keyM, meta: true, shift: true):
          settingsCtrl.toggleMicMuted,
      const SingleActivator(LogicalKeyboardKey.keyD, meta: true, shift: true):
          settingsCtrl.toggleDeafened,
    };

    Widget body;
    if (state.isBootstrapping) {
      body = Center(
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
      );
    } else if (state.errorMessage != null) {
      body = Center(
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
                  "Failed to load Yapin' workspace",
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
                    PikoButton(label: 'Retry', onPressed: controller.reload),
                    const SizedBox(width: 10),
                    PikoButton(
                      label: 'Sign out',
                      variant: PikoButtonVariant.secondary,
                      onPressed: () =>
                          ref.read(authControllerProvider.notifier).signOut(),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    } else {
      final activeCid = state.activeChannelId;
      final isFavorite = activeCid != null &&
          settings.favoriteChannelIds.contains(activeCid);

      body = Row(
        children: <Widget>[
          // Left navigation stack (ServerRail + ChannelSidebar) with shared
          // bottom user footer bar aligned cleanly with the rail and sidebar.
          SizedBox(
            width: 304,
            child: Column(
              children: <Widget>[
                Expanded(
                  child: Row(
                    children: <Widget>[
                      ServerRail(
                        servers: state.servers,
                        navSection: state.navSection,
                        activeServerId: state.activeServerId,
                        unreadForServer: state.unreadCountForServer,
                        unreadForDms: state.unreadCountForDms,
                        favoriteCount: settings.favoriteChannelIds.length,
                        isDemo: state.isDemo,
                        onSelectDms: () => controller.selectServer(null),
                        onSelectFavorites: controller.selectFavorites,
                        onSelectServer: (sid) => controller.selectServer(sid),
                        onOpenQuickSwitcher: openQuickSwitcher,
                      ),
                      Expanded(
                        child: ChannelSidebar(
                          state: state,
                          favoriteChannelIds: settings.favoriteChannelIds,
                          onSelectChannel: (cid) => controller.selectChannel(
                            cid,
                            keepFavorites: state.navSection ==
                                WorkspaceNavSection.favorites,
                          ),
                          onFilterChanged: controller.setChannelFilter,
                        ),
                      ),
                    ],
                  ),
                ),
                _SharedUserFooterBar(
                  state: state,
                  settings: settings,
                  onTapProfile: openSelfCard,
                  onToggleMic: settingsCtrl.toggleMicMuted,
                  onToggleDeafen: settingsCtrl.toggleDeafened,
                  onOpenSettings: () => openSettings(SettingsTab.profile),
                ),
              ],
            ),
          ),
          Expanded(
            child: ChatPane(
              state: state,
              isFavorite: isFavorite,
              compactMode: settings.compactMode,
              showTypingIndicators: settings.showTypingIndicators,
              sendOnEnter: settings.sendOnEnter,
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
              onToggleFavorite: () {
                if (activeCid != null) {
                  settingsCtrl.toggleFavoriteChannel(activeCid);
                }
              },
              onToggleMembers: controller.toggleMembersPane,
              onSearchChanged: controller.setMessageSearchQuery,
              onDismissUnreadBanner: controller.dismissUnreadBanner,
              onAuthorTap: openMemberCard,
              onOpenQuickSwitcher: openQuickSwitcher,
              onTyping: controller.notifyTyping,
              onDismissNotice: controller.dismissNotice,
            ),
          ),
          if (state.showMembers)
            MemberListPane(
              state: state,
              onMemberTap: openMemberCard,
            ),
        ],
      );
    }

    return CallbackShortcuts(
      bindings: shortcuts,
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: colors.chatBg,
          body: Column(
            children: <Widget>[
              PikoWindowTitleBar(
                title: 'Piko',
                onStartDragging: windowBridge.startDragging,
                onDoubleTapZoom: windowBridge.zoom,
              ),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}

class _SharedUserFooterBar extends StatelessWidget {
  const _SharedUserFooterBar({
    required this.state,
    required this.settings,
    required this.onTapProfile,
    required this.onToggleMic,
    required this.onToggleDeafen,
    required this.onOpenSettings,
  });

  final WorkspaceState state;
  final PikoSettingsState settings;
  final VoidCallback onTapProfile;
  final VoidCallback onToggleMic;
  final VoidCallback onToggleDeafen;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final profile = state.currentProfile;
    final avatarUrl =
        YapinMediaUrlBuilder.resolve('avatars', profile?.avatarPath);

    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: colors.footerBg,
        border: Border(
          top: BorderSide(color: colors.border),
          right: BorderSide(color: colors.border),
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(PikoRadii.sm),
              onTap: onTapProfile,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                child: Row(
                  children: <Widget>[
                    PikoAvatar(
                      initials: profile?.initials ?? 'P',
                      imageUrl: avatarUrl,
                      radius: 15,
                      tint: parseHexColor(profile?.accentColor),
                      presenceStatus: settings.presenceStatus,
                      cutoutColor: colors.footerBg,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            profile?.effectiveName ?? 'Piko User',
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            profile?.customStatus?.isNotEmpty == true
                                ? profile!.customStatus!
                                : profile?.handle ?? '',
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 11,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          PikoIconButton(
            icon: settings.micMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
            tooltip:
                settings.micMuted ? 'Unmute microphone' : 'Mute microphone',
            shortcuts: const <String>['⌘', '⇧', 'M'],
            danger: settings.micMuted,
            size: 29,
            iconSize: 17,
            onPressed: onToggleMic,
          ),
          const SizedBox(width: 2),
          PikoIconButton(
            icon: settings.deafened
                ? Icons.volume_off_rounded
                : Icons.volume_up_rounded,
            tooltip: settings.deafened ? 'Undeafen audio' : 'Deafen audio',
            shortcuts: const <String>['⌘', '⇧', 'D'],
            danger: settings.deafened,
            size: 29,
            iconSize: 17,
            onPressed: onToggleDeafen,
          ),
          const SizedBox(width: 2),
          PikoIconButton(
            icon: Icons.settings_rounded,
            tooltip: 'User settings',
            shortcuts: const <String>['⌘', ','],
            size: 29,
            iconSize: 17,
            onPressed: onOpenSettings,
          ),
        ],
      ),
    );
  }
}
