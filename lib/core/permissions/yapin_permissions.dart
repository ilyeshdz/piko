import '../models/channel.dart';
import '../models/server.dart';

/// Permissions granted by default to `@everyone` unless explicitly set to `false`.
const Set<String> basicPerms = <String>{
  'send_messages',
  'add_reactions',
  'attach_files',
  'embed_links',
  'use_external_emojis',
  'create_invite',
  'change_nickname',
  'connect',
  'speak',
  'create_polls',
  'read_history',
  'send_voice_messages',
  'use_headings',
  'create_threads',
  'send_in_threads',
  'use_activities',
};

/// Permissions implied by the legacy `roles.manage_server` boolean column.
const Set<String> legacyManageServerPerms = <String>{
  'manage_server',
  'manage_channels',
  'manage_roles',
  'manage_emojis',
  'kick_members',
  'ban_members',
  'timeout_members',
  'manage_nicknames',
  'manage_messages',
  'mention_everyone',
  'mute_members',
  'move_members',
};

/// Permissions implied by the legacy `roles.manage_messages` boolean column.
const Set<String> legacyManageMessagesPerms = <String>{
  'manage_messages',
  'timeout_members',
  'manage_nicknames',
  'mention_everyone',
  'mute_members',
};

/// Display metadata for a single permission toggle in Server Settings.
class PermissionMeta {
  const PermissionMeta({
    required this.key,
    required this.label,
    required this.description,
    this.dangerous = false,
  });

  final String key;
  final String label;
  final String description;
  final bool dangerous;
}

