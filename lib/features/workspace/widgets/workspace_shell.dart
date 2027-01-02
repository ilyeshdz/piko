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
import '../../performance/performance_controller.dart';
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
  Timer? _serverTrimTimer;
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
    _serverTrimTimer?.cancel();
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

  List<PikoMenuEntry> _buildMemberModerationEntries(
    String? serverId,
    String targetUserId,
  ) {
    if (serverId == null) return const <PikoMenuEntry>[];
    final state = ref.read(workspaceControllerProvider);
    final controller = ref.read(workspaceControllerProvider.notifier);
    final entries = <PikoMenuEntry>[];
    final isSelf = targetUserId == state.currentUserId;
    final outranks = state.outranksMember(serverId, targetUserId);
    final serverRoles = state.rolesByServer[serverId] ?? const [];
    final assignedIds =
        state.memberRolesByServer[serverId]?[targetUserId] ?? const <String>[];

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
              onTap: () =>
                  controller.timeoutMember(serverId, targetUserId, minutes: 5),
            ),
            PikoMenuEntry(
              label: '10 minutes',
              onTap: () =>
                  controller.timeoutMember(serverId, targetUserId, minutes: 10),
            ),
            PikoMenuEntry(
              label: '1 hour',
              onTap: () =>
                  controller.timeoutMember(serverId, targetUserId, minutes: 60),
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
              onTap: () =>
                  controller.timeoutMember(serverId, targetUserId, minutes: 0),
            ),
          ],
        ),
      );
    }

    if (!isSelf && outranks && state.hasPermission(serverId, 'kick_members')) {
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

  void _openMemberCard(String userId, Offset anchor) {
    final state = ref.read(workspaceControllerProvider);
    final controller = ref.read(workspaceControllerProvider.notifier);
    final profile = state.profiles[userId];
    if (profile == null) return;
    final serverId = state.activeServerId ?? state.activeChannel?.serverId;
    final roles = serverId != null
        ? state.rolesForMember(serverId, userId)
        : const [];
    final isSelf = userId == state.currentUserId;

    void openFullProfile(String userId) {
      final latestState = ref.read(workspaceControllerProvider);
      final latestSettings = ref.read(settingsControllerProvider);
      final latestProfile = latestState.profiles[userId];
      if (latestProfile == null) return;
      final latestServerId =
          latestState.activeServerId ?? latestState.activeChannel?.serverId;
      final latestRoles = latestServerId != null
          ? latestState.rolesForMember(latestServerId, userId)
          : const [];
      final latestIsSelf = userId == latestState.currentUserId;
      final friendStatus = latestState.friends[userId];
      final extraEntries = <PikoMenuEntry>[
        if (!latestIsSelf) ...<PikoMenuEntry>[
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
              onTap: () => controller.sendFriendRequest(latestProfile.username),
            ),
        ],
        ..._buildMemberModerationEntries(latestServerId, userId),
      ];
      showFullProfileModal(
        context: context,
        profile: latestProfile,
        presenceStatus: latestIsSelf
            ? latestSettings.presenceStatus
            : latestState.presenceByUser[userId],
        roles: List.unmodifiable(latestRoles),
        isSelf: latestIsSelf,
        isBlocked: latestState.blockedUserIds.contains(userId),
        profiles: latestState.profiles,
        servers: latestState.servers,
        channels: latestState.allChannels,
        emojisById: latestState.emojisById,
        onFetchMutuals: controller.fetchMutuals,
        onMessage: () {
          if (latestIsSelf) {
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
        developerMode: latestSettings.developerMode,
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

  void _openSelfCard() {
    final state = ref.read(workspaceControllerProvider);
    final controller = ref.read(workspaceControllerProvider.notifier);
    final settings = ref.read(settingsControllerProvider);
    final settingsCtrl = ref.read(settingsControllerProvider.notifier);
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
        final latestState = ref.read(workspaceControllerProvider);
        final latestSettings = ref.read(settingsControllerProvider);
        final latestProfile = latestState.currentProfile;
        if (latestProfile == null) return;
        final selfId = latestState.currentUserId;
        final roles = latestState.activeServerId != null
            ? latestState.rolesForMember(latestState.activeServerId!, selfId)
            : const [];
        showFullProfileModal(
          context: context,
          profile: latestProfile,
          presenceStatus: latestSettings.presenceStatus,
          roles: List.unmodifiable(roles),
          isSelf: true,
          isBlocked: false,
          profiles: latestState.profiles,
          servers: latestState.servers,
          channels: latestState.allChannels,
          emojisById: latestState.emojisById,
          onFetchMutuals: controller.fetchMutuals,
          onMessage: () => _toggleSettings(SettingsTab.profile),
          onToggleBlock: controller.toggleBlockUser,
          onSelectServer: controller.selectServer,
          onOpenDm: controller.openDmWithUser,
          developerMode: latestSettings.developerMode,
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

  void _openCreateGroupDialog() {
    final state = ref.read(workspaceControllerProvider);
    final controller = ref.read(workspaceControllerProvider.notifier);
    final mediaBridge = ref.read(nativeMediaBridgeProvider);
    CreateGroupDialog.show(
      context: context,
      friendIds: state.acceptedFriendIds,
      profiles: state.profiles,
      presenceByUser: state.presenceByUser,
      maxMembers: state.maxGroupMembers,
      mediaBridge: mediaBridge,
      onCreate: ({required memberIds, name, iconFile}) => controller
          .createGroupDm(memberIds: memberIds, name: name, iconFile: iconFile),
    );
  }

  void _openCreateServerDialog() {
    final controller = ref.read(workspaceControllerProvider.notifier);
    final mediaBridge = ref.read(nativeMediaBridgeProvider);
    CreateServerDialog.show(
      context: context,
      mediaBridge: mediaBridge,
      onCreate: (name, description, template, iconFile) => controller
          .createServer(
            name: name,
            description: description,
            template: template,
            iconFile: iconFile,
          ),
      onJoin: controller.joinServerByInvite,
    );
  }

  void _openAddGroupMembersDialog(YapinChannel channel) {
    final state = ref.read(workspaceControllerProvider);
    final controller = ref.read(workspaceControllerProvider.notifier);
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

  void _openGroupSettingsDialog(YapinChannel channel) {
    final state = ref.read(workspaceControllerProvider);
    final controller = ref.read(workspaceControllerProvider.notifier);
    final mediaBridge = ref.read(nativeMediaBridgeProvider);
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

  void _openEditChannel(YapinChannel channel) {
    _channelSidebarKey.currentState?.openEditChannel(context, channel);
  }

  void _openInviteDialog(String serverId) {
    final srv = ref
        .read(workspaceControllerProvider)
        .servers
        .where((s) => s.id == serverId)
        .firstOrNull;
    if (srv != null) {
      InviteServerDialog.show(context: context, server: srv);
    }
  }

  void _openMemberContextMenu(String userId, Offset anchor) {
    final state = ref.read(workspaceControllerProvider);
    final controller = ref.read(workspaceControllerProvider.notifier);
    final settings = ref.read(settingsControllerProvider);
    final sid = state.activeServerId ?? state.activeChannel?.serverId;
    final isSelf = userId == state.currentUserId;
    final modEntries = _buildMemberModerationEntries(sid, userId);
    showPikoPopoverMenu(
      context: context,
      position: anchor,
      width: 224,
      entries: <PikoMenuEntry>[
        PikoMenuEntry(
          label: 'View profile',
          icon: LucideIcons.userRound,
          onTap: () => _openMemberCard(userId, anchor),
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
            onTap: () => Clipboard.setData(ClipboardData(text: userId)),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final (isBootstrapping, errorMessage) = ref.watch(
      workspaceControllerProvider.select(
        (s) => (s.isBootstrapping, s.errorMessage),
      ),
    );
    final controller = ref.read(workspaceControllerProvider.notifier);
    ref.listen<String?>(
      workspaceControllerProvider.select((s) => s.activeServerId),
      (previous, next) {
        if (previous != next) {
          PikoImageCache.scheduleTrimKeepAlive();
          _serverTrimTimer?.cancel();
          _serverTrimTimer = Timer(const Duration(seconds: 10), () {
            if (!mounted) return;
            unawaited(ref.read(windowBridgeProvider).trimNativeMemory());
          });
        }
      },
    );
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

    Widget body;
    if (isBootstrapping) {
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
    } else if (errorMessage != null) {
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
                  errorMessage,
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
                        child: _ServerRailHost(
                          onCreateServer: _openCreateServerDialog,
                          onInvitePeople: _openInviteDialog,
                        ),
                      ),
                      Expanded(
                        child: RepaintBoundary(
                          child: _ChannelSidebarHost(
                            sidebarKey: _channelSidebarKey,
                            onOpenExternalLink: (url) =>
                                _openExternalLink(context, url),
                            onOpenMember: _openMemberCard,
                            onCreateGroup: _openCreateGroupDialog,
                            onEditGroup: _openGroupSettingsDialog,
                            onAddGroupMembers: _openAddGroupMembersDialog,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                _VoiceConnectionHost(onOpenProfile: _openSelfCard),
                _UserFooterHost(
                  onTapProfile: _openSelfCard,
                  onToggleMic: _toggleMic,
                  onToggleDeafen: _toggleDeafen,
                  onOpenSettings: () => _toggleSettings(SettingsTab.profile),
                ),
              ],
            ),
          ),
          Expanded(
            child: RepaintBoundary(
              child: _MainContentHost(
                searchFocusNode: _searchFocusNode,
                voiceShortcutTrigger: _voiceShortcutTrigger,
                onOpenMember: _openMemberCard,
                onOpenExternalLink: (url) => _openExternalLink(context, url),
                onOpenSettings: _toggleSettings,
                onEditChannel: _openEditChannel,
                onCreateGroup: _openCreateGroupDialog,
                onAddGroupMembers: _openAddGroupMembersDialog,
                onEditGroup: _openGroupSettingsDialog,
              ),
            ),
          ),
          _MemberListHost(
            onMemberTap: _openMemberCard,
            onMemberSecondaryTap: _openMemberContextMenu,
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
                  builder: (context, ref, _) =>
                      !ref.watch(performanceMonitorSuppressedProvider) &&
                          ref.watch(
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

class _ServerRailHost extends ConsumerStatefulWidget {
  const _ServerRailHost({
    required this.onCreateServer,
    required this.onInvitePeople,
  });

  final VoidCallback onCreateServer;
  final ValueChanged<String> onInvitePeople;

  @override
  ConsumerState<_ServerRailHost> createState() => _ServerRailHostState();
}

class _ServerRailHostState extends ConsumerState<_ServerRailHost> {
  Record? _badgeInputs;
  Map<String, int> _badgeCounts = const {};
  Record? _unreadInputs;
  Map<String, int> _unreadCounts = const {};

  @override
  Widget build(BuildContext context) {
    ref.watch(
      workspaceControllerProvider.select(
        (s) => (
          s.servers,
          s.serverFolders,
          s.mutedServerIds,
          s.currentUserId,
          s.navSection,
          s.activeServerId,
          s.dmChannels,
          s.dmChannels.isEmpty ? null : s.profiles,
          s.unreadByChannel,
          s.mentionsByChannel,
          s.mutedChannelIds,
          s.activeChannelId,
          s.visibilityInputs,
          s.isDemo,
        ),
      ),
    );
    ref.watch(
      workspaceControllerProvider.select(
        (s) => (
          s.serverNotificationLevels,
          s.serverQuietEveryoneIds,
          s.serverQuietRoleIds,
          s.serverMuteUntil,
        ),
      ),
    );
    final (openFolderIds, favoriteCount, developerMode) = ref.watch(
      settingsControllerProvider.select(
        (s) => (s.openFolderIds, s.favoriteChannelIds.length, s.developerMode),
      ),
    );

    final state = ref.read(workspaceControllerProvider);
    final badgeInputs = (state.visibilityInputs, state.mentionsByChannel);
    if (_badgeInputs != badgeInputs) {
      _badgeCounts = state.notificationCounts();
      _badgeInputs = badgeInputs;
    }
    final unreadInputs = (
      state.visibilityInputs,
      state.unreadByChannel,
      state.mutedChannelIds,
      state.mutedServerIds,
    );
    if (_unreadInputs != unreadInputs) {
      _unreadCounts = state.unreadCountsByServer();
      _unreadInputs = unreadInputs;
    }
    final badges = _badgeCounts;
    final unreads = _unreadCounts;
    final controller = ref.read(workspaceControllerProvider.notifier);
    final openChannel = ref.read(workspaceChannelNavigationProvider);
    final settingsCtrl = ref.read(settingsControllerProvider.notifier);

    return ServerRail(
      servers: state.servers,
      folders: state.serverFolders,
      openFolderIds: openFolderIds,
      mutedServerIds: state.mutedServerIds,
      currentUserId: state.currentUserId,
      navSection: state.navSection,
      activeServerId: state.activeServerId,
      dmChannels: state.dmChannels,
      profiles: state.profiles,
      unreadByChannel: state.unreadByChannel,
      mutedChannelIds: state.mutedChannelIds,
      activeChannelId: state.activeChannelId,
      unreadForServer: (id) => unreads[id] ?? 0,
      notificationCountForServer: (id) => badges[id] ?? 0,
      unreadForDms: state.unreadCountForDms,
      favoriteCount: favoriteCount,
      isDemo: state.isDemo,
      developerMode: developerMode,
      canInviteServer: (sid) => state.hasPermission(sid, 'create_invite'),
      canOpenServerSettings: state.canOpenServerSettings,
      eventsEnabledForServer: (sid) =>
          state.isDemo ||
          state.isFeatureFlagEnabled('server_events', serverId: sid),
      canChangeServerNickname: (sid) =>
          state.hasPermission(sid, 'change_nickname'),
      serverNotificationLevels: state.serverNotificationLevels,
      serverQuietEveryoneIds: state.serverQuietEveryoneIds,
      serverQuietRoleIds: state.serverQuietRoleIds,
      serverMuteUntil: state.serverMuteUntil,
      canSuppressMentionsForServer: (sid) =>
          state.isDemo ||
          state.isFeatureFlagEnabled('notify_suppress', serverId: sid),
      onSetServerNotificationLevel: controller.setServerNotificationLevel,
      onSetServerNotificationSuppression:
          controller.setServerNotificationSuppression,
      onSetServerMuteDuration: controller.setServerMuteDuration,
      onSelectDms: () => controller.selectServer(null),
      onSelectDmChannel: openChannel,
      onSelectFavorites: controller.selectFavorites,
      onSelectDiscover: controller.selectDiscover,
      onCreateServer: widget.onCreateServer,
      onSelectServer: (sid) => controller.selectServer(sid),
      onToggleFolder: settingsCtrl.toggleFolderOpen,
      onUpdateFolder: controller.updateServerFolder,
      onMarkServerRead: controller.markServerRead,
      onJumpToUnread: controller.jumpToFirstUnreadInServer,
      onInvitePeople: widget.onInvitePeople,
      onToggleMuteServer: controller.toggleServerMuted,
      onAddToFolder:
          (sid, {String? folderId, String? newFolderName}) => controller
              .addServerToFolder(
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
    );
  }
}

class _ChannelSidebarHost extends ConsumerWidget {
  const _ChannelSidebarHost({
    required this.sidebarKey,
    required this.onOpenExternalLink,
    required this.onOpenMember,
    required this.onCreateGroup,
    required this.onEditGroup,
    required this.onAddGroupMembers,
  });

  final GlobalKey<ChannelSidebarState> sidebarKey;
  final ValueChanged<String> onOpenExternalLink;
  final void Function(String userId, Offset anchor) onOpenMember;
  final VoidCallback onCreateGroup;
  final ValueChanged<YapinChannel> onEditGroup;
  final ValueChanged<YapinChannel> onAddGroupMembers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(
      workspaceControllerProvider.select(
        (s) => (
          s.navSection,
          s.activeServerId,
          s.activeChannelId,
          s.servers,
          s.categories,
          s.channels,
          s.dmChannels,
          s.unreadByChannel,
          s.mentionsByChannel,
          s.mutedChannelIds,
          s.mutedServerIds,
          s.channelFilter,
          s.showingFriendsView,
          s.showingServerLobby,
          s.exploreSection,
        ),
      ),
    );
    ref.watch(
      workspaceControllerProvider.select(
        (s) => (
          s.visibilityInputs,
          s.participatedThreadIds,
          s.currentUserId,
          s.profiles,
          s.emojisById,
          s.navSection == WorkspaceNavSection.dms ? s.presenceByUser : null,
          s.navSection == WorkspaceNavSection.dms ? s.friends : null,
          s.serverNotificationLevels,
          s.serverQuietEveryoneIds,
          s.serverQuietRoleIds,
          s.serverMuteUntil,
        ),
      ),
    );
    final (favoriteChannelIds, hideMutedChannelsServerIds, developerMode) =
        ref.watch(
          settingsControllerProvider.select(
            (s) => (
              s.favoriteChannelIds,
              s.hideMutedChannelsServerIds,
              s.developerMode,
            ),
          ),
        );

    final state = ref.read(workspaceControllerProvider);
    final controller = ref.read(workspaceControllerProvider.notifier);
    final openChannel = ref.read(workspaceChannelNavigationProvider);
    final settingsCtrl = ref.read(settingsControllerProvider.notifier);
    final isFriendsView =
        state.navSection == WorkspaceNavSection.dms && state.showingFriendsView;

    return ChannelSidebar(
      key: sidebarKey,
      state: state,
      favoriteChannelIds: favoriteChannelIds,
      hideMutedChannels:
          state.activeServerId != null &&
          hideMutedChannelsServerIds.contains(state.activeServerId),
      onSelectChannel: (cid) => openChannel(
        cid,
        keepFavorites: state.navSection == WorkspaceNavSection.favorites,
      ),
      onFilterChanged: controller.setChannelFilter,
      onToggleFavorite: settingsCtrl.toggleFavoriteChannel,
      onToggleChannelMuted: controller.toggleChannelMuted,
      onMarkChannelRead: controller.markChannelRead,
      onMarkServerRead: controller.markServerRead,
      onToggleHideMutedChannels: settingsCtrl.toggleHideMutedChannels,
      onToggleServerMuted: controller.toggleServerMuted,
      onSetServerNotificationLevel: controller.setServerNotificationLevel,
      onSetServerNotificationSuppression:
          controller.setServerNotificationSuppression,
      onSetServerMuteDuration: controller.setServerMuteDuration,
      onLeaveServer: controller.leaveServer,
      onOpenExternalLink: onOpenExternalLink,
      onOpenMember: onOpenMember,
      developerMode: developerMode,
      showingFriendsView: isFriendsView,
      onSelectExploreSection: controller.selectExploreSection,
      onSelectFriends: controller.selectFriendsView,
      onCreateGroup: onCreateGroup,
      onOpenSavedNotes: controller.openSavedNotes,
      onEditGroup: onEditGroup,
      onAddGroupMembers: onAddGroupMembers,
      onLeaveGroup: (cid) => controller.leaveGroupDm(cid),
    );
  }
}

class _VoiceConnectionHost extends ConsumerWidget {
  const _VoiceConnectionHost({required this.onOpenProfile});

  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final voice = ref.watch(voiceControllerProvider.select((s) => s.call));
    if (voice == null) return const SizedBox.shrink();
    final profile = ref.watch(
      workspaceControllerProvider.select((s) => s.currentProfile),
    );
    final presenceStatus = ref.watch(
      settingsControllerProvider.select((s) => s.presenceStatus),
    );
    final voiceCtrl = ref.read(voiceControllerProvider.notifier);

    return VoiceConnectionPanel(
      call: voice,
      profile: profile,
      presenceStatus: presenceStatus,
      onDisconnect: () => unawaited(voiceCtrl.leave()),
      onOpenProfile: onOpenProfile,
      onToggleCamera: () => unawaited(handleVoiceCameraAction(context, ref)),
      onToggleScreenShare: () =>
          unawaited(handleVoiceScreenShareAction(context, ref)),
    );
  }
}

class _UserFooterHost extends ConsumerWidget {
  const _UserFooterHost({
    required this.onTapProfile,
    required this.onToggleMic,
    required this.onToggleDeafen,
    required this.onOpenSettings,
  });

  final VoidCallback onTapProfile;
  final VoidCallback onToggleMic;
  final VoidCallback onToggleDeafen;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(
      workspaceControllerProvider.select(
        (s) => (
          s.currentProfile,
          s.currentProfile?.customStatus?.isNotEmpty == true
              ? s.emojisById
              : null,
        ),
      ),
    );
    final voice = ref.watch(voiceControllerProvider.select((s) => s.call));
    final (presenceStatus, micMuted, deafened) = ref.watch(
      settingsControllerProvider.select(
        (s) => (s.presenceStatus, s.micMuted, s.deafened),
      ),
    );
    final state = ref.read(workspaceControllerProvider);

    return _SharedUserFooterBar(
      state: state,
      presenceStatus: presenceStatus,
      micMuted: voice?.effectiveMuted ?? micMuted,
      micActionMuted: voice == null ? micMuted : voice.muted || voice.deafened,
      deafened: voice?.deafened ?? deafened,
      onTapProfile: onTapProfile,
      onToggleMic: voice == null || (voice.canChangeAudio && voice.canSpeak)
          ? onToggleMic
          : null,
      onToggleDeafen: voice == null || voice.canChangeAudio
          ? onToggleDeafen
          : null,
      onOpenSettings: onOpenSettings,
    );
  }
}

class _MainContentHost extends ConsumerWidget {
  const _MainContentHost({
    required this.searchFocusNode,
    required this.voiceShortcutTrigger,
    required this.onOpenMember,
    required this.onOpenExternalLink,
    required this.onOpenSettings,
    required this.onEditChannel,
    required this.onCreateGroup,
    required this.onAddGroupMembers,
    required this.onEditGroup,
  });

  final FocusNode searchFocusNode;
  final ValueNotifier<int> voiceShortcutTrigger;
  final void Function(String userId, Offset anchor) onOpenMember;
  final ValueChanged<String> onOpenExternalLink;
  final Future<void> Function([SettingsTab tab]) onOpenSettings;
  final ValueChanged<YapinChannel> onEditChannel;
  final VoidCallback onCreateGroup;
  final ValueChanged<YapinChannel> onAddGroupMembers;
  final ValueChanged<YapinChannel> onEditGroup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (
      navSection,
      showingFriendsView,
      showingServerLobby,
      activeServerId,
      activeChannelId,
      activeChannelKind,
    ) = ref.watch(
      workspaceControllerProvider.select(
        (s) => (
          s.navSection,
          s.showingFriendsView,
          s.showingServerLobby,
          s.activeServerId,
          s.activeChannelId,
          s.activeChannel?.kind,
        ),
      ),
    );
    final controller = ref.read(workspaceControllerProvider.notifier);

    if (navSection == WorkspaceNavSection.discover) {
      ref.watch(
        workspaceControllerProvider.select(
          (s) => (
            s.exploreSection,
            s.discoverableServers,
            s.isLoadingDiscover,
            s.discoverQuery,
            s.discoverableBots,
            s.isLoadingDiscoverBots,
          ),
        ),
      );
      final state = ref.read(workspaceControllerProvider);
      return ServerDiscoveryPane(
        section: state.exploreSection,
        servers: state.discoverableServers,
        loading: state.isLoadingDiscover,
        query: state.discoverQuery,
        onQueryChanged: controller.setDiscoverQuery,
        onJoin: controller.joinPublicServerFromTag,
        onRefresh: () =>
            controller.loadDiscoverableServers(query: state.discoverQuery),
        bots: state.discoverableBots,
        loadingBots: state.isLoadingDiscoverBots,
        onLoadBots: (query, category, sort) => controller.loadDiscoverableBots(
          query: query,
          category: category,
          sort: sort,
        ),
        onBotQueryChanged: (query, category, sort) => controller
            .setDiscoverBotQuery(query, category: category, sort: sort),
        onLoadBotTargets: controller.fetchBotAddTargets,
        onAddBot: controller.addCommunityBot,
      );
    }

    if (navSection == WorkspaceNavSection.dms && showingFriendsView) {
      ref.watch(
        workspaceControllerProvider.select(
          (s) => (
            s.friends,
            s.profiles,
            s.presenceByUser,
            s.blockedUserIds,
            s.currentUserId,
          ),
        ),
      );
      final state = ref.read(workspaceControllerProvider);
      return FriendsPane(
        state: state,
        onOpenDm: controller.openDmWithUser,
        onOpenProfile: onOpenMember,
        onSendFriendRequest: controller.sendFriendRequest,
        onRespondFriendRequest: controller.respondFriendRequest,
        onRemoveFriend: controller.removeFriend,
        onToggleBlock: controller.toggleBlockUser,
        onCreateGroup: onCreateGroup,
      );
    }

    if (showingServerLobby &&
        activeChannelId == null &&
        activeServerId != null) {
      ref.watch(
        workspaceControllerProvider.select(
          (s) => (s.activeServer, s.profiles),
        ),
      );
      final state = ref.read(workspaceControllerProvider);
      final server = state.activeServer;
      if (server != null) {
        return ServerLobbyView(
          server: server,
          onOpenLink: onOpenExternalLink,
          onOpenMember: onOpenMember,
        );
      }
    }

    if (activeChannelKind == 'voice') {
      ref.watch(
        workspaceControllerProvider.select(
          (s) => (s.activeChannel, s.visibilityInputs, s.profiles),
        ),
      );
      final (voice, serverRoster) = ref.watch(
        voiceControllerProvider.select(
          (v) => (
            v.call,
            activeServerId != null ? v.rosters[activeServerId] : null,
          ),
        ),
      );
      final state = ref.read(workspaceControllerProvider);
      final activeVoiceChannel = state.activeChannel;
      if (activeVoiceChannel != null && activeVoiceChannel.isVoice) {
        final voiceCtrl = ref.read(voiceControllerProvider.notifier);
        if (voice != null && voice.channelId == activeVoiceChannel.id) {
          return VoiceCallStage(
            state: state,
            channel: activeVoiceChannel,
            call: voice,
            onOpenMember: onOpenMember,
            onOpenSettings: () => onOpenSettings(SettingsTab.voice),
          );
        }
        final roster =
            serverRoster ??
            ref
                .read(voiceControllerProvider)
                .rosters[activeVoiceChannel.serverId] ??
            const <RtVoiceMember>[];
        final activeVoiceMembers = roster
            .where((member) => member.channelId == activeVoiceChannel.id)
            .toList();
        return VoiceChannelView(
          channel: activeVoiceChannel,
          canConnect: state.hasChannelPermission(activeVoiceChannel, 'connect'),
          call: voice,
          members: activeVoiceMembers,
          profiles: state.profiles,
          onJoin: () => unawaited(voiceCtrl.join(activeVoiceChannel)),
          onOpenMember: onOpenMember,
        );
      }
    }

    if (activeChannelKind == 'forum') {
      final activeChannel = ref.watch(
        workspaceControllerProvider.select((s) => s.activeChannel),
      );
      if (activeChannel != null && activeChannel.isForum) {
        return ForumPane(
          key: ValueKey(activeChannelId),
          channel: activeChannel,
          onSettings: () => onEditChannel(activeChannel),
        );
      }
    }

    ref.watch(
      workspaceControllerProvider.select(
        (s) => (
          s.activeChannel,
          s.activeMessages,
          s.activeChannelId != null ? s.typingByChannel[s.activeChannelId] : null,
          s.activeUnreadBannerCount,
          s.activeChannelId != null
              ? s.hasMoreByChannel[s.activeChannelId]
              : null,
          s.activeChannelId != null &&
              s.loadingChannels.contains(s.activeChannelId),
        ),
      ),
    );
    ref.watch(
      workspaceControllerProvider.select(
        (s) => (
          s.reactionsByMessage,
          s.ephemeralRepliesByMessage,
          s.pollsByMessageId,
          s.profiles,
          s.emojisById,
          s.stickersById,
          s.inviteCardsByCode,
          s.messageSearchQuery,
          s.noticeMessage,
          s.participatedThreadIds,
          s.showMembers,
          s.visibilityInputs,
        ),
      ),
    );
    ref.watch(
      workspaceControllerProvider.select(
        (s) => (
          s.activeServerId != null ? s.commandsByServer[s.activeServerId] : null,
          s.activeServerId != null ? s.membersByServer[s.activeServerId] : null,
          s.activeServerId != null
              ? s.memberNicknames[s.activeServerId]
              : null,
          s.activeChannel?.isDm == true ? s.presenceByUser : null,
          s.activeChannel?.isDm == true ? s.dmChannels : null,
        ),
      ),
    );
    final (
      isFavorite,
      keybindOverrides,
      compactMode,
      quickReactionEmojis,
      showTypingIndicators,
      sendOnEnter,
      developerMode,
    ) = ref.watch(
      settingsControllerProvider.select(
        (s) => (
          activeChannelId != null &&
              s.favoriteChannelIds.contains(activeChannelId),
          s.keybindOverrides,
          s.compactMode,
          s.quickReactionEmojis,
          s.showTypingIndicators,
          s.sendOnEnter,
          s.developerMode,
        ),
      ),
    );

    final state = ref.read(workspaceControllerProvider);
    final settingsCtrl = ref.read(settingsControllerProvider.notifier);
    final openChannel = ref.read(workspaceChannelNavigationProvider);
    final mediaBridge = ref.read(nativeMediaBridgeProvider);
    final channel = state.activeChannel;

    return ChatPane(
      state: state,
      onEditChannel:
          channel?.serverId != null &&
              state.hasPermission(channel!.serverId!, 'manage_channels')
          ? onEditChannel
          : null,
      keybindOverrides: keybindOverrides,
      searchFocusNode: searchFocusNode,
      mediaBridge: mediaBridge,
      onAddGroupMembers: channel?.kind == 'group'
          ? () => onAddGroupMembers(channel!)
          : null,
      onEditGroup: channel?.kind == 'group'
          ? () => onEditGroup(channel!)
          : null,
      onLeaveGroup: channel?.kind == 'group'
          ? ({bool block = false}) =>
                controller.leaveGroupDm(channel!.id, block: block)
          : null,
      onSendAttachment: controller.sendMessageWithAttachment,
      onSendVoiceMessage: controller.sendVoiceMessage,
      voiceShortcutTrigger: voiceShortcutTrigger,
      onLoadStickers: controller.loadComposerStickers,
      onSearchGifs: controller.searchComposerGifs,
      isFavorite: isFavorite,
      compactMode: compactMode,
      quickReactionEmojis: quickReactionEmojis,
      showTypingIndicators: showTypingIndicators,
      sendOnEnter: sendOnEnter,
      developerMode: developerMode,
      onSendMessage: (content, {replyToId}) =>
          controller.sendMessage(content, replyToId: replyToId),
      onEditMessage: (messageId, channelId, content) => controller.editMessage(
        messageId: messageId,
        channelId: channelId,
        newContent: content,
      ),
      onDeleteMessage: (messageId, channelId) =>
          controller.deleteMessage(messageId: messageId, channelId: channelId),
      onTogglePin: (messageId, channelId) =>
          controller.togglePinMessage(messageId: messageId, channelId: channelId),
      onSaveImage: controller.saveRemoteImage,
      canManageMessages:
          channel != null && state.canManageMessagesInChannel(channel),
      onRetryMessage: controller.retryMessage,
      onDiscardMessage: controller.discardFailedMessage,
      onToggleReaction: (messageId, emoji, {superReaction = false}) =>
          controller.toggleReaction(
            messageId: messageId,
            emoji: emoji,
            superReaction: superReaction,
          ),
      onLoadOlder: () {
        final cid = ref.read(workspaceControllerProvider).activeChannelId;
        if (cid != null) {
          controller.loadMessages(cid, older: true);
        }
      },
      onToggleFavorite: () {
        final cid = ref.read(workspaceControllerProvider).activeChannelId;
        if (cid != null) {
          settingsCtrl.toggleFavoriteChannel(cid);
        }
      },
      onToggleMembers: controller.toggleMembersPane,
      onSearchChanged: controller.setMessageSearchQuery,
      onDismissUnreadBanner: controller.dismissUnreadBanner,
      onAuthorTap: onOpenMember,
      onChannelMentionTap: openChannel,
      onRoleMentionTap: (rid, pos) {
        final latest = ref.read(workspaceControllerProvider);
        final sid = latest.activeServerId ?? latest.activeChannel?.serverId;
        if (sid == null) return;
        final role = (latest.rolesByServer[sid] ?? const [])
            .where((r) => r.id == rid)
            .firstOrNull;
        if (role == null) return;
        final roleMap = latest.memberRolesByServer[sid] ?? const {};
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
          final profile = latest.profiles[entry.key];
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
          onTapMember: onOpenMember,
        );
      },
      onLinkTap: onOpenExternalLink,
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
    );
  }
}

class _MemberListHost extends ConsumerWidget {
  const _MemberListHost({
    required this.onMemberTap,
    required this.onMemberSecondaryTap,
  });

  final void Function(String userId, Offset anchor) onMemberTap;
  final void Function(String userId, Offset anchor) onMemberSecondaryTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visible = ref.watch(
      workspaceControllerProvider.select(
        (s) =>
            s.showMembers &&
            s.navSection != WorkspaceNavSection.discover &&
            !(s.navSection == WorkspaceNavSection.dms && s.showingFriendsView),
      ),
    );
    if (!visible) return const SizedBox.shrink();

    ref.watch(
      workspaceControllerProvider.select(
        (s) => (
          s.activeServerId,
          s.activeServerId == null ? s.activeChannel : null,
          s.activeServerId != null ? s.membersByServer[s.activeServerId] : null,
          s.activeServerId != null ? s.rolesByServer[s.activeServerId] : null,
          s.activeServerId != null
              ? s.memberRolesByServer[s.activeServerId]
              : null,
          s.activeServerId != null
              ? s.memberNicknames[s.activeServerId]
              : null,
          s.loadingMembersServers,
          s.memberLoadErrors,
          s.profiles,
          s.emojisById,
          s.presenceByUser,
          s.currentUserId,
        ),
      ),
    );
    final state = ref.read(workspaceControllerProvider);
    final controller = ref.read(workspaceControllerProvider.notifier);

    return RepaintBoundary(
      child: MemberListPane(
        state: state,
        onMemberTap: onMemberTap,
        onMemberSecondaryTap: onMemberSecondaryTap,
        onSearchMembers: controller.searchServerMembers,
        onRequestProfiles: controller.ensureProfiles,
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
