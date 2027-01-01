import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/yapin_media_url.dart';
import '../../../core/keyboard/keybind_registry.dart';
import '../../../core/keyboard/shortcut_labels.dart';
import '../../../core/models/channel.dart';
import '../../../core/platform/native_media_bridge.dart';
import '../../../core/platform/window_bridge.dart';
import '../../../core/realtime/realtime_models.dart';
import '../../../ui/piko_ui.dart';
import '../../auth/auth_controller.dart';
import '../../performance/performance_monitor.dart';
import '../../settings/settings_controller.dart';
import '../../settings/settings_modal.dart';
import '../../updates/update_widgets.dart';
import '../../voice/voice_call_stage.dart';
import '../../voice/voice_channel_view.dart';
import '../../voice/voice_camera_dialog.dart';
import '../../voice/voice_connection_panel.dart';
import '../../voice/voice_controller.dart';
import '../../voice/voice_screen_share_dialog.dart';
import '../../window/window_title_bar.dart';
import '../workspace_channel_navigation.dart';
import '../workspace_controller.dart';
import 'forum_pane.dart';
import 'server_lobby_view.dart';
import '../workspace_state.dart';
import 'channel_sidebar.dart';
import 'chat_pane.dart';
import 'create_group_dialog.dart';
import 'friends_pane.dart';
import 'group_settings_dialog.dart';
import 'invite_server_dialog.dart';
import 'member_list_pane.dart';
import 'mention_popovers.dart';
import 'message_formatters.dart';
import 'profile_popover.dart';
import 'quick_switcher_dialog.dart';
import 'server_rail.dart';
import 'server_discovery_pane.dart';
import 'create_server_dialog.dart';

class WorkspaceShell extends ConsumerStatefulWidget {
  const WorkspaceShell({super.key});

  @override
  ConsumerState<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends ConsumerState<WorkspaceShell> {
  final FocusNode _searchFocusNode = FocusNode();
  final GlobalKey<ChannelSidebarState> _channelSidebarKey =
      GlobalKey<ChannelSidebarState>();
  final ValueNotifier<int> _voiceShortcutTrigger = ValueNotifier<int>(0);
  StreamSubscription<void>? _openSettingsSub;
  bool _isQuickSwitcherOpen = false;
  bool _isSettingsOpen = false;
  late final AppLifecycleListener _voiceFocus;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
    _voiceFocus = AppLifecycleListener(
      onInactive: () {
        if (mounted) {
          ref.read(voiceControllerProvider.notifier).setTalking(false);
        }
      },
    );
    _openSettingsSub = ref
        .read(windowBridgeProvider)
        .onOpenSettings
        .listen((_) => _toggleSettings());
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    _voiceFocus.dispose();
    _openSettingsSub?.cancel();
    _searchFocusNode.dispose();
    _voiceShortcutTrigger.dispose();
    super.dispose();
  }

