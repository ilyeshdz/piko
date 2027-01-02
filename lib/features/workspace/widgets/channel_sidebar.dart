import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/channel.dart';
import '../../../core/models/emoji.dart';
import '../../../core/models/profile.dart';
import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../core/utils/text_initials.dart';
import '../../../ui/piko_ui.dart';
import '../../voice/voice_controller.dart';
import '../workspace_state.dart';
import '../workspace_controller.dart';
import 'invite_server_dialog.dart';
import 'message_formatters.dart';
import 'server_menu_actions.dart';
import 'server_nickname_dialog.dart';
import 'server_events_dialog.dart';
import 'server_settings_dialog.dart';
import 'server_member_profile_dialog.dart';
import 'server_links_bar.dart';

class ChannelSidebar extends ConsumerStatefulWidget {
  const ChannelSidebar({
    super.key,
    required this.state,
    required this.favoriteChannelIds,
    required this.hideMutedChannels,
    required this.onSelectChannel,
    required this.onFilterChanged,
    required this.onToggleFavorite,
    required this.onToggleChannelMuted,
    required this.onMarkChannelRead,
    required this.onMarkServerRead,
    required this.onToggleHideMutedChannels,
    required this.onToggleServerMuted,
    required this.onLeaveServer,
    this.developerMode = false,
    this.showingFriendsView = false,
    this.onSelectExploreSection,
    this.onSelectFriends,
    this.onCreateGroup,
    this.onOpenSavedNotes,
    this.onEditGroup,
    this.onAddGroupMembers,
    this.onLeaveGroup,
    this.onOpenExternalLink,
    this.onOpenMember,
    this.onSetServerNotificationLevel,
    this.onSetServerNotificationSuppression,
    this.onSetServerMuteDuration,
  });

  final WorkspaceState state;
  final Set<String> favoriteChannelIds;
  final bool hideMutedChannels;
  final ValueChanged<String> onSelectChannel;
  final ValueChanged<String> onFilterChanged;
  final ValueChanged<String> onToggleFavorite;
  final ValueChanged<String> onToggleChannelMuted;
  final ValueChanged<String> onMarkChannelRead;
  final ValueChanged<String> onMarkServerRead;
  final ValueChanged<String> onToggleHideMutedChannels;
  final ValueChanged<String> onToggleServerMuted;
  final ValueChanged<String> onLeaveServer;
  final bool developerMode;
  final bool showingFriendsView;
  final ValueChanged<WorkspaceExploreSection>? onSelectExploreSection;
  final VoidCallback? onSelectFriends;
  final VoidCallback? onCreateGroup;
  final VoidCallback? onOpenSavedNotes;
  final ValueChanged<YapinChannel>? onEditGroup;
  final ValueChanged<YapinChannel>? onAddGroupMembers;
  final ValueChanged<String>? onLeaveGroup;
  final ValueChanged<String>? onOpenExternalLink;
  final void Function(String userId, Offset anchor)? onOpenMember;
  final void Function(String serverId, String? level)?
  onSetServerNotificationLevel;
  final void Function(
    String serverId, {
    required bool everyone,
    required bool roles,
  })?
  onSetServerNotificationSuppression;
  final void Function(String serverId, int? minutes)? onSetServerMuteDuration;

  @override
  ChannelSidebarState createState() => ChannelSidebarState();
}

class ChannelSidebarState extends ConsumerState<ChannelSidebar> {
  final Set<String> _collapsedCategories = <String>{};

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final state = widget.state;

