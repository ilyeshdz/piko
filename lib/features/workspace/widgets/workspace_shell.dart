import 'dart:async';

import 'package:flutter/foundation.dart';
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
import 'mention_popovers.dart';
import 'message_formatters.dart';
import 'profile_popover.dart';
import 'quick_switcher_dialog.dart';
import 'server_rail.dart';

class WorkspaceShell extends ConsumerStatefulWidget {
  const WorkspaceShell({super.key});

  @override
  ConsumerState<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends ConsumerState<WorkspaceShell> {
  final FocusNode _searchFocusNode = FocusNode();
  StreamSubscription<void>? _openSettingsSub;
  bool _isQuickSwitcherOpen = false;
  bool _isSettingsOpen = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
    _openSettingsSub = ref
        .read(windowBridgeProvider)
        .onOpenSettings
        .listen((_) => _toggleSettings());
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    _openSettingsSub?.cancel();
    _searchFocusNode.dispose();
    super.dispose();
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent || !mounted) return false;

    final isMacOS = !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
    final primary = isMacOS
        ? HardwareKeyboard.instance.isMetaPressed
        : HardwareKeyboard.instance.isControlPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final alt = HardwareKeyboard.instance.isAltPressed;
    final key = event.logicalKey;

    if (primary && !shift && !alt && key == LogicalKeyboardKey.keyK) {
      _toggleQuickSwitcher();
      return true;
    }

    if (primary && !shift && !alt && key == LogicalKeyboardKey.comma) {
      _toggleSettings();
      return true;
    }

    if (primary && shift && !alt && key == LogicalKeyboardKey.keyM) {
      ref.read(settingsControllerProvider.notifier).toggleMicMuted();
      return true;
    }

    if (primary && shift && !alt && key == LogicalKeyboardKey.keyD) {
      ref.read(settingsControllerProvider.notifier).toggleDeafened();
      return true;
    }

    if (primary && !shift && !alt && key == LogicalKeyboardKey.keyF) {
      if (!_isQuickSwitcherOpen && !_isSettingsOpen) {
        _searchFocusNode.requestFocus();
        return true;
      }
      return false;
    }

    if (primary && !shift && !alt && !_isQuickSwitcherOpen && !_isSettingsOpen) {
      const digits = <LogicalKeyboardKey>[
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.digit4,
        LogicalKeyboardKey.digit5,
        LogicalKeyboardKey.digit6,
        LogicalKeyboardKey.digit7,
        LogicalKeyboardKey.digit8,
        LogicalKeyboardKey.digit9,
      ];
      final digitIndex = digits.indexOf(key);
      if (digitIndex != -1) {
        final servers = ref.read(workspaceControllerProvider).servers;
        if (digitIndex < servers.length) {
          ref
              .read(workspaceControllerProvider.notifier)
              .selectServer(servers[digitIndex].id);
          return true;
        }
      }
    }

    if (key == LogicalKeyboardKey.escape &&
        !_isQuickSwitcherOpen &&
        !_isSettingsOpen &&
        ModalRoute.of(context)?.isCurrent == true) {
      final state = ref.read(workspaceControllerProvider);
      final controller = ref.read(workspaceControllerProvider.notifier);
      if (state.messageSearchQuery.isNotEmpty) {
        controller.setMessageSearchQuery('');
        return true;
      }
      if (state.noticeMessage != null) {
        controller.dismissNotice();
        return true;
      }
    }

