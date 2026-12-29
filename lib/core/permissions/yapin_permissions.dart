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
        description: 'Grants every server permission and bypasses restrictions.',
        dangerous: true,
      ),
      PermissionMeta(
        key: 'manage_server',
        label: 'Manage Server',
        description: 'Edit server name, description, invites, and verification.',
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

/// Evaluates whether [currentUserId] holds [perm] on [server] following
/// Yapin's `server_perm_of` authorization rules.
bool hasServerPermission(
  YapinServer server,
  List<YapinRole> userRoles,
  String currentUserId,
  String perm,
) {
  if (server.ownerId == currentUserId) return true;

  for (final role in userRoles) {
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

/// Returns the highest role position in [roles], or `-1` when empty.
int topRolePosition(List<YapinRole> roles) {
  var top = -1;
  for (final role in roles) {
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
  return topRolePosition(actorRoles) > topRolePosition(targetRoles);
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