  Future<void> _openExternalLink(BuildContext context, String url) async {
    final settings = ref.read(settingsControllerProvider);
    final approved = await confirmPikoExternalLink(
      context: context,
      url: url,
      trustedDomains: settings.trustedLinkDomains,
      onTrustDomain: ref
          .read(settingsControllerProvider.notifier)
          .trustLinkDomain,
    );
    if (!approved || !context.mounted) return;
    await ref.read(nativeBrowserBridgeProvider).openExternalUrl(url);
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (!mounted || (event is! KeyDownEvent && event is! KeyUpEvent)) {
      return false;
    }

    final key = event.logicalKey;
    final keybindOverrides = ref
        .read(settingsControllerProvider)
        .keybindOverrides;
    LogicalKeyboardKey keyFor(String id, LogicalKeyboardKey fallback) =>
        LogicalKeyboardKey.findKeyByKeyId(
          keybindOverrides[id] ?? fallback.keyId,
        ) ??
        fallback;
    final call = ref.read(voiceControllerProvider).call;
    void talk(bool held) =>
        ref.read(voiceControllerProvider.notifier).setTalking(held);
    final registry = KeybindRegistry(<PikoKeybind>[
      if (call?.pushToTalk == true &&
          (event is KeyUpEvent || (!_isSettingsOpen && !_isQuickSwitcherOpen)))
        PikoKeybind(
          category: KeybindCategory.voice,
          key: keyFor('pushToTalk', LogicalKeyboardKey.backquote),
          action: () => talk(true),
          onRelease: () => talk(false),
        ),

      PikoKeybind(
        category: KeybindCategory.navigation,
        key: keyFor('quickSwitcher', LogicalKeyboardKey.keyK),
        primary: true,
        action: () => unawaited(_toggleQuickSwitcher()),
      ),
      PikoKeybind(
        category: KeybindCategory.application,
        key: keyFor('settings', LogicalKeyboardKey.comma),
        primary: true,
        action: () => unawaited(_toggleSettings()),
      ),
      PikoKeybind(
        category: KeybindCategory.voice,
        key: keyFor('mute', LogicalKeyboardKey.keyM),
        primary: true,
        shift: true,
        action: _toggleMic,
      ),
      PikoKeybind(
        category: KeybindCategory.voice,
        key: keyFor('deafen', LogicalKeyboardKey.keyD),
        primary: true,
        shift: true,
        action: _toggleDeafen,
      ),
      if (!_isQuickSwitcherOpen && !_isSettingsOpen)
        PikoKeybind(
          category: KeybindCategory.voice,
          key: keyFor('voiceRecording', LogicalKeyboardKey.keyV),
          primary: true,
          alt: true,
          action: () => _voiceShortcutTrigger.value++,
        ),
      if (!_isQuickSwitcherOpen && !_isSettingsOpen)
        PikoKeybind(
          category: KeybindCategory.navigation,
          key: keyFor('search', LogicalKeyboardKey.keyF),
          primary: true,
          action: _searchFocusNode.requestFocus,
        ),
    ]);
    if (registry.handle(event)) return true;
    if (event is KeyUpEvent) return false;
    final primary = !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS
        ? HardwareKeyboard.instance.isMetaPressed
        : HardwareKeyboard.instance.isControlPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final alt = HardwareKeyboard.instance.isAltPressed;

    if (primary &&
        !shift &&
        !alt &&
        !_isQuickSwitcherOpen &&
        !_isSettingsOpen) {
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

  void _toggleMic() {
    if (ref.read(voiceControllerProvider).call != null) {
      unawaited(ref.read(voiceControllerProvider.notifier).toggleMicrophone());
    } else {
      ref.read(settingsControllerProvider.notifier).toggleMicMuted();
    }
  }

  void _toggleDeafen() {
    if (ref.read(voiceControllerProvider).call != null) {
      unawaited(ref.read(voiceControllerProvider.notifier).toggleDeafen());
    } else {
      ref.read(settingsControllerProvider.notifier).toggleDeafened();
    }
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
        onSelectChannel: ref.read(workspaceChannelNavigationProvider),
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

  Record? _badgeInputs;
  Map<String, int> _badgeCounts = const {};

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(workspaceControllerProvider);
    final badgeInputs = (state.visibilityInputs, state.mentionsByChannel);
    if (_badgeInputs != badgeInputs) {
      _badgeCounts = state.notificationCounts();
      _badgeInputs = badgeInputs;
    }
    final badges = _badgeCounts;
    final controller = ref.read(workspaceControllerProvider.notifier);
    final openChannel = ref.read(workspaceChannelNavigationProvider);
    final settings = ref.watch(
      settingsControllerProvider.select(
        (s) => (
          openFolderIds: s.openFolderIds,
          favoriteChannelIds: s.favoriteChannelIds,
          developerMode: s.developerMode,
          hideMutedChannelsServerIds: s.hideMutedChannelsServerIds,
          presenceStatus: s.presenceStatus,
          micMuted: s.micMuted,
          deafened: s.deafened,
          keybindOverrides: s.keybindOverrides,
          compactMode: s.compactMode,
          quickReactionEmojis: s.quickReactionEmojis,
          showTypingIndicators: s.showTypingIndicators,
          sendOnEnter: s.sendOnEnter,
        ),
      ),
    );
    final settingsCtrl = ref.read(settingsControllerProvider.notifier);
    final voice = ref.watch(
      voiceControllerProvider.select((state) => state.call),
    );
    final voiceRosters = ref.watch(
      voiceControllerProvider.select((state) => state.rosters),
    );
    final voiceCtrl = ref.read(voiceControllerProvider.notifier);
    ref.listen(voiceControllerProvider.select((state) => state.message), (
      _,
      message,
    ) {
      if (message == null) return;
      showPikoToast(
        context: context,
        message: message,
        variant: PikoToastVariant.danger,
      );
    });

    final colors = context.pikoColors;

    List<PikoMenuEntry> buildMemberModerationEntries(
      String? serverId,
      String targetUserId,
    ) {
      if (serverId == null) return const <PikoMenuEntry>[];
      final entries = <PikoMenuEntry>[];
      final isSelf = targetUserId == state.currentUserId;
      final outranks = state.outranksMember(serverId, targetUserId);
      final serverRoles = state.rolesByServer[serverId] ?? const [];
      final assignedIds =
          state.memberRolesByServer[serverId]?[targetUserId] ??
          const <String>[];

      if (!isSelf &&
          outranks &&
          state.hasPermission(serverId, 'manage_roles') &&
          serverRoles.isNotEmpty) {
        entries.add(
          PikoMenuEntry(
            label: 'Roles',
            icon: LucideIcons.shield,
            hasSubmenu: true,
            submenuEntries: <PikoMenuEntry>[
              for (final role in serverRoles)
                PikoMenuEntry(
                  label: role.name,
                  checked: assignedIds.contains(role.id),
                  onTap: () => controller.toggleMemberRole(
                    serverId,
                    targetUserId,
                    role.id,
                  ),
                ),
            ],
          ),
        );
      }

      if ((isSelf && state.hasPermission(serverId, 'change_nickname')) ||
          (outranks && state.hasPermission(serverId, 'manage_nicknames'))) {
        entries.add(
          PikoMenuEntry(
            label: 'Change nickname',
            icon: LucideIcons.edit,
            onTap: () => _showNicknameDialog(
              context: context,
              initial: state.memberNicknames[serverId]?[targetUserId] ?? '',
              onSave: (nick) =>
                  controller.setMemberNickname(serverId, targetUserId, nick),
            ),
          ),
        );
      }

      if (!isSelf &&
          outranks &&
          state.hasPermission(serverId, 'timeout_members')) {
        entries.add(
          PikoMenuEntry(
            label: 'Timeout',
            icon: LucideIcons.timer,
            hasSubmenu: true,
            submenuEntries: <PikoMenuEntry>[
              PikoMenuEntry(
                label: '5 minutes',
                onTap: () => controller.timeoutMember(
                  serverId,
                  targetUserId,
                  minutes: 5,
                ),
              ),
              PikoMenuEntry(
                label: '10 minutes',
                onTap: () => controller.timeoutMember(
                  serverId,
                  targetUserId,
                  minutes: 10,
                ),
              ),
              PikoMenuEntry(
                label: '1 hour',
                onTap: () => controller.timeoutMember(
                  serverId,
                  targetUserId,
                  minutes: 60,
                ),
              ),
              PikoMenuEntry(
                label: '1 day',
                onTap: () => controller.timeoutMember(
                  serverId,
                  targetUserId,
                  minutes: 1440,
                ),
              ),
              PikoMenuEntry(
                label: '7 days',
                onTap: () => controller.timeoutMember(
                  serverId,
                  targetUserId,
                  minutes: 10080,
                ),
              ),
              const PikoMenuEntry.divider(),
              PikoMenuEntry(
                label: 'Clear timeout',
                onTap: () => controller.timeoutMember(
                  serverId,
                  targetUserId,
                  minutes: 0,
                ),
              ),
            ],
          ),
        );
      }

      if (!isSelf &&
          outranks &&
          state.hasPermission(serverId, 'kick_members')) {
        entries.add(
          PikoMenuEntry(
            label: 'Kick member',
            icon: LucideIcons.userMinus,
            isDanger: true,
            onTap: () => controller.kickMember(serverId, targetUserId),
          ),
        );
      }

      if (!isSelf && outranks && state.hasPermission(serverId, 'ban_members')) {
        entries.add(
          PikoMenuEntry(
            label: 'Ban member',
            icon: LucideIcons.gavel,
            isDanger: true,
            onTap: () => controller.banMember(serverId, targetUserId),
          ),
        );
      }

      return entries;
    }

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
        final friendStatus = state.friends[userId];
        final extraEntries = <PikoMenuEntry>[
          if (!isSelf) ...<PikoMenuEntry>[
            if (friendStatus == 'accepted')
              PikoMenuEntry(
                label: 'Remove friend',
                icon: LucideIcons.userMinus,
                isDanger: true,
                onTap: () => controller.removeFriend(userId),
              )
            else if (friendStatus == 'incoming')
              PikoMenuEntry(
                label: 'Accept friend request',
                icon: LucideIcons.userCheck,
                onTap: () =>
                    controller.respondFriendRequest(userId, accept: true),
              )
            else if (friendStatus == null)
              PikoMenuEntry(
                label: 'Add friend',
                icon: LucideIcons.userPlus,
                onTap: () => controller.sendFriendRequest(profile.username),
              ),
          ],
          ...buildMemberModerationEntries(serverId, userId),
        ];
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
          onLinkTap: (url) => _openExternalLink(context, url),
          extraMenuEntries: extraEntries,
          developerMode: settings.developerMode,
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
        onLinkTap: (url) => _openExternalLink(context, url),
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
        developerMode: settings.developerMode,
        onLinkTap: (url) => _openExternalLink(context, url),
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
            developerMode: settings.developerMode,
            onLinkTap: (url) => _openExternalLink(context, url),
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
            const PikoSpinner(size: 28),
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
                Icon(LucideIcons.cloudOff, size: 40, color: colors.danger),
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
      final activeVoiceChannel = state.activeChannel?.isVoice == true
          ? state.activeChannel
          : null;
      final activeVoiceMembers = activeVoiceChannel == null
          ? const <RtVoiceMember>[]
          : (voiceRosters[activeVoiceChannel.serverId] ??
                    const <RtVoiceMember>[])
                .where((member) => member.channelId == activeVoiceChannel.id)
                .toList();
      final isFavorite =
          activeCid != null && settings.favoriteChannelIds.contains(activeCid);
      final isFriendsView =
          state.navSection == WorkspaceNavSection.dms &&
          state.showingFriendsView;
      final isDiscoverView = state.navSection == WorkspaceNavSection.discover;
      final mediaBridge = ref.read(nativeMediaBridgeProvider);

      void openCreateGroupDialog() {
        CreateGroupDialog.show(
          context: context,
          friendIds: state.acceptedFriendIds,
          profiles: state.profiles,
          presenceByUser: state.presenceByUser,
          maxMembers: state.maxGroupMembers,
          mediaBridge: mediaBridge,
          onCreate: ({required memberIds, name, iconFile}) =>
              controller.createGroupDm(
                memberIds: memberIds,
                name: name,
                iconFile: iconFile,
              ),
        );
      }

      void openCreateServerDialog() {
        CreateServerDialog.show(
          context: context,
          mediaBridge: mediaBridge,
          onCreate: (name, description, template, iconFile) =>
              controller.createServer(
                name: name,
                description: description,
                template: template,
                iconFile: iconFile,
              ),
          onJoin: controller.joinServerByInvite,
        );
      }

      void openAddGroupMembersDialog(YapinChannel channel) {
        CreateGroupDialog.show(
          context: context,
          friendIds: state.acceptedFriendIds,
          profiles: state.profiles,
          presenceByUser: state.presenceByUser,
          maxMembers: state.maxGroupMembers,
          existingMemberIds: channel.memberIds.toSet(),
          titleOverride: 'Add friends to group',
          submitLabelOverride: 'Add members',
          skipStepTwo: true,
          onCreate: ({required memberIds, name, iconFile}) =>
              controller.addGroupMembers(channel.id, memberIds),
        );
      }

      void openGroupSettingsDialog(YapinChannel channel) {
        GroupSettingsDialog.show(
          context: context,
          channel: channel,
          currentUserId: state.currentUserId,
          profiles: state.profiles,
          mediaBridge: mediaBridge,
          onSave: controller.updateGroupDm,
          onRemoveMember: controller.removeGroupMember,
          onLeave: (cid) => controller.leaveGroupDm(cid),
        );
      }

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
                          dmChannels: state.dmChannels,
                          profiles: state.profiles,
                          unreadByChannel: state.unreadByChannel,
                          mutedChannelIds: state.mutedChannelIds,
                          activeChannelId: state.activeChannelId,
                          unreadForServer: state.unreadCountForServer,
                          notificationCountForServer: (id) => badges[id] ?? 0,
                          unreadForDms: state.unreadCountForDms,
                          favoriteCount: settings.favoriteChannelIds.length,
                          isDemo: state.isDemo,
                          developerMode: settings.developerMode,
                          canInviteServer: (sid) =>
                              state.hasPermission(sid, 'create_invite'),
                          canOpenServerSettings: state.canOpenServerSettings,
                          eventsEnabledForServer: (sid) =>
                              state.isDemo ||
                              state.isFeatureFlagEnabled(
                                'server_events',
                                serverId: sid,
                              ),
                          canChangeServerNickname: (sid) =>
                              state.hasPermission(sid, 'change_nickname'),
                          serverNotificationLevels:
                              state.serverNotificationLevels,
                          serverQuietEveryoneIds: state.serverQuietEveryoneIds,
                          serverQuietRoleIds: state.serverQuietRoleIds,
                          serverMuteUntil: state.serverMuteUntil,
                          canSuppressMentionsForServer: (sid) =>
                              state.isDemo ||
                              state.isFeatureFlagEnabled(
                                'notify_suppress',
                                serverId: sid,
                              ),
                          onSetServerNotificationLevel:
                              controller.setServerNotificationLevel,
                          onSetServerNotificationSuppression:
                              controller.setServerNotificationSuppression,
                          onSetServerMuteDuration:
                              controller.setServerMuteDuration,
                          onSelectDms: () => controller.selectServer(null),
                          onSelectDmChannel: openChannel,
                          onSelectFavorites: controller.selectFavorites,
                          onSelectDiscover: controller.selectDiscover,
                          onCreateServer: openCreateServerDialog,
                          onSelectServer: (sid) => controller.selectServer(sid),
                          onToggleFolder: settingsCtrl.toggleFolderOpen,
                          onUpdateFolder: controller.updateServerFolder,
                          onMarkServerRead: controller.markServerRead,
                          onJumpToUnread: controller.jumpToFirstUnreadInServer,
                          onInvitePeople: (sid) {
                            final srv = state.servers
                                .where((s) => s.id == sid)
                                .firstOrNull;
                            if (srv != null) {
                              InviteServerDialog.show(
                                context: context,
                                server: srv,
                              );
                            }
                          },
                          onToggleMuteServer: controller.toggleServerMuted,
                          onAddToFolder:
                              (
                                sid, {
                                String? folderId,
                                String? newFolderName,
                              }) => controller.addServerToFolder(
                                sid,
                                folderId: folderId,
                                newFolderName: newFolderName,
                              ),
                          onRemoveFromFolder: controller.removeServerFromFolder,
                          onMoveServer:
                              (
                                serverId, {
                                targetServerId,
                                targetFolderId,
                                required insertAfter,
                                required createGroup,
                              }) => controller.moveServer(
                                serverId,
                                targetServerId: targetServerId,
                                targetFolderId: targetFolderId,
                                insertAfter: insertAfter,
                                createGroup: createGroup,
                              ),
                          onResetServerOrder: controller.resetServerOrder,
                          onLeaveServer: controller.leaveServer,
                          onMoveFolder:
                              (
                                folderId, {
                                targetServerId,
                                targetFolderId,
                                required insertAfter,
                              }) => controller.moveServerFolder(
                                folderId,
                                targetServerId: targetServerId,
                                targetFolderId: targetFolderId,
                                insertAfter: insertAfter,
                              ),
                        ),
                      ),
                      Expanded(
                        child: RepaintBoundary(
                          child: ChannelSidebar(
                            key: _channelSidebarKey,
                            state: state,
                            favoriteChannelIds: settings.favoriteChannelIds,
                            hideMutedChannels:
                                state.activeServerId != null &&
                                settings.hideMutedChannelsServerIds.contains(
                                  state.activeServerId,
                                ),
                            onSelectChannel: (cid) => openChannel(
                              cid,
                              keepFavorites:
                                  state.navSection ==
                                  WorkspaceNavSection.favorites,
                            ),
                            onFilterChanged: controller.setChannelFilter,
                            onToggleFavorite:
                                settingsCtrl.toggleFavoriteChannel,
                            onToggleChannelMuted: controller.toggleChannelMuted,
                            onMarkChannelRead: controller.markChannelRead,
                            onMarkServerRead: controller.markServerRead,
                            onToggleHideMutedChannels:
                                settingsCtrl.toggleHideMutedChannels,
                            onToggleServerMuted: controller.toggleServerMuted,
                            onSetServerNotificationLevel:
                                controller.setServerNotificationLevel,
                            onSetServerNotificationSuppression:
                                controller.setServerNotificationSuppression,
                            onSetServerMuteDuration:
                                controller.setServerMuteDuration,
                            onLeaveServer: controller.leaveServer,
                            onOpenExternalLink: (url) =>
                                _openExternalLink(context, url),
                            onOpenMember: openMemberCard,
                            developerMode: settings.developerMode,
                            showingFriendsView: isFriendsView,
                            onSelectExploreSection:
                                controller.selectExploreSection,
                            onSelectFriends: controller.selectFriendsView,
                            onCreateGroup: openCreateGroupDialog,
                            onOpenSavedNotes: controller.openSavedNotes,
                            onEditGroup: openGroupSettingsDialog,
                            onAddGroupMembers: openAddGroupMembersDialog,
                            onLeaveGroup: (cid) => controller.leaveGroupDm(cid),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (voice != null)
                  VoiceConnectionPanel(
                    call: voice,
                    profile: state.currentProfile,
                    presenceStatus: settings.presenceStatus,
                    onDisconnect: () => unawaited(voiceCtrl.leave()),
                    onOpenProfile: openSelfCard,
                    onToggleCamera: () =>
                        unawaited(handleVoiceCameraAction(context, ref)),
                    onToggleScreenShare: () =>
                        unawaited(handleVoiceScreenShareAction(context, ref)),
                  ),
                _SharedUserFooterBar(
                  state: state,
                  presenceStatus: settings.presenceStatus,
                  micMuted: voice?.effectiveMuted ?? settings.micMuted,
                  micActionMuted: voice == null
                      ? settings.micMuted
                      : voice.muted || voice.deafened,
                  deafened: voice?.deafened ?? settings.deafened,
                  onTapProfile: openSelfCard,
                  onToggleMic:
                      voice == null || (voice.canChangeAudio && voice.canSpeak)
                      ? _toggleMic
                      : null,
                  onToggleDeafen: voice == null || voice.canChangeAudio
                      ? _toggleDeafen
                      : null,
                  onOpenSettings: () => _toggleSettings(SettingsTab.profile),
                ),
              ],
            ),
          ),
          Expanded(
            child: RepaintBoundary(
              child: isDiscoverView
                  ? ServerDiscoveryPane(
                      section: state.exploreSection,
                      servers: state.discoverableServers,
                      loading: state.isLoadingDiscover,
                      query: state.discoverQuery,
                      onQueryChanged: controller.setDiscoverQuery,
                      onJoin: controller.joinPublicServerFromTag,
                      onRefresh: () => controller.loadDiscoverableServers(
                        query: state.discoverQuery,
                      ),
                      bots: state.discoverableBots,
                      loadingBots: state.isLoadingDiscoverBots,
                      onLoadBots: (query, category, sort) =>
                          controller.loadDiscoverableBots(
                            query: query,
                            category: category,
                            sort: sort,
                          ),
                      onBotQueryChanged: (query, category, sort) =>
                          controller.setDiscoverBotQuery(
                            query,
                            category: category,
                            sort: sort,
                          ),
                      onLoadBotTargets: controller.fetchBotAddTargets,
                      onAddBot: controller.addCommunityBot,
                    )
                  : isFriendsView
                  ? FriendsPane(
                      state: state,
                      onOpenDm: controller.openDmWithUser,
                      onOpenProfile: openMemberCard,
                      onSendFriendRequest: controller.sendFriendRequest,
                      onRespondFriendRequest: controller.respondFriendRequest,
                      onRemoveFriend: controller.removeFriend,
                      onToggleBlock: controller.toggleBlockUser,
                      onCreateGroup: openCreateGroupDialog,
                    )
                  : state.showingServerLobby &&
                        state.activeChannelId == null &&
                        state.activeServer != null
                  ? ServerLobbyView(
                      server: state.activeServer!,
                      onOpenLink: (url) => _openExternalLink(context, url),
                      onOpenMember: openMemberCard,
                    )
                  : activeVoiceChannel != null
                  ? (voice != null && voice.channelId == activeVoiceChannel.id
                        ? VoiceCallStage(
                            state: state,
                            channel: activeVoiceChannel,
                            call: voice,
                            onOpenMember: openMemberCard,
                            onOpenSettings: () =>
                                _toggleSettings(SettingsTab.voice),
                          )
                        : VoiceChannelView(
                            channel: activeVoiceChannel,
                            canConnect: state.hasChannelPermission(
                              activeVoiceChannel,
                              'connect',
                            ),
                            call: voice,
                            members: activeVoiceMembers,
                            profiles: state.profiles,
                            onJoin: () =>
                                unawaited(voiceCtrl.join(activeVoiceChannel)),
                            onOpenMember: openMemberCard,
                          ))
                  : state.activeChannel?.isForum == true
                  ? ForumPane(
                      key: ValueKey(state.activeChannelId),
                      channel: state.activeChannel!,
                      onSettings: () => _channelSidebarKey.currentState
                          ?.openEditChannel(context, state.activeChannel!),
                    )
                  : ChatPane(
                      state: state,
                      onEditChannel:
                          state.activeChannel?.serverId != null &&
                              state.hasPermission(
                                state.activeChannel!.serverId!,
                                'manage_channels',
                              )
                          ? (channel) => _channelSidebarKey.currentState
                                ?.openEditChannel(context, channel)
                          : null,
                      keybindOverrides: settings.keybindOverrides,
                      searchFocusNode: _searchFocusNode,
                      mediaBridge: mediaBridge,
                      onAddGroupMembers: state.activeChannel?.kind == 'group'
                          ? () =>
                                openAddGroupMembersDialog(state.activeChannel!)
                          : null,
                      onEditGroup: state.activeChannel?.kind == 'group'
                          ? () => openGroupSettingsDialog(state.activeChannel!)
                          : null,
                      onLeaveGroup: state.activeChannel?.kind == 'group'
                          ? ({bool block = false}) => controller.leaveGroupDm(
                              state.activeChannel!.id,
                              block: block,
                            )
                          : null,
                      onSendAttachment: controller.sendMessageWithAttachment,
                      onSendVoiceMessage: controller.sendVoiceMessage,
                      voiceShortcutTrigger: _voiceShortcutTrigger,
                      onLoadStickers: controller.loadComposerStickers,
                      onSearchGifs: controller.searchComposerGifs,
                      isFavorite: isFavorite,
                      compactMode: settings.compactMode,
                      quickReactionEmojis: settings.quickReactionEmojis,
                      showTypingIndicators: settings.showTypingIndicators,
                      sendOnEnter: settings.sendOnEnter,
                      developerMode: settings.developerMode,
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
                      onTogglePin: (messageId, channelId) =>
                          controller.togglePinMessage(
                            messageId: messageId,
                            channelId: channelId,
                          ),
                      onSaveImage: controller.saveRemoteImage,
                      canManageMessages:
                          state.activeChannel != null &&
                          state.canManageMessagesInChannel(
                            state.activeChannel!,
                          ),
                      onRetryMessage: controller.retryMessage,
                      onDiscardMessage: controller.discardFailedMessage,
                      onToggleReaction:
                          (messageId, emoji, {superReaction = false}) =>
                              controller.toggleReaction(
                                messageId: messageId,
                                emoji: emoji,
                                superReaction: superReaction,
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
                      onChannelMentionTap: openChannel,
                      onRoleMentionTap: (rid, pos) {
                        final sid =
                            state.activeServerId ??
                            state.activeChannel?.serverId;
                        if (sid == null) return;
                        final role = (state.rolesByServer[sid] ?? const [])
                            .where((r) => r.id == rid)
                            .firstOrNull;
                        if (role == null) return;
                        final roleMap =
                            state.memberRolesByServer[sid] ?? const {};
                        final members =
                            <
                              ({
                                String id,
                                String name,
                                String initials,
                                String? avatarUrl,
                                String? deco,
                              })
                            >[];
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
                      onLinkTap: (url) => _openExternalLink(context, url),
                      onPressButton: controller.pressMessageButton,
                      onVotePoll: controller.votePoll,
                      onCreatePoll: controller.createPoll,
                      onCreateThread: controller.createThread,
                      onResolveServerTag: controller.resolveServerTag,
                      onJoinPublicServerTag: controller.joinPublicServerFromTag,
                      onDismissEphemeral: controller.dismissEphemeralReplies,
                      onJoinInvite: controller.joinServerByInvite,
                      onRunCommand: controller.runBotCommand,
                      onTyping: controller.notifyTyping,
                      onDismissNotice: controller.dismissNotice,
                    ),
            ),
          ),
          if (state.showMembers && !isFriendsView && !isDiscoverView)
            RepaintBoundary(
              child: MemberListPane(
                state: state,
                onMemberTap: openMemberCard,
                onMemberSecondaryTap: (userId, anchor) {
                  final sid =
                      state.activeServerId ?? state.activeChannel?.serverId;
                  final isSelf = userId == state.currentUserId;
                  final modEntries = buildMemberModerationEntries(sid, userId);
                  showPikoPopoverMenu(
                    context: context,
                    position: anchor,
                    width: 224,
                    entries: <PikoMenuEntry>[
                      PikoMenuEntry(
                        label: 'View profile',
                        icon: LucideIcons.userRound,
                        onTap: () => openMemberCard(userId, anchor),
                      ),
                      if (!isSelf)
                        PikoMenuEntry(
                          label: 'Message',
                          icon: LucideIcons.messageCircle,
                          onTap: () => controller.openDmWithUser(userId),
                        ),
                      if (modEntries.isNotEmpty) ...<PikoMenuEntry>[
                        const PikoMenuEntry.divider(),
                        ...modEntries,
                      ],
                      if (settings.developerMode) ...<PikoMenuEntry>[
                        const PikoMenuEntry.divider(),
                        PikoMenuEntry(
                          label: 'Copy user ID',
                          icon: LucideIcons.badge,
                          onTap: () =>
                              Clipboard.setData(ClipboardData(text: userId)),
                        ),
                      ],
                    ],
                  );
                },
                onSearchMembers: controller.searchServerMembers,
                onRequestProfiles: controller.ensureProfiles,
              ),
            ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: colors.chatBg,
      body: Column(
        children: <Widget>[
          const WindowTitleBar(),
          const PikoUpdateBar(),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                body,
                Consumer(
                  builder: (context, ref, _) => ref.watch(
                    settingsControllerProvider.select(
                      (s) => s.performanceMonitor,
                    ),
                  )
                      ? const PerformanceMonitor()
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SharedUserFooterBar extends StatefulWidget {
  const _SharedUserFooterBar({
    required this.state,
    required this.presenceStatus,
    required this.micMuted,
    required this.micActionMuted,
    required this.deafened,
    required this.onTapProfile,
    required this.onToggleMic,
    required this.onToggleDeafen,
    required this.onOpenSettings,
  });

  final WorkspaceState state;
  final String presenceStatus;
  final bool micMuted;
  final bool micActionMuted;
  final bool deafened;
  final VoidCallback onTapProfile;
  final VoidCallback? onToggleMic;
  final VoidCallback? onToggleDeafen;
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
    final avatarUrl = YapinMediaUrlBuilder.resolve(
      'avatars',
      profile?.avatarPath,
    );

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
                    color: _profileHovered
                        ? colors.hoverBg
                        : Colors.transparent,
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
                        presenceStatus: widget.presenceStatus,
                        cutoutColor: _profileHovered
                            ? colors.hoverBg
                            : colors.footerBg,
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
                            if (profile?.customStatus?.isNotEmpty == true)
                              PikoRichText(
                                text: profile!.customStatus!,
                                emojisById: widget.state.emojisById,
                                interactive: false,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                baseStyle: TextStyle(
                                  color: colors.textMuted,
                                  fontSize: 11,
                                ),
                              )
                            else
                              Text(
                                profile?.handle ?? '',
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
            icon: widget.micMuted ? LucideIcons.micOff : LucideIcons.mic,
            tooltip: widget.micActionMuted
                ? 'Unmute microphone'
                : 'Mute microphone',
            shortcuts: <String>[PikoShortcutLabels.primary, '⇧', 'M'],
            tooltipDirection: PikoTooltipDirection.top,
            danger: widget.micMuted,
            size: 30,
            iconSize: 17,
            onPressed: widget.onToggleMic,
          ),
          const SizedBox(width: 3),
          PikoIconButton(
            icon: widget.deafened ? LucideIcons.volumeOff : LucideIcons.volume2,
            tooltip: widget.deafened ? 'Undeafen audio' : 'Deafen audio',
            shortcuts: <String>[PikoShortcutLabels.primary, '⇧', 'D'],
            tooltipDirection: PikoTooltipDirection.top,
            danger: widget.deafened,
            size: 30,
            iconSize: 17,
            onPressed: widget.onToggleDeafen,
          ),
          const SizedBox(width: 3),
          PikoIconButton(
            icon: LucideIcons.settings,
            tooltip: 'User settings',
            shortcuts: <String>[PikoShortcutLabels.primary, ','],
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

Future<void> _showNicknameDialog({
  required BuildContext context,
  required String initial,
  required Future<String?> Function(String nickname) onSave,
}) async {
  final controller = TextEditingController(text: initial);
  String? error;
  await showPikoDialog<void>(
    context: context,
    barrierLabel: 'Change nickname',
    barrierColor: Colors.black.withValues(alpha: 0.55),
    builder: (dialogCtx) => StatefulBuilder(
      builder: (dialogCtx, setDialogState) => PikoDialog(
        title: 'Change nickname',
        maxWidth: 380,
        scrollable: false,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            PikoInput(
              controller: controller,
              hintText: 'Leave empty to reset nickname',
              autofocus: true,
              onChanged: (_) => setDialogState(() => error = null),
            ),
            if (error != null) ...<Widget>[
              const SizedBox(height: 10),
              PikoBanner(message: error!, variant: PikoBannerVariant.danger),
            ],
            if (controller.text != initial) ...<Widget>[
              const SizedBox(height: 12),
              PikoUnsavedChangesBar(
                message: 'Nickname is not saved',
                saveLabel: 'Save',
                onReset: () => setDialogState(() {
                  controller.text = initial;
                  error = null;
                }),
                onSave: () async {
                  final result = await onSave(controller.text);
                  if (!dialogCtx.mounted) return;
                  if (result != null) {
                    setDialogState(() => error = result);
                    return;
                  }
                  Navigator.of(dialogCtx).pop();
                },
              ),
            ],
          ],
        ),
      ),
    ),
  );
  controller.dispose();
}