/// Grouped permission metadata used by the role editor UI.
const List<({String title, List<PermissionMeta> permissions})>
kPermissionGroups = <({String title, List<PermissionMeta> permissions})>[
  (
    title: 'General Server Permissions',
    permissions: <PermissionMeta>[
      PermissionMeta(
        key: 'administrator',
        label: 'Administrator',
        description:
            'Grants every server permission and bypasses restrictions.',
        dangerous: true,
      ),
      PermissionMeta(
        key: 'manage_server',
        label: 'Manage Server',
        description:
            'Edit server name, description, invites, and verification.',
      ),
      PermissionMeta(
        key: 'manage_channels',
        label: 'Manage Channels',
        description: 'Create, edit, and organize server channels.',
      ),
      PermissionMeta(
        key: 'manage_roles',
        label: 'Manage Roles',
        description: 'Create, reorder, and assign roles below your top role.',
      ),
      PermissionMeta(
        key: 'manage_events',
        label: 'Manage Events',
        description: 'Create, edit, start, end, and cancel server events.',
      ),
      PermissionMeta(
        key: 'manage_emojis',
        label: 'Manage Emojis',
        description: 'Upload and remove custom server emojis.',
      ),
      PermissionMeta(
        key: 'view_audit_log',
        label: 'View Audit Log',
        description: 'Inspect moderation and server configuration history.',
      ),
    ],
  ),
  (
    title: 'Membership Permissions',
    permissions: <PermissionMeta>[
      PermissionMeta(
        key: 'create_invite',
        label: 'Create Invite',
        description: 'Generate invite links to share this server.',
      ),
      PermissionMeta(
        key: 'change_nickname',
        label: 'Change Nickname',
        description: 'Change your own nickname inside this server.',
      ),
      PermissionMeta(
        key: 'manage_nicknames',
        label: 'Manage Nicknames',
        description: 'Change nicknames of members below your top role.',
      ),
      PermissionMeta(
        key: 'kick_members',
        label: 'Kick Members',
        description: 'Remove members from the server.',
        dangerous: true,
      ),
      PermissionMeta(
        key: 'ban_members',
        label: 'Ban Members',
        description: 'Permanently ban and unban members.',
        dangerous: true,
      ),
      PermissionMeta(
        key: 'timeout_members',
        label: 'Timeout Members',
        description: 'Temporarily restrict members from sending messages.',
      ),
    ],
  ),
  (
    title: 'Text & Voice Permissions',
    permissions: <PermissionMeta>[
      PermissionMeta(
        key: 'send_messages',
        label: 'Send Messages',
        description: 'Post messages in text channels.',
      ),
      PermissionMeta(
        key: 'read_history',
        label: 'Read Message History',
        description: 'Scroll back through earlier messages.',
      ),
      PermissionMeta(
        key: 'add_reactions',
        label: 'Add Reactions',
        description: 'React to messages with emojis.',
      ),
      PermissionMeta(
        key: 'attach_files',
        label: 'Attach Files',
        description: 'Upload images and files.',
      ),
      PermissionMeta(
        key: 'embed_links',
        label: 'Embed Links',
        description: 'Display rich link previews.',
      ),
      PermissionMeta(
        key: 'send_voice_messages',
        label: 'Send Voice Messages',
        description: 'Record and send voice clips.',
      ),
      PermissionMeta(
        key: 'create_polls',
        label: 'Create Polls',
        description: 'Start interactive polls in channels.',
      ),
      PermissionMeta(
        key: 'create_threads',
        label: 'Create Threads',
        description: 'Open focused discussion threads.',
      ),
      PermissionMeta(
        key: 'send_in_threads',
        label: 'Send in Threads',
        description: 'Reply inside threads.',
      ),
      PermissionMeta(
        key: 'use_external_emojis',
        label: 'Use External Emojis',
        description: 'Use custom emojis from other servers.',
      ),
      PermissionMeta(
        key: 'use_headings',
        label: 'Use Headings',
        description: 'Format messages with Markdown headings.',
      ),
      PermissionMeta(
        key: 'use_activities',
        label: 'Use Activities',
        description: 'Launch interactive activities.',
      ),
      PermissionMeta(
        key: 'connect',
        label: 'Connect',
        description: 'Join voice and stage channels.',
      ),
      PermissionMeta(
        key: 'speak',
        label: 'Speak',
        description: 'Transmit audio in voice channels.',
      ),
    ],
  ),
  (
    title: 'Moderation Permissions',
    permissions: <PermissionMeta>[
      PermissionMeta(
        key: 'manage_messages',
        label: 'Manage Messages',
        description: 'Pin, unpin, and delete other members’ messages.',
      ),
      PermissionMeta(
        key: 'manage_threads',
        label: 'Manage Threads',
        description: 'Lock, archive, and moderate discussion threads.',
      ),
      PermissionMeta(
        key: 'mention_everyone',
        label: 'Mention Everyone',
        description: 'Ping @everyone and @here.',
      ),
      PermissionMeta(
        key: 'mute_members',
        label: 'Mute Members',
        description: 'Server-mute members in voice channels.',
      ),
      PermissionMeta(
        key: 'move_members',
        label: 'Move Members',
        description: 'Move members between voice channels.',
      ),
    ],
  ),
];

/// Returns `true` when [currentUserId] owns [server] or holds a manual role
/// with `perms.administrator == true`.
bool isServerAdministrator(
  YapinServer server,
  List<YapinRole> userRoles,
  String currentUserId,
) {
  if (server.ownerId == currentUserId) return true;
  for (final role in userRoles) {
    if (!role.isManualRole) continue;
    if (role.perms['administrator'] == true) return true;
  }
  return false;
}

Set<String> _manualRoleIds(List<YapinRole> userRoles) {
  return <String>{
    for (final role in userRoles)
      if (role.isManualRole && role.id.isNotEmpty) role.id,
  };
}

/// Resolves the permission target channel: threads inherit overrides,
/// visibility, and `read_only` rules from their parent channel.
YapinChannel resolvePermissionTargetChannel(
  YapinChannel channel, {
  Map<String, YapinChannel> channelsById = const <String, YapinChannel>{},
  YapinChannel? parentChannel,
}) {
  if (!channel.isThread) return channel;
  if (parentChannel != null) return parentChannel;
  final pid = channel.parentId;
  if (pid != null && pid.isNotEmpty) {
    final parent = channelsById[pid];
    if (parent != null) return parent;
  }
  return channel;
}