    return false;
  }

  Future<void> _toggleQuickSwitcher() async {
    if (_isQuickSwitcherOpen) {
      Navigator.of(context, rootNavigator: true).maybePop();
      return;
    }
    if (_isSettingsOpen) return;
    _isQuickSwitcherOpen = true;
    try {
      await QuickSwitcherDialog.show(
        context: context,
        state: ref.read(workspaceControllerProvider),
        onSelectChannel: (cid) =>
            ref.read(workspaceControllerProvider.notifier).selectChannel(cid),
        onSelectServer: (sid) =>
            ref.read(workspaceControllerProvider.notifier).selectServer(sid),
      );
    } finally {
      _isQuickSwitcherOpen = false;
    }
  }

  Future<void> _toggleSettings([SettingsTab tab = SettingsTab.profile]) async {
    if (_isSettingsOpen) {
      Navigator.of(context, rootNavigator: true).maybePop();
      return;
    }
    if (_isQuickSwitcherOpen) {
      Navigator.of(context, rootNavigator: true).maybePop();
      await Future<void>.delayed(Duration.zero);
      if (!mounted) return;
    }
    _isSettingsOpen = true;
    try {
      await SettingsModal.show(context, initialTab: tab);
    } finally {
      _isSettingsOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(workspaceControllerProvider);
    final controller = ref.read(workspaceControllerProvider.notifier);
    final settings = ref.watch(settingsControllerProvider);
    final settingsCtrl = ref.read(settingsControllerProvider.notifier);
    final windowBridge = ref.read(windowBridgeProvider);
    final colors = context.pikoColors;

    void openMemberCard(String userId, Offset anchor) {
      final profile = state.profiles[userId];
      if (profile == null) return;
      final serverId = state.activeServerId ?? state.activeChannel?.serverId;
      final roles = serverId != null
          ? state.rolesForMember(serverId, userId)
          : const [];
      final isSelf = userId == state.currentUserId;

      void openFullProfile(String userId) {
        final profile = state.profiles[userId];
        if (profile == null) return;
        final serverId = state.activeServerId ?? state.activeChannel?.serverId;
        final roles = serverId != null
            ? state.rolesForMember(serverId, userId)
            : const [];
        final isSelf = userId == state.currentUserId;
        showFullProfileModal(
          context: context,
          profile: profile,
          presenceStatus: isSelf
              ? settings.presenceStatus
              : state.presenceByUser[userId],
          roles: List.unmodifiable(roles),
          isSelf: isSelf,
          isBlocked: state.blockedUserIds.contains(userId),
          profiles: state.profiles,
          servers: state.servers,
          channels: state.allChannels,
          emojisById: state.emojisById,
          onFetchMutuals: controller.fetchMutuals,
          onMessage: () {
            if (isSelf) {
              _toggleSettings(SettingsTab.profile);
            } else {
              controller.openDmWithUser(userId);
            }
          },
          onToggleBlock: controller.toggleBlockUser,
          onSelectServer: controller.selectServer,
          onOpenDm: controller.openDmWithUser,
          onLinkTap: (url) =>
              ref.read(nativeBrowserBridgeProvider).openExternalUrl(url),
        );
      }

      showMemberProfilePopover(
        context: context,
        profile: profile,
        presenceStatus: state.presenceByUser[userId],
        roles: List.unmodifiable(roles),
        isSelf: isSelf,
        anchor: anchor,
        profiles: state.profiles,
        channels: state.allChannels,
        emojisById: state.emojisById,
        onLinkTap: (url) =>
            ref.read(nativeBrowserBridgeProvider).openExternalUrl(url),
        onViewFullProfile: () => openFullProfile(userId),
        onMessage: () {
          if (isSelf) {
            _toggleSettings(SettingsTab.profile);
          } else {
            controller.openDmWithUser(userId);
          }
        },
        onQuickMessage: (text) => controller.sendDirectMessage(userId, text),
      );
    }

    void openSelfCard() {
      final profile = state.currentProfile;
      if (profile == null) return;
      showSelfProfilePopover(
        context: context,
        profile: profile,
        presenceStatus: settings.presenceStatus,
        profiles: state.profiles,
        channels: state.allChannels,
        emojisById: state.emojisById,
        onLinkTap: (url) =>
            ref.read(nativeBrowserBridgeProvider).openExternalUrl(url),
        onViewFullProfile: () {
          final selfId = state.currentUserId;
          final roles = state.activeServerId != null
              ? state.rolesForMember(state.activeServerId!, selfId)
              : const [];
          showFullProfileModal(
            context: context,
            profile: profile,
            presenceStatus: settings.presenceStatus,
            roles: List.unmodifiable(roles),
            isSelf: true,
            isBlocked: false,
            profiles: state.profiles,
            servers: state.servers,
            channels: state.allChannels,
            emojisById: state.emojisById,
            onFetchMutuals: controller.fetchMutuals,
            onMessage: () => _toggleSettings(SettingsTab.profile),
            onToggleBlock: controller.toggleBlockUser,
            onSelectServer: controller.selectServer,
            onOpenDm: controller.openDmWithUser,
            onLinkTap: (url) =>
                ref.read(nativeBrowserBridgeProvider).openExternalUrl(url),
          );
        },
        onChangePresence: (st) {
          settingsCtrl.setPresenceStatus(st);
          controller.updateMyPresence(st);
        },
        onEditProfile: () => _toggleSettings(SettingsTab.profile),
        onSignOut: () => ref.read(authControllerProvider.notifier).signOut(),
      );
    }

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
          SizedBox(
            width: 304,
            child: Column(
              children: <Widget>[
                Expanded(
                  child: Row(
                    children: <Widget>[
                      RepaintBoundary(
                        child: ServerRail(
                          servers: state.servers,
                        folders: state.serverFolders,
                        openFolderIds: settings.openFolderIds,
                        mutedServerIds: state.mutedServerIds,
                        currentUserId: state.currentUserId,
                        navSection: state.navSection,
                        activeServerId: state.activeServerId,
                        unreadForServer: state.unreadCountForServer,
                        unreadForDms: state.unreadCountForDms,
                        favoriteCount: settings.favoriteChannelIds.length,
                        isDemo: state.isDemo,
                        onSelectDms: () => controller.selectServer(null),
                        onSelectFavorites: controller.selectFavorites,
                        onSelectServer: (sid) => controller.selectServer(sid),
                        onToggleFolder: settingsCtrl.toggleFolderOpen,
                        onMarkServerRead: controller.markServerRead,
                        onJumpToUnread: controller.jumpToFirstUnreadInServer,
                        onInvitePeople: (sid) async {
                          final url = await controller.createServerInvite(sid);
                          if (url != null) {
                            await Clipboard.setData(ClipboardData(text: url));
                          }
                        },
                        onToggleMuteServer: controller.toggleServerMuted,
                        onAddToFolder: (
                          sid, {
                          String? folderId,
                          String? newFolderName,
                        }) =>
                            controller.addServerToFolder(
                          sid,
                          folderId: folderId,
                          newFolderName: newFolderName,
                        ),
                        onRemoveFromFolder: controller.removeServerFromFolder,
                        onResetServerOrder: controller.resetServerOrder,
                        onLeaveServer: controller.leaveServer,
                        ),
                      ),
                      Expanded(
                        child: RepaintBoundary(
                          child: ChannelSidebar(
                            state: state,
                          favoriteChannelIds: settings.favoriteChannelIds,
                          hideMutedChannels: state.activeServerId != null &&
                              settings.hideMutedChannelsServerIds
                                  .contains(state.activeServerId),
                          onSelectChannel: (cid) => controller.selectChannel(
                            cid,
                            keepFavorites: state.navSection ==
                                WorkspaceNavSection.favorites,
                          ),
                          onFilterChanged: controller.setChannelFilter,
                          onToggleFavorite: settingsCtrl.toggleFavoriteChannel,
                          onToggleChannelMuted: controller.toggleChannelMuted,
                          onMarkChannelRead: controller.selectChannel,
                          onMarkServerRead: controller.markServerRead,
                          onToggleHideMutedChannels:
                              settingsCtrl.toggleHideMutedChannels,
                          onToggleServerMuted: controller.toggleServerMuted,
                          onInvitePeople: (sid) =>
                              controller.createServerInvite(sid),
                          onLeaveServer: controller.leaveServer,
                          onUpdateServerInfo: (
                            sid, {
                            required String name,
                            required String description,
                          }) =>
                              controller.updateServerInfo(
                            sid,
                            name: name,
                            description: description,
                          ),
                          ),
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
                  onOpenSettings: () => _toggleSettings(SettingsTab.profile),
                ),
              ],
            ),
          ),
          Expanded(
            child: ChatPane(
              state: state,
              searchFocusNode: _searchFocusNode,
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
              onTogglePin: (messageId, channelId) => controller.togglePinMessage(
                messageId: messageId,
                channelId: channelId,
              ),
              onSaveImage: controller.saveRemoteImage,
              canManageMessages: state.activeServer?.ownerId ==
                      state.currentUserId ||
                  state.activeChannel?.isDm == true,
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
              onChannelMentionTap: (cid) => controller.selectChannel(cid),
              onChannelMentionInfoTap: (cid, pos) {
                final target =
                    state.allChannels.where((c) => c.id == cid).firstOrNull;
                if (target == null) return;
                final srv = state.servers
                    .where((s) => s.id == target.serverId)
                    .firstOrNull;
                showChannelInfoPopover(
                  context: context,
                  channel: target,
                  isRules: srv?.rulesChannelId == target.id,
                  anchor: pos,
                  onJumpToChannel: () => controller.selectChannel(target.id),
                );
              },
              onRoleMentionTap: (rid, pos) {
                final sid =
                    state.activeServerId ?? state.activeChannel?.serverId;
                if (sid == null) return;
                final role = (state.rolesByServer[sid] ?? const [])
                    .where((r) => r.id == rid)
                    .firstOrNull;
                if (role == null) return;
                final roleMap = state.memberRolesByServer[sid] ?? const {};
                final members = <({
                  String id,
                  String name,
                  String initials,
                  String? avatarUrl,
                  String? deco,
                })>[];
                for (final entry in roleMap.entries) {
                  if (!entry.value.contains(rid)) continue;
                  final profile = state.profiles[entry.key];
                  members.add((
                    id: entry.key,
                    name: profile?.effectiveName ?? 'Unknown',
                    initials: profile?.initials ?? '?',
                    avatarUrl: profile?.avatarPath,
                    deco: profile?.avatarDeco,
                  ));
                }
                showRoleInfoPopover(
                  context: context,
                  role: role,
                  members: members,
                  anchor: pos,
                  onTapMember: openMemberCard,
                );
              },
              onLinkTap: (url) =>
                  ref.read(nativeBrowserBridgeProvider).openExternalUrl(url),
              onPressButton: controller.pressMessageButton,
              onVotePoll: controller.votePoll,
              onDismissEphemeral: controller.dismissEphemeralReplies,
              onJoinInvite: controller.joinServerByInvite,
              onRunCommand: controller.runBotCommand,
              onOpenQuickSwitcher: _toggleQuickSwitcher,
              onTyping: controller.notifyTyping,
              onDismissNotice: controller.dismissNotice,
            ),
          ),
          if (state.showMembers)
            RepaintBoundary(
              child: MemberListPane(
                state: state,
                onMemberTap: openMemberCard,
                onSearchMembers: controller.searchServerMembers,
              ),
            ),
        ],
      );
    }

    return Scaffold(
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
    );
  }
}

class _SharedUserFooterBar extends StatefulWidget {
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
  State<_SharedUserFooterBar> createState() => _SharedUserFooterBarState();
}

class _SharedUserFooterBarState extends State<_SharedUserFooterBar> {
  bool _profileHovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final profile = widget.state.currentProfile;
    final avatarUrl =
        YapinMediaUrlBuilder.resolve('avatars', profile?.avatarPath);

    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 10),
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
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _profileHovered = true),
              onExit: (_) => setState(() => _profileHovered = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onTapProfile,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 100),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color:
                        _profileHovered ? colors.hoverBg : Colors.transparent,
                    borderRadius: BorderRadius.circular(PikoRadii.sm),
                  ),
                  child: Row(
                    children: <Widget>[
                      PikoAvatar(
                        initials: profile?.initials ?? 'P',
                        imageUrl: avatarUrl,
                        radius: 15,
                        tint: parseHexColor(profile?.accentColor),
                        decoration: profile?.avatarDeco,
                        presenceStatus: widget.settings.presenceStatus,
                        cutoutColor:
                            _profileHovered ? colors.hoverBg : colors.footerBg,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            PikoStyledName(
                              text: profile?.effectiveName ?? 'Piko User',
                              nameStyle: profile?.nameStyle,
                              fallbackColor: colors.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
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
          ),
          const SizedBox(width: 6),
          PikoIconButton(
            icon: widget.settings.micMuted
                ? Icons.mic_off_rounded
                : Icons.mic_rounded,
            tooltip: widget.settings.micMuted
                ? 'Unmute microphone'
                : 'Mute microphone',
            shortcuts: const <String>['⌘', '⇧', 'M'],
            tooltipDirection: PikoTooltipDirection.top,
            danger: widget.settings.micMuted,
            size: 30,
            iconSize: 17,
            onPressed: widget.onToggleMic,
          ),
          const SizedBox(width: 3),
          PikoIconButton(
            icon: widget.settings.deafened
                ? Icons.volume_off_rounded
                : Icons.volume_up_rounded,
            tooltip: widget.settings.deafened
                ? 'Undeafen audio'
                : 'Deafen audio',
            shortcuts: const <String>['⌘', '⇧', 'D'],
            tooltipDirection: PikoTooltipDirection.top,
            danger: widget.settings.deafened,
            size: 30,
            iconSize: 17,
            onPressed: widget.onToggleDeafen,
          ),
          const SizedBox(width: 3),
          PikoIconButton(
            icon: Icons.settings_rounded,
            tooltip: 'User settings',
            shortcuts: const <String>['⌘', ','],
            tooltipDirection: PikoTooltipDirection.top,
            size: 30,
            iconSize: 17,
            onPressed: widget.onOpenSettings,
          ),
        ],
      ),
    );
  }
}