    return Container(
      width: 240,
      decoration: BoxDecoration(
        color: colors.sidebarBg,
        border: Border(right: BorderSide(color: colors.border)),
      ),
      child: switch (state.navSection) {
        WorkspaceNavSection.server => _buildServerView(
          context,
          state.activeServer,
        ),
        WorkspaceNavSection.dms => _buildDmsView(context),
        WorkspaceNavSection.favorites => _buildFavoritesView(context),
        WorkspaceNavSection.discover => _buildExploreView(context),
      },
    );
  }

  Widget _buildExploreView(BuildContext context) {
    final colors = context.pikoColors;
    final section = widget.state.exploreSection;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          height: 54,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.border)),
          ),
          child: Text(
            'Explore',
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(9, 8, 9, 0),
          child: Column(
            children: <Widget>[
              PikoNavigationRow(
                label: 'Communities',
                icon: LucideIcons.users,
                selected: section == WorkspaceExploreSection.communities,
                onPressed: () => widget.onSelectExploreSection?.call(
                  WorkspaceExploreSection.communities,
                ),
              ),
              const SizedBox(height: 3),
              PikoNavigationRow(
                label: 'Bots',
                icon: LucideIcons.bot,
                selected: section == WorkspaceExploreSection.bots,
                onPressed: () => widget.onSelectExploreSection?.call(
                  WorkspaceExploreSection.bots,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _openServerDropdown(
    BuildContext context,
    YapinServer server,
    Offset position,
  ) {
    final isMuted = widget.state.mutedServerIds.contains(server.id);
    final isOwner = server.ownerId == widget.state.currentUserId;
    final canManage = widget.state.canOpenServerSettings(server.id);

    showPikoPopoverMenu(
      context: context,
      position: position,
      width: 232,
      entries: <PikoMenuEntry>[
        ...serverMenuActions(
          server: server,
          isOwner: isOwner,
          isMuted: isMuted,
          notificationLevel:
              widget.state.serverNotificationLevels[server.id] ?? 'mentions',
          quietEveryone: widget.state.serverQuietEveryoneIds.contains(
            server.id,
          ),
          quietRoles: widget.state.serverQuietRoleIds.contains(server.id),
          mutedUntil: widget.state.serverMuteUntil[server.id],
          canSuppressMentions:
              widget.state.isDemo ||
              widget.state.isFeatureFlagEnabled(
                'notify_suppress',
                serverId: server.id,
              ),
          canInvite: widget.state.hasPermission(server.id, 'create_invite'),
          canOpenSettings: canManage,
          eventsEnabled:
              widget.state.isDemo ||
              widget.state.isFeatureFlagEnabled(
                'server_events',
                serverId: server.id,
              ),
          onEvents: () => ServerEventsDialog.show(context, server),
          canChangeNickname: widget.state.hasPermission(
            server.id,
            'change_nickname',
          ),
          onChangeNickname: () => ServerNicknameDialog.show(context, server),
          onInvite: () =>
              InviteServerDialog.show(context: context, server: server),
          onMarkRead: () => widget.onMarkServerRead(server.id),
          onToggleMute: () => widget.onToggleServerMuted(server.id),
          onSetNotificationLevel: (level) =>
              widget.onSetServerNotificationLevel?.call(server.id, level),
          onSetQuietEveryone: (value) =>
              widget.onSetServerNotificationSuppression?.call(
                server.id,
                everyone: value,
                roles: widget.state.serverQuietRoleIds.contains(server.id),
              ),
          onSetQuietRoles: (value) =>
              widget.onSetServerNotificationSuppression?.call(
                server.id,
                everyone: widget.state.serverQuietEveryoneIds.contains(
                  server.id,
                ),
                roles: value,
              ),
          onSetMuteDuration: (minutes) =>
              widget.onSetServerMuteDuration?.call(server.id, minutes),
          onOpenSettings: () =>
              ServerSettingsDialog.show(context: context, server: server),
          onEditProfile: () => ServerMemberProfileDialog.show(context, server),
          onLeave: () => widget.onLeaveServer(server.id),
        ),
        const PikoMenuEntry.divider(),
        PikoMenuEntry(
          label: 'Hide Muted Channels',
          checked: widget.hideMutedChannels,
          onTap: () => widget.onToggleHideMutedChannels(server.id),
        ),
      ],
    );
  }

  void _openChannelMenu(
    BuildContext context,
    YapinChannel channel,
    Offset position,
  ) {
    final isFav = widget.favoriteChannelIds.contains(channel.id);
    final isMuted = widget.state.mutedChannelIds.contains(channel.id);
    final canEdit = _canEditChannel(channel);

    showPikoPopoverMenu(
      context: context,
      position: position,
      width: 224,
      entries: <PikoMenuEntry>[
        if (canEdit) ...<PikoMenuEntry>[
          PikoMenuEntry(
            label: 'Edit channel',
            icon: LucideIcons.settings2,
            onTap: () => openEditChannel(context, channel),
          ),
          const PikoMenuEntry.divider(),
        ],
        PikoMenuEntry(
          label: 'Mark as read',
          icon: LucideIcons.listChecks,
          onTap: () => widget.onMarkChannelRead(channel.id),
        ),
        PikoMenuEntry(
          label: isFav ? 'Remove from Favorites' : 'Add to Favorites',
          icon: LucideIcons.star,
          onTap: () => widget.onToggleFavorite(channel.id),
        ),
        PikoMenuEntry(
          label: isMuted ? 'Unmute channel' : 'Mute channel',
          icon: isMuted ? LucideIcons.bellRing : LucideIcons.bellOff,
          onTap: () => widget.onToggleChannelMuted(channel.id),
        ),
        if (canEdit) ...<PikoMenuEntry>[
          const PikoMenuEntry.divider(),
          PikoMenuEntry(
            label: 'Delete channel',
            icon: LucideIcons.trash2,
            isDanger: true,
            onTap: () => _confirmDeleteChannel(context, channel),
          ),
        ],
        if (widget.developerMode) ...<PikoMenuEntry>[
          const PikoMenuEntry.divider(),
          PikoMenuEntry(
            label: 'Copy channel ID',
            icon: LucideIcons.badge,
            onTap: () => Clipboard.setData(ClipboardData(text: channel.id)),
          ),
        ],
      ],
    );
  }

  Future<void> _createChannel(
    BuildContext context,
    String serverId, {
    String? categoryId,
  }) async {
    final name = TextEditingController();
    var kind = 'text';
    var isPrivate = false;
    var submitting = false;

    Future<void> submit(
      BuildContext dialogContext,
      StateSetter setDialogState,
    ) async {
      if (name.text.trim().isEmpty || submitting) return;
      setDialogState(() => submitting = true);
      try {
        final controller = ref.read(workspaceControllerProvider.notifier);
        final channelId = await controller.createServerChannel(
          serverId,
          name: name.text.trim(),
          kind: kind == 'suggestions' ? 'text' : kind,
          categoryId: categoryId,
        );
        if (channelId.isEmpty) {
          throw StateError('Yapin did not return a channel ID.');
        }
        if (isPrivate || kind == 'suggestions') {
          await controller.updateServerChannel(
            channelId,
            isPrivate: isPrivate ? true : null,
            allowedRoles: isPrivate ? const <String>[] : null,
            suggestions: kind == 'suggestions' ? true : null,
          );
        }
        await controller.refreshServerChannels(serverId);
        if (!dialogContext.mounted) return;
        Navigator.of(dialogContext).pop();
      } on Object catch (error) {
        if (!dialogContext.mounted) return;
        setDialogState(() => submitting = false);
        showPikoToast(
          context: dialogContext,
          message: error.toString(),
          variant: PikoToastVariant.danger,
        );
      }
    }

    try {
      await showPikoDialog<void>(
        context: context,
        barrierLabel: 'Create channel',
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => PikoDialog(
            title: 'Create channel',
            maxWidth: 560,
            maxHeight: 820,
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                PikoRadioGroup<String>(
                  heading: 'Channel type',
                  value: kind,
                  options: <PikoRadioOption<String>>[
                    PikoRadioOption<String>(
                      value: 'text',
                      title: 'Text',
                      description: 'Send messages, images, GIFs and emoji',
                      icon: LucideIcons.hash,
                    ),
                    PikoRadioOption<String>(
                      value: 'voice',
                      title: 'Voice',
                      description: 'Hang out together with voice, video and screen share',
                      icon: LucideIcons.audioLines,
                    ),
                    if (widget.state.isDemo ||
                        widget.state.isFeatureFlagEnabled(
                          'forums',
                          serverId: serverId,
                        ))
                      PikoRadioOption<String>(
                        value: 'forum',
                        title: 'Forum',
                        description: 'Posts organized by topic and tags',
                        icon: LucideIcons.messagesSquare,
                      ),
                    if (widget.state.isFeatureFlagEnabled(
                      'server_suggestions',
                      serverId: serverId,
                    ))
                      const PikoRadioOption<String>(
                        value: 'suggestions',
                        title: 'Suggestions',
                        description: 'Collect ideas and let members vote',
                        icon: LucideIcons.lightbulb,
                      ),
                  ],
                  onChanged: submitting
                      ? null
                      : (value) => setDialogState(() => kind = value),
                ),
                const SizedBox(height: 16),
                PikoInput(
                  controller: name,
                  label: 'Channel name',
                  hintText: 'new-channel',
                  prefixIcon: LucideIcons.hash,
                  onChanged: (_) => setDialogState(() {}),
                  onSubmitted: (_) => submit(dialogContext, setDialogState),
                ),
                const SizedBox(height: 12),
                PikoSettingTile(
                  title: 'Private channel',
                  description:
                      'Only selected members and roles can view this channel.',
                  leading: const Icon(LucideIcons.lockKeyhole, size: 16),
                  trailing: PikoSwitch(
                    value: isPrivate,
                    onChanged: submitting
                        ? null
                        : (value) => setDialogState(() => isPrivate = value),
                  ),
                ),
              ],
            ),
            actions: <Widget>[
              PikoButton(
                label: 'Cancel',
                variant: PikoButtonVariant.secondary,
                onPressed: submitting
                    ? null
                    : () => Navigator.of(dialogContext).pop(),
              ),
              PikoButton(
                label: 'Create channel',
                loading: submitting,
                onPressed: name.text.trim().isEmpty
                    ? null
                    : () => submit(dialogContext, setDialogState),
              ),
            ],
          ),
        ),
      );
    } finally {
      await Future<void>.delayed(const Duration(milliseconds: 160));
      name.dispose();
    }
  }

  Future<void> openEditChannel(
    BuildContext context,
    YapinChannel channel,
  ) async {
    final name = TextEditingController(text: channel.name ?? '');
    final topic = TextEditingController(text: channel.topic ?? '');
    final permissionSearch = TextEditingController();
    var submitting = false;
    var selectedCategory = 'Overview';
    var isPrivate = channel.isPrivate;
    var readOnly = channel.readOnly;
    var slowmode = channel.slowmode;
    var stage = channel.stage;
    var noImages = channel.noImages ?? false;
    var noGifs = channel.noGifs ?? false;
    var reactionSlowmode = channel.reactionSlowmode ?? 0;
    var suggestions = channel.suggestions ?? false;
    var allowedRoles = List<String>.of(channel.allowedRoles);
    var postRoles = List<String>.of(channel.postRoles);
    var selectedPermissionRoleId = 'everyone';
    final workspace = widget.state;
    final serverId = channel.serverId ?? '';
    bool flag(String key) =>
        workspace.isFeatureFlagEnabled(key, serverId: serverId);
    final channelRoles =
        workspace.rolesByServer[serverId] ?? const <YapinRole>[];
    final permissionDrafts = <String, YapinChannelOverride>{
      for (final override
          in workspace.channelOverridesByServer[serverId] ??
              const <YapinChannelOverride>[])
        if (override.channelId == channel.id)
          (override.roleId ?? 'everyone'): override,
    };
    final originalPermissionDrafts = Map<String, YapinChannelOverride>.of(
      permissionDrafts,
    );
    try {
      await showPikoDialog<void>(
        context: context,
        barrierLabel: 'Channel settings',
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final colors = dialogContext.pikoColors;
            final permissionRoles = <({String id, String label, Color? color})>[
              (id: 'everyone', label: '@everyone', color: null),
              ...channelRoles.map(
                (role) => (
                  id: role.id,
                  label: role.name,
                  color: parseHexColor(role.color),
                ),
              ),
            ];
            final selectedRoleId = selectedPermissionRoleId == 'everyone'
                ? null
                : selectedPermissionRoleId;
            final permissionOverride =
                permissionDrafts[selectedRoleId ?? 'everyone'];
            final permissionChanges =
                <String>{
                  ...permissionDrafts.keys,
                  ...originalPermissionDrafts.keys,
                }.any((key) {
                  final current = permissionDrafts[key];
                  final original = originalPermissionDrafts[key];
                  if (current == null || original == null) {
                    return current != original;
                  }
                  return current.allow.length != original.allow.length ||
                      current.deny.length != original.deny.length ||
                      !current.allow.containsAll(original.allow) ||
                      !current.deny.containsAll(original.deny);
                });
            final hasUnsavedChanges =
                name.text.trim() != (channel.name ?? '') ||
                topic.text != (channel.topic ?? '') ||
                isPrivate != channel.isPrivate ||
                allowedRoles
                    .toSet()
                    .difference(channel.allowedRoles.toSet())
                    .isNotEmpty ||
                channel.allowedRoles
                    .toSet()
                    .difference(allowedRoles.toSet())
                    .isNotEmpty ||
                readOnly != channel.readOnly ||
                postRoles
                    .toSet()
                    .difference(channel.postRoles.toSet())
                    .isNotEmpty ||
                channel.postRoles
                    .toSet()
                    .difference(postRoles.toSet())
                    .isNotEmpty ||
                slowmode != channel.slowmode ||
                stage != channel.stage ||
                noImages != (channel.noImages ?? false) ||
                noGifs != (channel.noGifs ?? false) ||
                reactionSlowmode != (channel.reactionSlowmode ?? 0) ||
                suggestions != (channel.suggestions ?? false) ||
                permissionChanges;
            return PikoModalFrame(
              maxWidth: 920,
              maxHeight: 640,
              child: Row(
                children: <Widget>[
                  Container(
                    width: 220,
                    decoration: BoxDecoration(
                      color: colors.sidebarBg,
                      border: Border(right: BorderSide(color: colors.border)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 12, 8),
                          child: Text(
                            '# ${channel.name ?? 'channel'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                          child: PikoSettingsNavItem(
                            label: 'Overview',
                            icon: LucideIcons.info,
                            selected: selectedCategory == 'Overview',
                            onTap: () => setDialogState(
                              () => selectedCategory = 'Overview',
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: PikoSettingsNavItem(
                            label: 'Permissions',
                            icon: LucideIcons.lockKeyhole,
                            selected: selectedCategory == 'Permissions',
                            onTap: () => setDialogState(
                              () => selectedCategory = 'Permissions',
                            ),
                          ),
                        ),
                        const Spacer(),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: Container(height: 1, color: colors.border),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
                          child: PikoSettingsNavItem(
                            label: 'Delete Channel',
                            icon: LucideIcons.trash2,
                            selected: false,
                            danger: true,
                            onTap: submitting
                                ? () {}
                                : () async {
                                    final deleted = await _confirmDeleteChannel(
                                      dialogContext,
                                      channel,
                                    );
                                    if (deleted && dialogContext.mounted) {
                                      Navigator.of(dialogContext).pop();
                                    }
                                  },
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Container(
                          height: 52,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(color: colors.border),
                            ),
                          ),
                          child: Row(
                            children: <Widget>[
                              Text(
                                selectedCategory,
                                style: TextStyle(
                                  color: colors.textPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Spacer(),
                              PikoIconButton(
                                icon: LucideIcons.x,
                                tooltip: 'Close',
                                shortcuts: const <String>['Esc'],
                                tooltipDirection: PikoTooltipDirection.bottom,
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                if (selectedCategory == 'Overview') ...<Widget>[
                                  Text(
                                    'Channel details',
                                    style: TextStyle(
                                      color: colors.textPrimary,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  PikoInput(
                                    controller: name,
                                    label: 'Name',
                                    onChanged: (_) => setDialogState(() {}),
                                  ),
                                  const SizedBox(height: 16),
                                  if (flag('channel_topics') &&
                                      channel.kind == 'text') ...<Widget>[
                                    PikoInput(
                                      controller: topic,
                                      label: 'Channel topic',
                                      minLines: 3,
                                      maxLines: 4,
                                      maxLength: 500,
                                      hintText: 'Let everyone know what this channel is about',
                                    ),
                                    const SizedBox(height: 16),
                                  ],
                                ],
                                if (selectedCategory == 'Permissions')
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: <Widget>[
                                      PikoSettingsSection(
                                        title: 'Channel Permissions',
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: <Widget>[
                                            if (permissionOverride != null)
                                              PikoBanner(
                                                message: 'This channel has custom permission overrides.',
                                                variant: PikoBannerVariant.info,
                                              ),
                                            const SizedBox(height: 10),
                                            PikoSettingTile(
                                              title: 'Private Channel',
                                              description: 'Only selected roles and members can view this channel.',
                                              trailing: PikoSwitch(
                                                value: isPrivate,
                                                onChanged: (value) =>
                                                    setDialogState(
                                                      () => isPrivate = value,
                                                    ),
                                              ),
                                            ),
                                            if (isPrivate)
                                              ...channelRoles.map(
                                                (role) => PikoSettingTile(
                                                  title: role.name,
                                                  compact: true,
                                                  trailing: PikoSwitch(
                                                    value: allowedRoles
                                                        .contains(role.id),
                                                    onChanged: (value) =>
                                                        setDialogState(() {
                                                          if (value) {
                                                            if (!allowedRoles
                                                                .contains(
                                                                  role.id,
                                                                )) {
                                                              allowedRoles.add(
                                                                role.id,
                                                              );
                                                            }
                                                          } else {
                                                            allowedRoles.remove(
                                                              role.id,
                                                            );
                                                          }
                                                        }),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 20),
                                      Row(
                                        children: <Widget>[
                                          Text(
                                            'Advanced permissions',
                                            style: TextStyle(
                                              color: colors.textPrimary,
                                              fontSize: 17,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const Spacer(),
                                          PikoIconButton(
                                            icon: LucideIcons.plus,
                                            tooltip: 'Add a role',
                                            onPressed: () => setDialogState(() {
                                              if (channelRoles.isNotEmpty) {
                                                selectedPermissionRoleId =
                                                    channelRoles.first.id;
                                              }
                                            }),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Choose a role, then set its channel-specific permissions.',
                                        style: TextStyle(
                                          color: colors.textSecondary,
                                          fontSize: 12,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          SizedBox(
                                            width: 170,
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: permissionRoles
                                                  .map(
                                                    (
                                                      role,
                                                    ) => PikoSettingsNavItem(
                                                      label: role.label,
                                                      icon:
                                                          role.id == 'everyone'
                                                          ? LucideIcons.users
                                                          : LucideIcons.shield,
                                                      iconColor: role.color,
                                                      selected:
                                                          selectedPermissionRoleId ==
                                                          role.id,
                                                      onTap: () => setDialogState(
                                                        () =>
                                                            selectedPermissionRoleId =
                                                                role.id,
                                                      ),
                                                    ),
                                                  )
                                                  .toList(),
                                            ),
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: <Widget>[
                                                PikoInput(
                                                  controller: permissionSearch,
                                                  hintText:
                                                      'Search permissions',
                                                  prefixIcon:
                                                      LucideIcons.search,
                                                  onChanged: (_) =>
                                                      setDialogState(() {}),
                                                ),
                                                const SizedBox(height: 12),
                                                for (final permission
                                                    in const <
                                                      (String, String, String)
                                                    >[
                                                      (
                                                        'view_channel',
                                                        'View Channel',
                                                        'Allows this role to view this channel.',
                                                      ),
                                                      (
                                                        'manage_channels',
                                                        'Manage Channel',
                                                        'Allows this role to change this channel’s settings.',
                                                      ),
                                                      (
                                                        'send_messages',
                                                        'Send Messages',
                                                        'Allows this role to send messages here.',
                                                      ),
                                                      (
                                                        'read_history',
                                                        'Read Message History',
                                                        'Allows this role to view earlier messages.',
                                                      ),
                                                      (
                                                        'attach_files',
                                                        'Attach Files',
                                                        'Allows this role to upload files and images.',
                                                      ),
                                                      (
                                                        'add_reactions',
                                                        'Add Reactions',
                                                        'Allows this role to add reactions.',
                                                      ),
                                                    ])
                                                  if (permission.$2
                                                      .toLowerCase()
                                                      .contains(
                                                        permissionSearch.text
                                                            .trim()
                                                            .toLowerCase(),
                                                      ))
                                                    _ChannelPermissionEditorRow(
                                                      title: permission.$2,
                                                      description:
                                                          permission.$3,
                                                      value:
                                                          permissionOverride
                                                                  ?.allow
                                                                  .contains(
                                                                    permission
                                                                        .$1,
                                                                  ) ==
                                                              true
                                                          ? true
                                                          : permissionOverride
                                                                    ?.deny
                                                                    .contains(
                                                                      permission
                                                                          .$1,
                                                                    ) ==
                                                                true
                                                          ? false
                                                          : null,
                                                      onChanged: (value) {
                                                        final allow =
                                                            Set<String>.of(
                                                              permissionOverride
                                                                      ?.allow ??
                                                                  const <
                                                                    String
                                                                  >{},
                                                            );
                                                        final deny =
                                                            Set<String>.of(
                                                              permissionOverride
                                                                      ?.deny ??
                                                                  const <
                                                                    String
                                                                  >{},
                                                            );
                                                        allow.remove(
                                                          permission.$1,
                                                        );
                                                        deny.remove(
                                                          permission.$1,
                                                        );
                                                        if (value == true) {
                                                          allow.add(
                                                            permission.$1,
                                                          );
                                                        } else if (value ==
                                                            false) {
                                                          deny.add(
                                                            permission.$1,
                                                          );
                                                        }
                                                        setDialogState(() {
                                                          permissionDrafts[selectedPermissionRoleId] =
                                                              YapinChannelOverride(
                                                                id:
                                                                    permissionOverride
                                                                        ?.id ??
                                                                    '',
                                                                serverId:
                                                                    serverId,
                                                                channelId:
                                                                    channel.id,
                                                                roleId:
                                                                    selectedRoleId,
                                                                allow: allow,
                                                                deny: deny,
                                                              );
                                                        });
                                                      },
                                                    ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                const SizedBox(height: 16),
                                if (selectedCategory == 'Overview' &&
                                    (channel.kind == 'text' ||
                                        channel.kind == 'forum'))
                                  PikoSettingsSection(
                                    title: 'Posting',
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: <Widget>[
                                        PikoSettingTile(
                                          title: 'Read-only',
                                          description: 'Only the roles selected below can post. Managers can always post.',
                                          trailing: PikoSwitch(
                                            value: readOnly,
                                            onChanged: (value) =>
                                                setDialogState(
                                                  () => readOnly = value,
                                                ),
                                          ),
                                        ),
                                        if (readOnly)
                                          ...channelRoles.map(
                                            (role) => PikoSettingTile(
                                              title: role.name,
                                              compact: true,
                                              trailing: PikoSwitch(
                                                value: postRoles.contains(
                                                  role.id,
                                                ),
                                                onChanged: (value) =>
                                                    setDialogState(() {
                                                      if (value) {
                                                        if (!postRoles.contains(
                                                          role.id,
                                                        )) {
                                                          postRoles.add(
                                                            role.id,
                                                          );
                                                        }
                                                      } else {
                                                        postRoles.remove(
                                                          role.id,
                                                        );
                                                      }
                                                    }),
                                              ),
                                            ),
                                          ),
                                        PikoSettingsField(
                                          label: 'Slowmode',
                                          description: 'How long people wait between messages. Moderators are not affected.',
                                          stackControl: true,
                                          child: PikoDropdown<int>(
                                            value: slowmode,
                                            items: const <int>[
                                              0,
                                              5,
                                              10,
                                              15,
                                              30,
                                              60,
                                              120,
                                              300,
                                            ],
                                            labelBuilder: (seconds) =>
                                                seconds == 0
                                                ? 'Off'
                                                : '$seconds seconds',
                                            onChanged: (value) =>
                                                setDialogState(
                                                  () => slowmode = value,
                                                ),
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        PikoSettingTile(
                                          title: 'Block images',
                                          description: 'Prevent image attachments in this channel.',
                                          trailing: PikoSwitch(
                                            value: noImages,
                                            onChanged: (value) =>
                                                setDialogState(
                                                  () => noImages = value,
                                                ),
                                          ),
                                        ),
                                        if (flag('no_gifs'))
                                          PikoSettingTile(
                                            title: 'Block GIFs',
                                            description:
                                                'Prevent GIFs in this channel.',
                                            trailing: PikoSwitch(
                                              value: noGifs,
                                              onChanged: (value) =>
                                                  setDialogState(
                                                    () => noGifs = value,
                                                  ),
                                            ),
                                          ),
                                        if (flag('reaction_slowmode'))
                                          PikoSettingsField(
                                            label: 'Reaction slowmode',
                                            description: 'Wait time between adding reactions.',
                                            stackControl: true,
                                            child: PikoDropdown<int>(
                                              value: reactionSlowmode,
                                              items: const <int>[
                                                0,
                                                5,
                                                10,
                                                15,
                                                30,
                                                60,
                                                120,
                                                300,
                                              ],
                                              labelBuilder: (seconds) =>
                                                  seconds == 0
                                                  ? 'Off'
                                                  : '$seconds seconds',
                                              onChanged: (value) =>
                                                  setDialogState(
                                                    () => reactionSlowmode =
                                                        value,
                                                  ),
                                            ),
                                          ),
                                        if (channel.kind == 'text' &&
                                            flag('server_suggestions'))
                                          PikoSettingTile(
                                            title: 'Suggestions channel',
                                            description: 'Turn the message box into a suggestion form with voting.',
                                            trailing: PikoSwitch(
                                              value: suggestions,
                                              onChanged: (value) =>
                                                  setDialogState(
                                                    () => suggestions = value,
                                                  ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                if (selectedCategory == 'Overview' &&
                                    channel.kind == 'voice' &&
                                    flag('stage_channels')) ...<Widget>[
                                  const SizedBox(height: 16),
                                  PikoSettingsSection(
                                    title: 'Voice',
                                    child: PikoSettingTile(
                                      title: 'Stage channel',
                                      description: 'Members join as listeners until a moderator invites them to speak.',
                                      trailing: PikoSwitch(
                                        value: stage,
                                        onChanged: (value) =>
                                            setDialogState(() => stage = value),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        if (hasUnsavedChanges)
                          PikoUnsavedChangesBar(
                            loading: submitting,
                            canSave: name.text.trim().isNotEmpty,
                            onReset: () => setDialogState(() {
                              name.text = channel.name ?? '';
                              topic.text = channel.topic ?? '';
                              isPrivate = channel.isPrivate;
                              allowedRoles = List<String>.of(
                                channel.allowedRoles,
                              );
                              readOnly = channel.readOnly;
                              postRoles = List<String>.of(channel.postRoles);
                              slowmode = channel.slowmode;
                              stage = channel.stage;
                              noImages = channel.noImages ?? false;
                              noGifs = channel.noGifs ?? false;
                              reactionSlowmode = channel.reactionSlowmode ?? 0;
                              suggestions = channel.suggestions ?? false;
                              permissionDrafts
                                ..clear()
                                ..addAll(originalPermissionDrafts);
                            }),
                            onSave: () async {
                              setDialogState(() => submitting = true);
                              try {
                                final controller = ref.read(
                                  workspaceControllerProvider.notifier,
                                );
                                await controller.updateServerChannel(
                                  channel.id,
                                  name: name.text.trim(),
                                  topic:
                                      flag('channel_topics') &&
                                          channel.kind == 'text'
                                      ? topic.text
                                      : null,
                                  isPrivate: isPrivate,
                                  allowedRoles: allowedRoles,
                                  readOnly:
                                      channel.kind == 'text' ||
                                          channel.kind == 'forum'
                                      ? readOnly
                                      : null,
                                  postRoles:
                                      channel.kind == 'text' ||
                                          channel.kind == 'forum'
                                      ? postRoles
                                      : null,
                                  slowmode:
                                      channel.kind == 'text' ||
                                          channel.kind == 'forum'
                                      ? slowmode
                                      : null,
                                  stage:
                                      channel.kind == 'voice' &&
                                          flag('stage_channels')
                                      ? stage
                                      : null,
                                  noImages: noImages,
                                  noGifs: flag('no_gifs') ? noGifs : null,
                                  reactionSlowmode:
                                      flag('reaction_slowmode') &&
                                          reactionSlowmode !=
                                              (channel.reactionSlowmode ?? 0)
                                      ? reactionSlowmode
                                      : null,
                                  suggestions:
                                      flag('server_suggestions') &&
                                          channel.kind == 'text'
                                      ? suggestions
                                      : null,
                                );
                                if (permissionChanges) {
                                  await controller
                                      .saveChannelPermissionOverrides(
                                        serverId: serverId,
                                        channelId: channel.id,
                                        overrides: permissionDrafts.values
                                            .toList(),
                                      );
                                }
                                await controller.refreshServerChannels(
                                  channel.serverId!,
                                );
                                if (!dialogContext.mounted) return;
                                Navigator.of(dialogContext).pop();
                              } on Object catch (error) {
                                if (!dialogContext.mounted) return;
                                setDialogState(() => submitting = false);
                                showPikoToast(
                                  context: dialogContext,
                                  message: error.toString(),
                                  variant: PikoToastVariant.danger,
                                );
                              }
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );
    } finally {
      await Future<void>.delayed(const Duration(milliseconds: 160));
      name.dispose();
      topic.dispose();
      permissionSearch.dispose();
    }
  }

  Future<void> _editCategory(
    BuildContext context,
    ChannelCategory category,
  ) async {
    final name = TextEditingController(text: category.name);
    try {
      await showPikoDialog<void>(
        context: context,
        barrierLabel: 'Rename category',
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => PikoDialog(
            title: 'Rename category',
            content: PikoInput(
              controller: name,
              label: 'Category name',
              onChanged: (_) => setDialogState(() {}),
            ),
            actions: <Widget>[
              PikoButton(
                label: 'Cancel',
                variant: PikoButtonVariant.secondary,
                onPressed: () => Navigator.of(dialogContext).pop(),
              ),
              PikoButton(
                label: 'Save',
                onPressed: name.text.trim().isEmpty
                    ? null
                    : () async {
                        try {
                          final controller = ref.read(
                            workspaceControllerProvider.notifier,
                          );
                          await controller.renameServerCategory(
                            category.id,
                            name.text.trim(),
                          );
                          await controller.refreshServerChannels(
                            category.serverId,
                          );
                          if (!dialogContext.mounted) return;
                          Navigator.of(dialogContext).pop();
                        } on Object catch (error) {
                          if (!dialogContext.mounted) return;
                          showPikoToast(
                            context: dialogContext,
                            message: error.toString(),
                            variant: PikoToastVariant.danger,
                          );
                        }
                      },
              ),
            ],
          ),
        ),
      );
    } finally {
      await Future<void>.delayed(const Duration(milliseconds: 160));
      name.dispose();
    }
  }

  Future<bool> _confirmDeleteChannel(
    BuildContext context,
    YapinChannel channel,
  ) async {
    final confirmed = await showPikoDialog<bool>(
      context: context,
      barrierLabel: 'Delete channel',
      builder: (dialogContext) => PikoDialog(
        title: 'Delete #${channel.name ?? 'channel'}?',
        content: const Text(
          'The channel will be moved to the server trash when recovery is available.',
        ),
        actions: <Widget>[
          PikoButton(
            label: 'Cancel',
            variant: PikoButtonVariant.secondary,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          PikoButton(
            label: 'Delete channel',
            variant: PikoButtonVariant.danger,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true || channel.serverId == null) return false;
    try {
      final controller = ref.read(workspaceControllerProvider.notifier);
      await controller.deleteServerChannel(channel.id);
      await controller.refreshServerChannels(channel.serverId!);
      return true;
    } on Object catch (error) {
      if (!context.mounted) return false;
      showPikoToast(
        context: context,
        message: error.toString(),
        variant: PikoToastVariant.danger,
      );
      return false;
    }
  }

  Widget _buildServerView(BuildContext context, YapinServer? server) {
    if (server == null) {
      return _buildDmsView(context);
    }
    final lobbyAvailable =
        (widget.state.isDemo ||
            widget.state.isFeatureFlagEnabled(
              'server_lobby',
              serverId: server.id,
            ) ||
            widget.state.isFeatureFlagEnabled(
              'lobby_v2',
              serverId: server.id,
            )) &&
        ref.watch(serverLobbyProvider(server.id)).asData?.value['enabled'] ==
            true;
    return Column(
      children: <Widget>[
        _ServerBannerHeader(
          server: server,
          onOpenMenu: (pos) => _openServerDropdown(context, server, pos),
        ),
        ServerLinksBar(
          links: server.links,
          onOpenLink: widget.onOpenExternalLink,
        ),
        if (lobbyAvailable)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: _ChannelRow(
              label: 'Lobby',
              selected:
                  widget.state.showingServerLobby &&
                  widget.state.activeChannelId == null,
              unreadCount: 0,
              isVoice: false,
              leading: Icon(
                LucideIcons.house,
                size: 17,
                color: context.pikoColors.textMuted,
              ),
              onTap: () => ref
                  .read(workspaceControllerProvider.notifier)
                  .openServerLobby(server.id),
            ),
          ),
        Expanded(child: _buildServerChannels(context, server.id)),
      ],
    );
  }

  Widget _buildDmsView(BuildContext context) {
    final colors = context.pikoColors;
    final dms = widget.state.filteredDmChannels;
    final pendingCount = widget.state.pendingFriendRequestCount;

    return Column(
      children: <Widget>[
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.border)),
          ),
          child: Text(
            'Direct Messages',
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
          child: PikoInput(
            hintText: 'Find a conversation',
            prefixIcon: LucideIcons.search,
            onChanged: widget.onFilterChanged,
          ),
        ),
        if (widget.onSelectFriends != null || widget.onOpenSavedNotes != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 2),
            child: Column(
              children: <Widget>[
                if (widget.onSelectFriends != null)
                  _ChannelRow(
                    label: 'Friends',
                    selected: widget.showingFriendsView,
                    unreadCount: pendingCount,
                    isVoice: false,
                    leading: Icon(
                      LucideIcons.users,
                      size: 16,
                      color: widget.showingFriendsView
                          ? colors.textPrimary
                          : colors.textSecondary,
                    ),
                    onTap: widget.onSelectFriends!,
                  ),
                if (widget.onOpenSavedNotes != null)
                  _ChannelRow(
                    label: 'Saved Notes',
                    selected: false,
                    unreadCount: 0,
                    isVoice: false,
                    leading: Icon(
                      LucideIcons.bookmark,
                      size: 16,
                      color: colors.textSecondary,
                    ),
                    onTap: widget.onOpenSavedNotes!,
                  ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 2),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'DIRECT MESSAGES',
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              if (widget.onCreateGroup != null)
                PikoIconButton(
                  icon: LucideIcons.plus,
                  tooltip: 'Create a group',
                  tooltipDirection: PikoTooltipDirection.right,
                  size: 22,
                  iconSize: 14,
                  onPressed: widget.onCreateGroup,
                ),
            ],
          ),
        ),
        Expanded(
          child: dms.isEmpty
              ? Center(
                  child: Text(
                    'No direct messages',
                    style: TextStyle(color: colors.textMuted, fontSize: 13),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  itemCount: dms.length,
                  itemBuilder: (context, index) {
                    final channel = dms[index];
                    final isGroup = channel.kind == 'group';
                    final title = channel.resolveTitle(
                      widget.state.currentUserId,
                      widget.state.profiles,
                    );
                    final otherId = !isGroup
                        ? channel.memberIds
                              .where((id) => id != widget.state.currentUserId)
                              .firstOrNull
                        : null;
                    final otherProfile = otherId != null
                        ? widget.state.profiles[otherId]
                        : null;
                    final status = otherId != null
                        ? widget.state.presenceByUser[otherId]
                        : null;
                    final selected =
                        !widget.showingFriendsView &&
                        widget.state.activeChannelId == channel.id;
                    final groupIconUrl = isGroup
                        ? YapinMediaUrlBuilder.resolve(
                            'icons',
                            channel.iconPath,
                          )
                        : null;
                    return _ChannelRow(
                      label: title,
                      nameStyle: isGroup ? null : otherProfile?.nameStyle,
                      nameBanner: isGroup ? null : otherProfile?.nameBanner,
                      subtitle: isGroup
                          ? '${channel.memberIds.length} members'
                          : otherProfile?.customStatus,
                      emojisById: widget.state.emojisById,
                      isDmRow: true,
                      selected: selected,
                      unreadCount:
                          widget.state.unreadByChannel[channel.id] ?? 0,
                      isVoice: false,
                      leading: isGroup
                          ? (groupIconUrl != null
                                ? PikoAvatar(
                                    initials: extractInitials(
                                      title,
                                      fallback: 'G',
                                    ),
                                    imageUrl: groupIconUrl,
                                    radius: 14,
                                    cutoutColor: selected
                                        ? colors.activeItemBg
                                        : colors.sidebarBg,
                                  )
                                : Container(
                                    width: 28,
                                    height: 28,
                                    decoration: BoxDecoration(
                                      color: colors.composerBg,
                                      shape: BoxShape.circle,
                                    ),
                                    alignment: Alignment.center,
                                    child: Icon(
                                      LucideIcons.users,
                                      size: 14,
                                      color: colors.textSecondary,
                                    ),
                                  ))
                          : PikoAvatar(
                              initials:
                                  otherProfile?.initials ??
                                  extractInitials(
                                    title,
                                    fallback: '?',
                                    maxCount: 1,
                                  ),
                              imageUrl: YapinMediaUrlBuilder.resolve(
                                'avatars',
                                otherProfile?.avatarPath,
                              ),
                              tint: parseHexColor(otherProfile?.accentColor),
                              decoration: otherProfile?.avatarDeco,
                              radius: 14,
                              presenceStatus: status ?? 'off',
                              cutoutColor: selected
                                  ? colors.activeItemBg
                                  : colors.sidebarBg,
                            ),
                      onTap: () => widget.onSelectChannel(channel.id),
                      onSecondaryTapUp: isGroup
                          ? (d) => _openGroupMenu(
                              context,
                              channel,
                              d.globalPosition,
                            )
                          : (d) => _openChannelMenu(
                              context,
                              channel,
                              d.globalPosition,
                            ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  void _openGroupMenu(
    BuildContext context,
    YapinChannel channel,
    Offset position,
  ) {
    final isMuted = widget.state.mutedChannelIds.contains(channel.id);
    showPikoPopoverMenu(
      context: context,
      position: position,
      width: 224,
      entries: <PikoMenuEntry>[
        if (widget.onEditGroup != null)
          PikoMenuEntry(
            label: 'Edit group',
            icon: LucideIcons.pencil,
            onTap: () => widget.onEditGroup!(channel),
          ),
        if (widget.onAddGroupMembers != null)
          PikoMenuEntry(
            label: 'Add members',
            icon: LucideIcons.userPlus,
            onTap: () => widget.onAddGroupMembers!(channel),
          ),
        PikoMenuEntry(
          label: 'Mark as read',
          icon: LucideIcons.listChecks,
          onTap: () => widget.onMarkChannelRead(channel.id),
        ),
        PikoMenuEntry(
          label: isMuted ? 'Unmute group' : 'Mute group',
          icon: isMuted ? LucideIcons.bellRing : LucideIcons.bellOff,
          onTap: () => widget.onToggleChannelMuted(channel.id),
        ),
        if (widget.onLeaveGroup != null) ...<PikoMenuEntry>[
          const PikoMenuEntry.divider(),
          PikoMenuEntry(
            label: 'Leave group',
            icon: LucideIcons.logOut,
            isDanger: true,
            onTap: () => widget.onLeaveGroup!(channel.id),
          ),
        ],
        if (widget.developerMode) ...<PikoMenuEntry>[
          const PikoMenuEntry.divider(),
          PikoMenuEntry(
            label: 'Copy channel ID',
            icon: LucideIcons.badge,
            onTap: () => Clipboard.setData(ClipboardData(text: channel.id)),
          ),
        ],
      ],
    );
  }

  Widget _buildFavoritesView(BuildContext context) {
    final colors = context.pikoColors;
    final favs = widget.state.allChannels
        .where(
          (c) =>
              widget.favoriteChannelIds.contains(c.id) &&
              widget.state.canViewChannel(c),
        )
        .toList();

    return Column(
      children: <Widget>[
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.border)),
          ),
          child: Row(
            children: <Widget>[
              Icon(LucideIcons.star, size: 17, color: colors.idle),
              const SizedBox(width: 7),
              Text(
                'Favorites',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: favs.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Click the star icon in any channel header to keep it pinned here.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  itemCount: favs.length,
                  itemBuilder: (context, index) {
                    final channel = favs[index];
                    final serverLabel = widget.state.serverNameFor(
                      channel.serverId,
                    );
                    final title = channel.resolveTitle(
                      widget.state.currentUserId,
                      widget.state.profiles,
                    );
                    return _ChannelRow(
                      label: title,
                      subtitle: serverLabel,
                      selected: widget.state.activeChannelId == channel.id,
                      unreadCount:
                          widget.state.unreadByChannel[channel.id] ?? 0,
                      isVoice: channel.isVoice,
                      leading: PikoChannelIcon(
                        channel: channel,
                        size: 16,
                        color: colors.idle,
                      ),
                      onTap: () => widget.onSelectChannel(channel.id),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Record? _treeInputs;
  Map<String?, List<YapinChannel>> _roots = const {};
  Map<String, List<YapinChannel>> _threads = const {};
  List<ChannelCategory> _categories = const [];

  void _updateChannelTree(String serverId) {
    final state = widget.state;
    final inputs = (
      serverId,
      state.visibilityInputs,
      state.categories,
      state.participatedThreadIds,
      state.channelFilter,
      widget.hideMutedChannels ? state.mutedChannelIds : null,
    );
    if (inputs == _treeInputs) return;
    final channels = widget.state.channelsForServer(serverId).where((c) {
      return !widget.hideMutedChannels ||
          !widget.state.mutedChannelIds.contains(c.id);
    }).toList();
    final categories = widget.state.categoriesForServer(serverId);
    final threads = <String, List<YapinChannel>>{};
    final matchingIds = channels.map((channel) => channel.id).toSet();
    for (final channel in widget.state.channels) {
      final parent = channel.parentId;
      if (!channel.isThread ||
          parent == null ||
          channel.serverId != serverId ||
          !widget.state.shouldShowThread(channel) ||
          (widget.hideMutedChannels &&
              widget.state.mutedChannelIds.contains(channel.id))) {
        continue;
      }
      if (matchingIds.contains(parent) || matchingIds.contains(channel.id)) {
        threads.putIfAbsent(parent, () => []).add(channel);
      }
    }
    bool isRoot(YapinChannel channel) =>
        !channel.isThread &&
        (matchingIds.contains(channel.id) ||
            (threads[channel.id]?.isNotEmpty ?? false)) &&
        (matchingIds.contains(channel.id) ||
            widget.state.canViewChannel(channel)) &&
        (!widget.hideMutedChannels ||
            !widget.state.mutedChannelIds.contains(channel.id));
    final roots =
        widget.state.channels
            .where((c) => c.serverId == serverId && isRoot(c))
            .toList()
          ..sort((a, b) => a.position.compareTo(b.position));
    _roots = {};
    for (final channel in roots) {
      (_roots[channel.categoryId] ??= []).add(channel);
    }
    _categories = categories;
    _threads = threads;
    _treeInputs = inputs;
  }

  Widget _buildServerChannels(BuildContext context, String serverId) {
    final colors = context.pikoColors;
    _updateChannelTree(serverId);
    final threads = _threads;

    final entries = <(ChannelCategory?, YapinChannel?, bool)>[
      for (final ch in _roots[null] ?? const <YapinChannel>[])
        (null, ch, false),
    ];
    for (final cat in _categories) {
      final catChannels = _roots[cat.id] ?? const <YapinChannel>[];
      final collapsed = _collapsedCategories.contains(cat.id);
      entries.add((cat, null, collapsed));
      if (!collapsed) {
        for (final ch in catChannels) {
          entries.add((null, ch, false));
        }
      }
    }

    final canManageChannels = widget.state.hasPermission(
      serverId,
      'manage_channels',
    );
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onSecondaryTapUp: (details) =>
          _openEmptySpaceMenu(context, serverId, details.globalPosition),
      child: ReorderableListView.builder(
        key: PageStorageKey<String>('server-channels-$serverId'),
        buildDefaultDragHandles: false,
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
        itemCount: entries.length,
        onReorderItem: canManageChannels
            ? (oldIndex, newIndex) => _reorderServerEntries(
                serverId,
                entries,
                widget.state.channelsForServer(serverId),
                _categories,
                oldIndex,
                newIndex,
              )
            : (_, _) {},
        itemBuilder: (context, index) {
          final (cat, ch, collapsed) = entries[index];
          if (ch != null) {
            final children = threads[ch.id] ?? const <YapinChannel>[];
            return KeyedSubtree(
              key: ValueKey<String>('channel-${ch.id}'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ReorderableDragStartListener(
                    index: index,
                    enabled: canManageChannels,
                    child: _serverChannelRow(ch),
                  ),
                  for (var index = 0; index < children.length; index++)
                    Stack(
                      alignment: AlignmentDirectional.centerStart,
                      children: [
                        PositionedDirectional(
                          start: 16,
                          top: 0,
                          bottom: index == children.length - 1 ? null : 0,
                          child: Container(
                            width: 1,
                            height: index == children.length - 1 ? 14 : null,
                            color: colors.borderStrong,
                          ),
                        ),
                        PositionedDirectional(
                          start: 16,
                          child: Container(
                            width: 15,
                            height: 1,
                            color: colors.borderStrong,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsetsDirectional.only(start: 32),
                          child: _serverChannelRow(children[index]),
                        ),
                      ],
                    ),
                ],
              ),
            );
          }
          final category = cat!;
          return KeyedSubtree(
            key: ValueKey<String>('category-${category.id}'),
            child: ReorderableDragStartListener(
              index: index,
              enabled: canManageChannels,
              child: GestureDetector(
                onSecondaryTapUp: (details) => _openCategoryMenu(
                  context,
                  category,
                  details.globalPosition,
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(5),
                  onTap: () {
                    setState(() {
                      if (collapsed) {
                        _collapsedCategories.remove(category.id);
                      } else {
                        _collapsedCategories.add(category.id);
                      }
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 12, 2, 4),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            category.name,
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (canManageChannels)
                          PikoIconButton(
                            icon: LucideIcons.plus,
                            tooltip: 'Create channel',
                            size: 25,
                            iconSize: 14,
                            onPressed: () => _createChannel(
                              context,
                              serverId,
                              categoryId: category.id,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _reorderServerEntries(
    String serverId,
    List<(ChannelCategory?, YapinChannel?, bool)> current,
    List<YapinChannel> allChannels,
    List<ChannelCategory> allCategories,
    int oldIndex,
    int newIndex,
  ) async {
    final next = List<(ChannelCategory?, YapinChannel?, bool)>.from(current);
    final moved = next.removeAt(oldIndex);
    next.insert(newIndex, moved);
    final categoryIds = next
        .where((entry) => entry.$1 != null)
        .map((entry) => entry.$1!.id)
        .toList();
    final channelIds = <String>[];
    final channelCategoryIds = <String?>[];
    var activeCategoryId = null as String?;
    for (final entry in next) {
      if (entry.$1 != null) {
        activeCategoryId = entry.$1!.id;
      } else if (entry.$2 != null) {
        channelIds.add(entry.$2!.id);
        channelCategoryIds.add(activeCategoryId);
      }
    }
    final included = channelIds.toSet();
    for (final channel in allChannels) {
      if (!channel.isThread && included.add(channel.id)) {
        channelIds.add(channel.id);
        channelCategoryIds.add(channel.categoryId);
      }
    }
    for (final category in allCategories) {
      if (!categoryIds.contains(category.id)) categoryIds.add(category.id);
    }
    try {
      final controller = ref.read(workspaceControllerProvider.notifier);
      await controller.setServerChannelLayout(
        serverId,
        channelIds: channelIds,
        channelCategoryIds: channelCategoryIds,
        categoryIds: categoryIds,
      );
      await controller.refreshServerChannels(serverId);
    } on Object catch (error) {
      if (!mounted) return;
      showPikoToast(
        context: context,
        message: error.toString(),
        variant: PikoToastVariant.danger,
      );
    }
  }

  void _openCategoryMenu(
    BuildContext context,
    ChannelCategory category,
    Offset position,
  ) {
    if (!widget.state.hasPermission(category.serverId, 'manage_channels')) {
      return;
    }
    showPikoPopoverMenu(
      context: context,
      position: position,
      width: 200,
      entries: <PikoMenuEntry>[
        PikoMenuEntry(
          label: 'Create channel in category',
          icon: LucideIcons.plus,
          onTap: () => _createChannel(
            context,
            category.serverId,
            categoryId: category.id,
          ),
        ),
        PikoMenuEntry(
          label: 'Rename category',
          icon: LucideIcons.pencil,
          onTap: () => _editCategory(context, category),
        ),
        PikoMenuEntry(
          label: 'Delete category',
          icon: LucideIcons.trash2,
          isDanger: true,
          onTap: () => _confirmDeleteCategory(context, category),
        ),
      ],
    );
  }

  void _openEmptySpaceMenu(BuildContext context, String serverId, Offset pos) {
    if (!widget.state.hasPermission(serverId, 'manage_channels')) return;
    showPikoPopoverMenu(
      context: context,
      position: pos,
      width: 196,
      entries: <PikoMenuEntry>[
        PikoMenuEntry(
          label: 'Create channel',
          icon: LucideIcons.hash,
          onTap: () => _createChannel(context, serverId),
        ),
        PikoMenuEntry(
          label: 'Create category',
          icon: LucideIcons.folderPlus,
          onTap: () => _createCategory(context, serverId),
        ),
      ],
    );
  }

  Future<void> _createCategory(BuildContext context, String serverId) async {
    final name = TextEditingController();
    try {
      await showPikoDialog<void>(
        context: context,
        barrierLabel: 'Create category',
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => PikoDialog(
            title: 'Create category',
            content: PikoInput(
              controller: name,
              label: 'Category name',
              onChanged: (_) => setDialogState(() {}),
            ),
            actions: <Widget>[
              PikoButton(
                label: 'Cancel',
                variant: PikoButtonVariant.secondary,
                onPressed: () => Navigator.of(dialogContext).pop(),
              ),
              PikoButton(
                label: 'Create category',
                onPressed: name.text.trim().isEmpty
                    ? null
                    : () async {
                        try {
                          final controller = ref.read(
                            workspaceControllerProvider.notifier,
                          );
                          await controller.createServerCategory(
                            serverId,
                            name.text.trim(),
                          );
                          await controller.refreshServerChannels(serverId);
                          if (!dialogContext.mounted) return;
                          Navigator.of(dialogContext).pop();
                        } on Object catch (error) {
                          if (!dialogContext.mounted) return;
                          showPikoToast(
                            context: dialogContext,
                            message: error.toString(),
                            variant: PikoToastVariant.danger,
                          );
                        }
                      },
              ),
            ],
          ),
        ),
      );
    } finally {
      name.dispose();
    }
  }

  Future<void> _confirmDeleteCategory(
    BuildContext context,
    ChannelCategory category,
  ) async {
    final confirmed = await showPikoDialog<bool>(
      context: context,
      barrierLabel: 'Delete category',
      builder: (dialogContext) => PikoDialog(
        title: 'Delete ${category.name}?',
        content: const Text(
          'Channels in this category will remain in the server and become uncategorized.',
        ),
        actions: <Widget>[
          PikoButton(
            label: 'Cancel',
            variant: PikoButtonVariant.secondary,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          PikoButton(
            label: 'Delete category',
            variant: PikoButtonVariant.danger,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final controller = ref.read(workspaceControllerProvider.notifier);
      await controller.deleteServerCategory(category.id);
      await controller.refreshServerChannels(category.serverId);
    } on Object catch (error) {
      if (!context.mounted) return;
      showPikoToast(
        context: context,
        message: error.toString(),
        variant: PikoToastVariant.danger,
      );
    }
  }

  bool _canEditChannel(YapinChannel channel) =>
      !channel.isThread &&
      widget.state.hasPermission(channel.serverId ?? '', 'manage_channels');

  Widget _serverChannelRow(YapinChannel channel) {
    final colors = context.pikoColors;
    final selected = widget.state.activeChannelId == channel.id;
    final unread = widget.state.unreadByChannel[channel.id] ?? 0;
    final activeServer = widget.state.activeServer;
    final isRules = activeServer?.rulesChannelId == channel.id;

    final joined =
        channel.isVoice &&
        ref.watch(
          voiceControllerProvider.select(
            (state) => state.call?.channelId == channel.id,
          ),
        );
    final row = _ChannelRow(
      label: channel.resolveTitle(
        widget.state.currentUserId,
        widget.state.profiles,
      ),
      selected: selected,
      unreadCount: unread,
      isVoice: channel.isVoice,
      muted: widget.state.mutedChannelIds.contains(channel.id),
      leading: channel.isThread
          ? null
          : PikoChannelIcon(
              channel: channel,
              isRules: isRules,
              size: 17,
              color: selected
                  ? colors.textPrimary
                  : (unread > 0 ? colors.textSecondary : colors.textMuted),
            ),
      onTap: () => widget.onSelectChannel(channel.id),
      onSettings: _canEditChannel(channel)
          ? () => openEditChannel(context, channel)
          : null,
      onSecondaryTapUp: (d) =>
          _openChannelMenu(context, channel, d.globalPosition),
    );
    if (!channel.isVoice) return row;
    final roster = ref.watch(
      voiceControllerProvider.select(
        (state) => state.rosters[channel.serverId],
      ),
    );
    final members = roster?.where((member) => member.channelId == channel.id);
    if (members == null || members.isEmpty) return row;
    return Column(
      children: [
        row,
        for (final member in members)
          Padding(
            padding: const EdgeInsets.fromLTRB(26, 2, 8, 2),
            child: Consumer(
              builder: (context, ref, _) {
                final profile = widget.state.profiles[member.userId];
                final name = profile?.effectiveName ?? 'Voice participant';
                final speaking =
                    !member.muted &&
                    !member.deafened &&
                    joined &&
                    ref.watch(
                      voiceControllerProvider.select(
                        (state) => state.speakers.contains(member.userId),
                      ),
                    );
                final status = speaking
                    ? 'Speaking'
                    : member.deafened
                    ? 'Deafened'
                    : member.muted
                    ? 'Muted'
                    : null;
                return Builder(
                  builder: (memberContext) => Semantics(
                    button: widget.onOpenMember != null,
                    label: status == null ? name : '$name, $status',
                    excludeSemantics: true,
                    child: MouseRegion(
                      cursor: widget.onOpenMember != null
                          ? SystemMouseCursors.click
                          : SystemMouseCursors.basic,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onOpenMember == null
                            ? null
                            : () {
                                final box =
                                    memberContext.findRenderObject()
                                        as RenderBox?;
                                final anchor = box != null
                                    ? box.localToGlobal(
                                        Offset(box.size.width, box.size.height),
                                      )
                                    : Offset.zero;
                                widget.onOpenMember!(member.userId, anchor);
                              },
                        child: Row(
                          children: [
                            PikoAvatar(
                              initials: profile?.initials ?? '?',
                              imageUrl: YapinMediaUrlBuilder.resolve(
                                'avatars',
                                profile?.avatarPath,
                              ),
                              radius: 9,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                name,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: speaking
                                      ? colors.online
                                      : colors.textSecondary,
                                  fontSize: 12,
                                  fontWeight: speaking
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                            if (status != null)
                              Icon(
                                speaking
                                    ? LucideIcons.audioLines
                                    : member.deafened
                                    ? LucideIcons.volumeOff
                                    : LucideIcons.micOff,
                                color: speaking
                                    ? colors.online
                                    : colors.textMuted,
                                size: 12,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _ServerBannerHeader extends StatelessWidget {
  const _ServerBannerHeader({required this.server, required this.onOpenMenu});

  final YapinServer server;
  final ValueChanged<Offset> onOpenMenu;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final bannerUrl = YapinMediaUrlBuilder.resolve(
      'banners',
      server.bannerPath,
    );

    final headerRow = MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Builder(
        builder: (headerCtx) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            final box = headerCtx.findRenderObject() as RenderBox?;
            final origin = box != null
                ? box.localToGlobal(Offset(8, box.size.height))
                : const Offset(72, 86);
            onOpenMenu(origin);
          },
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: <Widget>[
                if (server.isPartner) ...<Widget>[
                  const PartnerHomeBadge(size: 16),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    server.name,
                    style: TextStyle(
                      color: bannerUrl != null
                          ? Colors.white
                          : colors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      shadows: bannerUrl != null
                          ? const <Shadow>[
                              Shadow(
                                color: Color(0x99000000),
                                blurRadius: 6,
                                offset: Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(
                  LucideIcons.chevronDown,
                  size: 18,
                  color: bannerUrl != null
                      ? Colors.white
                      : colors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (bannerUrl == null) {
      return Container(
        height: 48,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.border)),
        ),
        child: headerRow,
      );
    }

    final alignX = ((server.bannerX - 50) / 50).clamp(-1.0, 1.0);
    final alignY = ((server.bannerY - 50) / 50).clamp(-1.0, 1.0);

    return PikoDecorativeMotion(
      child: SizedBox(
        height: 120,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            Builder(
              builder: (context) => Image(
                key: ValueKey(bannerUrl),
                gaplessPlayback: true,
                image: PikoImageCache.decorativeProvider(
                  bannerUrl,
                  paused: !TickerMode.valuesOf(context).enabled,
                  maxWidth: 384,
                  maxHeight: 192,
                ),
                fit: BoxFit.cover,
                filterQuality: FilterQuality.low,
                alignment: Alignment(alignX, alignY),
                errorBuilder: (_, _, _) =>
                    Container(color: colors.surfaceElevated),
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[Color(0x8C000000), Color(0x00000000)],
                  stops: <double>[0.0, 0.62],
                ),
              ),
            ),
            Align(alignment: Alignment.topCenter, child: headerRow),
          ],
        ),
      ),
    );
  }
}

class _ChannelPermissionEditorRow extends StatelessWidget {
  const _ChannelPermissionEditorRow({
    required this.title,
    required this.description,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String description;
  final bool? value;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: TextStyle(color: colors.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          PikoButton(
            label: 'Deny permission',
            icon: LucideIcons.x,
            iconOnly: true,
            size: PikoButtonSize.sm,
            variant: value == false
                ? PikoButtonVariant.danger
                : PikoButtonVariant.ghost,
            onPressed: value == false ? null : () => onChanged(false),
          ),
          PikoButton(
            label: 'Inherit permission',
            icon: LucideIcons.minus,
            iconOnly: true,
            size: PikoButtonSize.sm,
            variant: value == null
                ? PikoButtonVariant.secondary
                : PikoButtonVariant.ghost,
            onPressed: value == null ? null : () => onChanged(null),
          ),
          PikoButton(
            label: 'Allow permission',
            icon: LucideIcons.check,
            iconOnly: true,
            size: PikoButtonSize.sm,
            variant: value == true
                ? PikoButtonVariant.primary
                : PikoButtonVariant.ghost,
            onPressed: value == true ? null : () => onChanged(true),
          ),
        ],
      ),
    );
  }
}

class _ChannelRow extends StatefulWidget {
  const _ChannelRow({
    required this.label,
    this.subtitle,
    required this.selected,
    required this.unreadCount,
    required this.isVoice,
    this.muted = false,
    this.isDmRow = false,
    this.emojisById = const <String, YapinEmoji>{},
    required this.leading,
    required this.onTap,
    this.nameStyle,
    this.nameBanner,
    this.onSecondaryTapUp,
    this.onSettings,
  });

  final String label;
  final YapinNameStyle? nameStyle;
  final String? nameBanner;
  final String? subtitle;
  final bool selected;
  final int unreadCount;
  final bool isVoice;
  final bool muted;
  final bool isDmRow;
  final Map<String, YapinEmoji> emojisById;
  final Widget? leading;
  final VoidCallback onTap;
  final GestureTapUpCallback? onSecondaryTapUp;
  final VoidCallback? onSettings;

  @override
  State<_ChannelRow> createState() => _ChannelRowState();
}

class _ChannelRowState extends State<_ChannelRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final bg = widget.selected
        ? colors.activeItemBg
        : (_hovered ? colors.hoverBg : Colors.transparent);
    final fg = widget.selected || widget.unreadCount > 0 || _hovered
        ? colors.textPrimary
        : (widget.muted ? colors.textMuted : colors.textSecondary);
    final rawBanner = widget.nameBanner?.trim() ?? '';
    final hasNameplate =
        PikoCosmeticsScope.of(context).effectiveNameplates &&
        rawBanner.isNotEmpty &&
        rawBanner.toLowerCase() != 'none';
    final minHeight = widget.isDmRow || widget.subtitle != null
        ? 42.0
        : widget.leading == null
        ? 26.0
        : 32.0;

    final rowBody = Container(
      constraints: BoxConstraints(minHeight: minHeight),
      padding: EdgeInsets.symmetric(
        horizontal: 8,
        vertical: widget.isDmRow ? 5 : 4,
      ),
      decoration: hasNameplate
          ? null
          : BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(
                widget.isDmRow ? PikoRadii.md : PikoRadii.sm,
              ),
            ),
      child: Row(
        children: <Widget>[
          if (widget.leading case final leading?) ...[
            leading,
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (widget.nameStyle != null)
                  PikoStyledName(
                    text: widget.label,
                    nameStyle: widget.nameStyle,
                    fallbackColor: fg,
                    fontSize: 13.5,
                    fontWeight: widget.selected || widget.unreadCount > 0
                        ? FontWeight.w600
                        : FontWeight.w500,
                    hoverUnderline: false,
                  )
                else
                  Text(
                    widget.label,
                    style: TextStyle(
                      color: fg,
                      fontSize: 13.5,
                      fontWeight: widget.selected || widget.unreadCount > 0
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                if (widget.subtitle != null && widget.subtitle!.isNotEmpty)
                  PikoRichText(
                    text: widget.subtitle!,
                    emojisById: widget.emojisById,
                    interactive: false,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    baseStyle: TextStyle(
                      color: colors.textMuted,
                      fontSize: 10.5,
                    ),
                  ),
              ],
            ),
          ),
          if (!widget.isVoice && widget.unreadCount > 0)
            PikoUnreadBadge(count: widget.unreadCount),
          if (_hovered && widget.onSettings != null)
            PikoIconButton(
              icon: LucideIcons.settings,
              tooltip: 'Channel settings',
              size: 23,
              iconSize: 14,
              onPressed: widget.onSettings,
            ),
        ],
      ),
    );

    return Padding(
      padding: EdgeInsets.symmetric(vertical: widget.isDmRow ? 2 : 1),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onSecondaryTapUp: widget.onSecondaryTapUp,
          child: hasNameplate
              ? PikoNameplate(
                  value: rawBanner,
                  selected: widget.selected,
                  minHeight: minHeight,
                  padding: EdgeInsets.zero,
                  borderRadius: PikoRadii.md,
                  scrimColor: widget.selected
                      ? colors.activeItemBg
                      : colors.sidebarBg,
                  child: rowBody,
                )
              : rowBody,
        ),
      ),
    );
  }
}