/// Evaluates whether [currentUserId] holds [perm] on [server] following
/// Yapin's `server_perm_of` authorization rules (manual roles only).
bool hasServerPermission(
  YapinServer server,
  List<YapinRole> userRoles,
  String currentUserId,
  String perm,
) {
  if (server.ownerId == currentUserId) return true;

  for (final role in userRoles) {
    if (!role.isManualRole) continue;
    if (role.perms['administrator'] == true) return true;
    if (role.perms[perm] == true) return true;
    if (role.manageServer && legacyManageServerPerms.contains(perm)) {
      return true;
    }
    if (role.manageMessages && legacyManageMessagesPerms.contains(perm)) {
      return true;
    }
  }

  if (server.everyonePerms[perm] == true) {
    return true;
  }

  if (basicPerms.contains(perm) && server.everyonePerms[perm] != false) {
    return true;
  }

  return false;
}

/// Applies category overrides followed by channel overrides for [perm].
/// Within each scope: `@everyone` (`roleId == null`) deny then allow, then
/// matching user role overrides: any deny -> `false`, then any allow -> `true`.
bool applyChannelOverrides(
  bool base,
  List<YapinChannelOverride> overrides,
  YapinChannel channel,
  Set<String> userRoleIds,
  String perm,
) {
  bool applyScope(bool current, List<YapinChannelOverride> scoped) {
    if (scoped.isEmpty) return current;
    var result = current;
    for (final ov in scoped) {
      if (ov.roleId == null || ov.roleId!.isEmpty) {
        if (ov.deny.contains(perm)) result = false;
        if (ov.allow.contains(perm)) result = true;
      }
    }
    var roleDeny = false;
    var roleAllow = false;
    for (final ov in scoped) {
      final rid = ov.roleId;
      if (rid != null && rid.isNotEmpty && userRoleIds.contains(rid)) {
        if (ov.deny.contains(perm)) roleDeny = true;
        if (ov.allow.contains(perm)) roleAllow = true;
      }
    }
    if (roleDeny) result = false;
    if (roleAllow) result = true;
    return result;
  }

  final categoryId = channel.categoryId;
  final categoryOverrides = (categoryId == null || categoryId.isEmpty)
      ? const <YapinChannelOverride>[]
      : overrides
            .where(
              (ov) =>
                  ov.serverId == channel.serverId &&
                  ov.categoryId == categoryId &&
                  (ov.channelId == null || ov.channelId!.isEmpty),
            )
            .toList();
  final channelScopedOverrides = overrides
      .where(
        (ov) => ov.serverId == channel.serverId && ov.channelId == channel.id,
      )
      .toList();

  final afterCategory = applyScope(base, categoryOverrides);
  return applyScope(afterCategory, channelScopedOverrides);
}

/// Evaluates [perm] inside [channel], applying `channel_overrides` when
/// [channelOverridesEnabled] is `true`.
bool hasChannelPermission(
  YapinServer server,
  YapinChannel channel,
  List<YapinRole> userRoles,
  String currentUserId,
  String perm, {
  List<YapinChannelOverride> channelOverrides = const <YapinChannelOverride>[],
  bool channelOverridesEnabled = false,
  Map<String, YapinChannel> channelsById = const <String, YapinChannel>{},
  YapinChannel? parentChannel,
}) {
  if (isServerAdministrator(server, userRoles, currentUserId)) return true;
  final base = hasServerPermission(server, userRoles, currentUserId, perm);
  if (!channelOverridesEnabled || channelOverrides.isEmpty) return base;
  final target = resolvePermissionTargetChannel(
    channel,
    channelsById: channelsById,
    parentChannel: parentChannel,
  );
  return applyChannelOverrides(
    base,
    channelOverrides,
    target,
    _manualRoleIds(userRoles),
    perm,
  );
}

/// Evaluates whether [currentUserId] can see [channel].
bool canViewChannel(
  YapinServer server,
  YapinChannel channel,
  List<YapinRole> userRoles,
  String currentUserId, {
  List<YapinChannelOverride> channelOverrides = const <YapinChannelOverride>[],
  bool channelOverridesEnabled = false,
  Map<String, YapinChannel> channelsById = const <String, YapinChannel>{},
  YapinChannel? parentChannel,
}) {
  if (isServerAdministrator(server, userRoles, currentUserId)) return true;
  final target = resolvePermissionTargetChannel(
    channel,
    channelsById: channelsById,
    parentChannel: parentChannel,
  );
  final manualRoleIds = _manualRoleIds(userRoles);
  final hasAllowedRole = target.allowedRoles.any(manualRoleIds.contains);
  final visible =
      !target.isPrivate ||
      hasAllowedRole ||
      hasServerPermission(server, userRoles, currentUserId, 'manage_server');
  if (!channelOverridesEnabled) return visible;
  if (hasAllowedRole) return true;
  return applyChannelOverrides(
    visible,
    channelOverrides,
    target,
    manualRoleIds,
    'view_channel',
  );
}

/// Evaluates whether [currentUserId] can manage/unlock threads in [channel].
bool canManageThreads(
  YapinServer server,
  YapinChannel channel,
  List<YapinRole> userRoles,
  String currentUserId, {
  List<YapinChannelOverride> channelOverrides = const <YapinChannelOverride>[],
  bool channelOverridesEnabled = false,
  Map<String, YapinChannel> channelsById = const <String, YapinChannel>{},
  YapinChannel? parentChannel,
}) {
  final target = resolvePermissionTargetChannel(
    channel,
    channelsById: channelsById,
    parentChannel: parentChannel,
  );
  return hasChannelPermission(
        server,
        target,
        userRoles,
        currentUserId,
        'manage_threads',
        channelOverrides: channelOverrides,
        channelOverridesEnabled: channelOverridesEnabled,
        channelsById: channelsById,
      ) ||
      hasChannelPermission(
        server,
        target,
        userRoles,
        currentUserId,
        'manage_messages',
        channelOverrides: channelOverrides,
        channelOverridesEnabled: channelOverridesEnabled,
        channelsById: channelsById,
      ) ||
      hasServerPermission(server, userRoles, currentUserId, 'manage_channels');
}

/// Evaluates whether [currentUserId] can post messages in [channel], aligning
/// with Yapin's `canPost` rules (`read_only`, `postRoles`, `rules_channel`,
/// locked threads, and `channel_overrides`).
bool canSendMessagesInChannel(
  YapinServer server,
  YapinChannel channel,
  List<YapinRole> userRoles,
  String currentUserId, {
  List<YapinChannelOverride> channelOverrides = const <YapinChannelOverride>[],
  bool channelOverridesEnabled = false,
  bool rulesChannelEnabled = false,
  Map<String, YapinChannel> channelsById = const <String, YapinChannel>{},
  YapinChannel? parentChannel,
}) {
  if (!channel.isTextLike) return false;
  if (isServerAdministrator(server, userRoles, currentUserId)) return true;

  final target = resolvePermissionTargetChannel(
    channel,
    channelsById: channelsById,
    parentChannel: parentChannel,
  );
  if (channel.isThread) {
    if (!hasChannelPermission(
      server,
      target,
      userRoles,
      currentUserId,
      'send_in_threads',
      channelOverrides: channelOverrides,
      channelOverridesEnabled: channelOverridesEnabled,
      channelsById: channelsById,
    )) {
      return false;
    }
    if (channel.locked &&
        !canManageThreads(
          server,
          target,
          userRoles,
          currentUserId,
          channelOverrides: channelOverrides,
          channelOverridesEnabled: channelOverridesEnabled,
          channelsById: channelsById,
        )) {
      return false;
    }
  }

  if (channelOverridesEnabled &&
      !hasChannelPermission(
        server,
        target,
        userRoles,
        currentUserId,
        'send_messages',
        channelOverrides: channelOverrides,
        channelOverridesEnabled: channelOverridesEnabled,
        channelsById: channelsById,
      )) {
    return false;
  }

  final hasManageServer = hasServerPermission(
    server,
    userRoles,
    currentUserId,
    'manage_server',
  );
  if (rulesChannelEnabled && server.rulesChannelId == target.id) {
    return hasManageServer;
  }
  if (target.readOnly) {
    final manualRoleIds = _manualRoleIds(userRoles);
    return hasManageServer || target.postRoles.any(manualRoleIds.contains);
  }
  return channelOverridesEnabled ||
      hasManageServer ||
      hasServerPermission(server, userRoles, currentUserId, 'send_messages');
}

/// Evaluates whether [currentUserId] can add reactions in [channel].
/// Matches Yapin: reactions are NOT blocked by `read_only`.
bool canReactInChannel(
  YapinServer server,
  YapinChannel channel,
  List<YapinRole> userRoles,
  String currentUserId, {
  List<YapinChannelOverride> channelOverrides = const <YapinChannelOverride>[],
  bool channelOverridesEnabled = false,
  Map<String, YapinChannel> channelsById = const <String, YapinChannel>{},
  YapinChannel? parentChannel,
}) {
  if (!channel.isTextLike) return false;
  return hasChannelPermission(
    server,
    channel,
    userRoles,
    currentUserId,
    'add_reactions',
    channelOverrides: channelOverrides,
    channelOverridesEnabled: channelOverridesEnabled,
    channelsById: channelsById,
    parentChannel: parentChannel,
  );
}

/// Evaluates whether [currentUserId] can create polls in [channel].
bool canCreatePollInChannel(
  YapinServer server,
  YapinChannel channel,
  List<YapinRole> userRoles,
  String currentUserId, {
  List<YapinChannelOverride> channelOverrides = const <YapinChannelOverride>[],
  bool channelOverridesEnabled = false,
  bool rulesChannelEnabled = false,
  Map<String, YapinChannel> channelsById = const <String, YapinChannel>{},
  YapinChannel? parentChannel,
}) {
  if (!canSendMessagesInChannel(
    server,
    channel,
    userRoles,
    currentUserId,
    channelOverrides: channelOverrides,
    channelOverridesEnabled: channelOverridesEnabled,
    rulesChannelEnabled: rulesChannelEnabled,
    channelsById: channelsById,
    parentChannel: parentChannel,
  )) {
    return false;
  }
  return hasChannelPermission(
    server,
    channel,
    userRoles,
    currentUserId,
    'create_polls',
    channelOverrides: channelOverrides,
    channelOverridesEnabled: channelOverridesEnabled,
    channelsById: channelsById,
    parentChannel: parentChannel,
  );
}

/// Evaluates whether [currentUserId] can attach files in [channel].
bool canAttachFilesInChannel(
  YapinServer server,
  YapinChannel channel,
  List<YapinRole> userRoles,
  String currentUserId, {
  List<YapinChannelOverride> channelOverrides = const <YapinChannelOverride>[],
  bool channelOverridesEnabled = false,
  bool rulesChannelEnabled = false,
  Map<String, YapinChannel> channelsById = const <String, YapinChannel>{},
  YapinChannel? parentChannel,
}) {
  if (!canSendMessagesInChannel(
    server,
    channel,
    userRoles,
    currentUserId,
    channelOverrides: channelOverrides,
    channelOverridesEnabled: channelOverridesEnabled,
    rulesChannelEnabled: rulesChannelEnabled,
    channelsById: channelsById,
    parentChannel: parentChannel,
  )) {
    return false;
  }
  return hasChannelPermission(
    server,
    channel,
    userRoles,
    currentUserId,
    'attach_files',
    channelOverrides: channelOverrides,
    channelOverridesEnabled: channelOverridesEnabled,
    channelsById: channelsById,
    parentChannel: parentChannel,
  );
}

/// Evaluates whether [currentUserId] can send voice messages in [channel].
bool canSendVoiceInChannel(
  YapinServer server,
  YapinChannel channel,
  List<YapinRole> userRoles,
  String currentUserId, {
  List<YapinChannelOverride> channelOverrides = const <YapinChannelOverride>[],
  bool channelOverridesEnabled = false,
  bool rulesChannelEnabled = false,
  Map<String, YapinChannel> channelsById = const <String, YapinChannel>{},
  YapinChannel? parentChannel,
}) {
  if (!canSendMessagesInChannel(
    server,
    channel,
    userRoles,
    currentUserId,
    channelOverrides: channelOverrides,
    channelOverridesEnabled: channelOverridesEnabled,
    rulesChannelEnabled: rulesChannelEnabled,
    channelsById: channelsById,
    parentChannel: parentChannel,
  )) {
    return false;
  }
  return hasChannelPermission(
    server,
    channel,
    userRoles,
    currentUserId,
    'send_voice_messages',
    channelOverrides: channelOverrides,
    channelOverridesEnabled: channelOverridesEnabled,
    channelsById: channelsById,
    parentChannel: parentChannel,
  );
}

/// Returns a human-readable reason why [currentUserId] cannot send messages in
/// [channel], or `null` if posting is allowed.
String? channelSendRestrictionReason(
  YapinServer server,
  YapinChannel channel,
  List<YapinRole> userRoles,
  String currentUserId, {
  List<YapinChannelOverride> channelOverrides = const <YapinChannelOverride>[],
  bool channelOverridesEnabled = false,
  bool rulesChannelEnabled = false,
  Map<String, YapinChannel> channelsById = const <String, YapinChannel>{},
  YapinChannel? parentChannel,
}) {
  if (canSendMessagesInChannel(
    server,
    channel,
    userRoles,
    currentUserId,
    channelOverrides: channelOverrides,
    channelOverridesEnabled: channelOverridesEnabled,
    rulesChannelEnabled: rulesChannelEnabled,
    channelsById: channelsById,
    parentChannel: parentChannel,
  )) {
    return null;
  }
  if (channel.isThread && channel.locked) {
    return 'This thread is locked.';
  }
  final target = resolvePermissionTargetChannel(
    channel,
    channelsById: channelsById,
    parentChannel: parentChannel,
  );
  if (target.readOnly ||
      (rulesChannelEnabled && server.rulesChannelId == target.id)) {
    return 'This channel is read-only.';
  }
  return 'You do not have permission to send messages in this channel.';
}

/// Returns the highest role position in [roles], or `-1` when empty.
int topRolePosition(List<YapinRole> roles, {bool manualOnly = false}) {
  var top = -1;
  for (final role in roles) {
    if (manualOnly && !role.isManualRole) continue;
    if (role.position > top) top = role.position;
  }
  return top;
}

/// Returns `true` when [actorId] can moderate or edit roles of [targetId].
bool outranksMember(
  YapinServer server,
  String actorId,
  List<YapinRole> actorRoles,
  String targetId,
  List<YapinRole> targetRoles,
) {
  if (actorId == targetId) return false;
  if (targetId == server.ownerId) return false;
  if (actorId == server.ownerId) return true;
  return topRolePosition(actorRoles, manualOnly: true) >
      topRolePosition(targetRoles, manualOnly: true);
}

/// Whether [currentUserId] has any management permission that warrants opening
/// Server Settings for [server].
bool canOpenServerSettings(
  YapinServer server,
  List<YapinRole> userRoles,
  String currentUserId,
) {
  const settingsPerms = <String>[
    'manage_server',
    'manage_roles',
    'manage_channels',
    'kick_members',
    'ban_members',
    'timeout_members',
    'manage_nicknames',
    'view_audit_log',
  ];
  return settingsPerms.any(
    (p) => hasServerPermission(server, userRoles, currentUserId, p),
  );
}
