import '../../core/models/bootstrap_payload.dart';
import '../../core/models/bot.dart';
import '../../core/models/channel.dart';
import '../../core/models/command.dart';
import '../../core/models/emoji.dart';
import '../../core/models/message.dart';
import '../../core/models/media_picker.dart';
import '../../core/models/profile.dart';
import '../../core/models/server.dart';
import '../../core/permissions/yapin_permissions.dart' as perms;
import '../../core/realtime/realtime_models.dart';

/// Top-level rail navigation mode.
enum WorkspaceNavSection { server, dms, favorites, discover }

enum WorkspaceExploreSection { communities, bots }

/// Immutable snapshot of the active Piko desktop workspace.
class WorkspaceState {
  const WorkspaceState({
    this.isBootstrapping = false,
    this.isDemo = false,
    this.errorMessage,
    this.currentUserId = '',
    this.connectionState = RealtimeConnectionState.disconnected,
    this.navSection = WorkspaceNavSection.server,
    this.exploreSection = WorkspaceExploreSection.communities,
    this.profiles = const <String, YapinProfile>{},
    this.servers = const <YapinServer>[],
    this.categories = const <ChannelCategory>[],
    this.channels = const <YapinChannel>[],
    this.dmChannels = const <YapinChannel>[],
    this.membersByServer = const <String, List<String>>{},
    this.memberNicknames = const <String, Map<String, String>>{},
    this.rolesByServer = const <String, List<YapinRole>>{},
    this.memberRolesByServer = const <String, Map<String, List<String>>>{},
    this.channelOverridesByServer =
        const <String, List<YapinChannelOverride>>{},
    this.featureFlagsByKey = const <String, YapinFeatureFlag>{},
    this.presenceByUser = const <String, String>{},
    this.unreadByChannel = const <String, int>{},
    this.unreadBannerByChannel = const <String, int>{},
    this.mentionsByChannel = const <String, int>{},
    this.mutedChannelIds = const <String>{},
    this.mutedServerIds = const <String>{},
    this.serverNotificationLevels = const <String, String>{},
    this.serverQuietEveryoneIds = const <String>{},
    this.serverQuietRoleIds = const <String>{},
    this.serverMuteUntil = const <String, DateTime>{},
    this.blockedUserIds = const <String>{},
    this.friends = const <String, String>{},
    this.showingFriendsView = false,
    this.showingServerLobby = false,
    this.serverFolders = const <YapinServerFolder>[],
    this.discoverableServers = const <YapinServer>[],
    this.discoverableBots = const <YapinCommunityBot>[],
    this.isLoadingDiscover = false,
    this.isLoadingDiscoverBots = false,
    this.discoverQuery = '',
    this.emojisById = const <String, YapinEmoji>{},
    this.stickersById = const <String, YapinSticker>{},
    this.inviteCardsByCode = const <String, YapinInviteCard>{},
    this.commandsByServer = const <String, List<YapinCommand>>{},
    this.activeServerId,
    this.activeChannelId,
    this.participatedThreadIds = const <String>{},
    this.messagesByChannel = const <String, List<YapinMessage>>{},
    this.reactionsByMessage = const <String, List<YapinReaction>>{},
    this.ephemeralRepliesByMessage =
        const <String, List<YapinInteractionReply>>{},
    this.pollsByMessageId = const <String, YapinPoll>{},
    this.loadingChannels = const <String>{},
    this.loadingMembersServers = const <String>{},
    this.memberLoadErrors = const <String>{},
    this.hasMoreByChannel = const <String, bool>{},
    this.typingByChannel = const <String, Map<String, String>>{},
    this.showMembers = true,
    this.channelFilter = '',
    this.messageSearchQuery = '',
    this.noticeMessage,
  });

  final bool isBootstrapping;
  final bool isDemo;
  final String? errorMessage;
  final String currentUserId;
  final RealtimeConnectionState connectionState;
  final WorkspaceNavSection navSection;
  final WorkspaceExploreSection exploreSection;

  final Map<String, YapinProfile> profiles;
  final List<YapinServer> servers;
  final List<ChannelCategory> categories;
  final List<YapinChannel> channels;
  final List<YapinChannel> dmChannels;
  final Map<String, List<String>> membersByServer;
  final Map<String, Map<String, String>> memberNicknames;
  final Map<String, List<YapinRole>> rolesByServer;
  final Map<String, Map<String, List<String>>> memberRolesByServer;
  final Map<String, List<YapinChannelOverride>> channelOverridesByServer;
  final Map<String, YapinFeatureFlag> featureFlagsByKey;
  final Map<String, String> presenceByUser;
  final Map<String, int> unreadByChannel;
  final Map<String, int> unreadBannerByChannel;
  final Map<String, int> mentionsByChannel;
  final Set<String> mutedChannelIds;
  final Set<String> mutedServerIds;
  final Map<String, String> serverNotificationLevels;
  final Set<String> serverQuietEveryoneIds;
  final Set<String> serverQuietRoleIds;
  final Map<String, DateTime> serverMuteUntil;
  final Set<String> blockedUserIds;
  final Map<String, String> friends;
  final bool showingFriendsView;
  final bool showingServerLobby;
  final List<YapinServerFolder> serverFolders;
  final List<YapinServer> discoverableServers;
  final List<YapinCommunityBot> discoverableBots;
  final bool isLoadingDiscover;
  final bool isLoadingDiscoverBots;
  final String discoverQuery;

  List<String> get acceptedFriendIds => friends.entries
      .where((e) => e.value == 'accepted')
      .map((e) => e.key)
      .toList();

  List<String> get incomingFriendRequestIds => friends.entries
      .where((e) => e.value == 'incoming')
      .map((e) => e.key)
      .toList();

  List<String> get outgoingFriendRequestIds => friends.entries
      .where((e) => e.value == 'outgoing')
      .map((e) => e.key)
      .toList();

  int get pendingFriendRequestCount => incomingFriendRequestIds.length;

  int get maxGroupMembers => currentProfile?.isPlus == true ? 24 : 9;
  final Map<String, YapinEmoji> emojisById;
  final Map<String, YapinSticker> stickersById;
  final Map<String, YapinInviteCard> inviteCardsByCode;
  final Map<String, List<YapinCommand>> commandsByServer;

  List<YapinCommand> get activeServerCommands {
    final sid = activeServerId;
    if (sid == null) return const <YapinCommand>[];
    return commandsByServer[sid] ?? const <YapinCommand>[];
  }

  final String? activeServerId;
  final String? activeChannelId;

  final Map<String, List<YapinMessage>> messagesByChannel;
  final Set<String> participatedThreadIds;
  final Map<String, List<YapinReaction>> reactionsByMessage;
  final Map<String, List<YapinInteractionReply>> ephemeralRepliesByMessage;
  final Map<String, YapinPoll> pollsByMessageId;
  final Set<String> loadingChannels;
  final Set<String> loadingMembersServers;
  final Set<String> memberLoadErrors;
  final Map<String, bool> hasMoreByChannel;
  final Map<String, Map<String, String>> typingByChannel;

  final bool showMembers;
  final String channelFilter;
  final String messageSearchQuery;
  final String? noticeMessage;

  YapinProfile? get currentProfile => profiles[currentUserId];

  YapinServer? get activeServer {
    final sid = activeServerId;
    if (sid == null) return null;
    for (final s in servers) {
      if (s.id == sid) return s;
    }
    return null;
  }

  List<YapinChannel> get allChannels => <YapinChannel>[
    ...channels,
    ...dmChannels,
  ];

  YapinChannel? get activeChannel {
    final cid = activeChannelId;
    if (cid == null) return null;
    for (final c in channels) {
      if (c.id == cid) return c;
    }
    for (final c in dmChannels) {
      if (c.id == cid) return c;
    }
    return null;
  }

  List<YapinMessage> get activeMessages {
    final cid = activeChannelId;
    if (cid == null) return const <YapinMessage>[];
    return messagesByChannel[cid] ?? const <YapinMessage>[];
  }

  List<YapinMessage> get pinnedActiveMessages {
    return activeMessages.where((m) => m.pinnedAt != null).toList();
  }

  List<YapinMessage> get filteredActiveMessages {
    final query = messageSearchQuery.trim().toLowerCase();
    final messages = activeMessages;
    if (query.isEmpty) return messages;
    return messages.where((m) {
      if (m.content.toLowerCase().contains(query)) return true;
      final author = profiles[m.authorId]?.effectiveName.toLowerCase() ?? '';
      return author.contains(query);
    }).toList();
  }

  int get activeUnreadBannerCount {
    final cid = activeChannelId;
    if (cid == null) return 0;
    return unreadBannerByChannel[cid] ?? 0;
  }

  List<YapinRole> rolesForMember(String serverId, String userId) {
    final roles = rolesByServer[serverId];
    final assignedIds = memberRolesByServer[serverId]?[userId];
    if (roles == null ||
        roles.isEmpty ||
        assignedIds == null ||
        assignedIds.isEmpty) {
      return const <YapinRole>[];
    }
    return roles.where((r) => assignedIds.contains(r.id)).toList()
      ..sort((a, b) => b.position.compareTo(a.position));
  }

  YapinRole? primaryRoleForMember(String serverId, String userId) {
    final roles = rolesByServer[serverId];
    final assignedIds = memberRolesByServer[serverId]?[userId];
    if (roles == null ||
        roles.isEmpty ||
        assignedIds == null ||
        assignedIds.isEmpty) {
      return null;
    }
    YapinRole? best;
    for (final role in roles) {
      if (!assignedIds.contains(role.id)) continue;
      if (best == null || role.position > best.position) {
        best = role;
      }
    }
    return best;
  }

  List<String> get activeTypingUsers {
    final cid = activeChannelId;
    if (cid == null) return const <String>[];
    final map = typingByChannel[cid];
    if (map == null || map.isEmpty) return const <String>[];
    return map.values.toList();
  }

  List<YapinChannel> channelsForServer(String serverId) {
    final query = channelFilter.trim().toLowerCase();
    return channels.where((c) {
      if (c.serverId != serverId) return false;
      if (!canViewChannel(c)) return false;
      if (query.isEmpty) return true;
      return (c.name ?? '').toLowerCase().contains(query);
    }).toList()..sort((a, b) => a.position.compareTo(b.position));
  }

  List<ChannelCategory> categoriesForServer(String serverId) {
    return categories.where((c) => c.serverId == serverId).toList()
      ..sort((a, b) => a.position.compareTo(b.position));
  }

  List<YapinChannel> get filteredDmChannels {
    final query = channelFilter.trim().toLowerCase();
    final sorted = List<YapinChannel>.from(dmChannels)
      ..sort((a, b) {
        final ta = a.lastMessageAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final tb = b.lastMessageAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return tb.compareTo(ta);
      });
    if (query.isEmpty) return sorted;
    return sorted
        .where(
          (c) => c
              .resolveTitle(currentUserId, profiles)
              .toLowerCase()
              .contains(query),
        )
        .toList();
  }

  int unreadCountForServer(String serverId) {
    if (mutedServerIds.contains(serverId)) return 0;
    if (unreadByChannel.isEmpty) return 0;
    var total = 0;
    for (final c in channels) {
      if (c.serverId == serverId &&
          unreadByChannel.containsKey(c.id) &&
          !mutedChannelIds.contains(c.id) &&
          canViewChannel(c)) {
        total += unreadByChannel[c.id] ?? 0;
      }
    }
    return total;
  }

  // Every input to canViewChannel. Snapshots share immutable collections
  // across unrelated changes (messages, presence, typing and voice).
  Record get visibilityInputs => (
    currentUserId,
    servers,
    channels,
    rolesByServer,
    memberRolesByServer,
    channelOverridesByServer,
    featureFlagsByKey,
  );

  bool _canViewChannelFast(
    YapinChannel channel,
    Map<String, YapinServer> serverById,
    Map<String, List<YapinRole>> myRolesCache,
    Map<String, YapinChannel>? Function() channelById,
  ) {
    if (channel.isDm) return true;
    final sid = channel.serverId;
    if (sid == null) return true;
    final server = serverById[sid];
    if (server == null) return false;
    final myRoles = myRolesCache.putIfAbsent(
      sid,
      () => rolesForMember(sid, currentUserId),
    );
    YapinChannel? parent;
    final pid = channel.parentId;
    if (channel.isThread && pid != null && pid.isNotEmpty) {
      parent = channelById()?[pid];
    }
    return perms.canViewChannel(
      server,
      channel,
      myRoles,
      currentUserId,
      channelOverrides:
          channelOverridesByServer[sid] ?? const <YapinChannelOverride>[],
      channelOverridesEnabled: isFeatureFlagEnabled(
        'channel_perms',
        serverId: sid,
      ),
      parentChannel: parent,
    );
  }

  /// Count unread messages per server in one pass over channels.
  Map<String, int> unreadCountsByServer() {
    if (unreadByChannel.isEmpty) return const {};
    final totals = <String, int>{};
    final serverById = <String, YapinServer>{
      for (final s in servers) s.id: s,
    };
    final myRolesCache = <String, List<YapinRole>>{};
    Map<String, YapinChannel>? channelById;
    Map<String, YapinChannel>? getChannelById() =>
        channelById ??= {for (final c in channels) c.id: c};
    for (final channel in channels) {
      final sid = channel.serverId;
      if (sid == null || mutedServerIds.contains(sid)) continue;
      final count = unreadByChannel[channel.id] ?? 0;
      if (count == 0 || mutedChannelIds.contains(channel.id)) continue;
      if (_canViewChannelFast(channel, serverById, myRolesCache, getChannelById)) {
        totals[sid] = (totals[sid] ?? 0) + count;
      }
    }
    return totals;
  }

  /// Count mentions and replies for the whole rail in one pass. Ordinary
  /// unread messages and thread mentions don't contribute to these badges.
  Map<String, int> notificationCounts() {
    if (mentionsByChannel.isEmpty) return const {};
    final totals = <String, int>{};
    final serverById = <String, YapinServer>{
      for (final s in servers) s.id: s,
    };
    final myRolesCache = <String, List<YapinRole>>{};
    Map<String, YapinChannel>? channelById;
    Map<String, YapinChannel>? getChannelById() =>
        channelById ??= {for (final c in channels) c.id: c};
    for (final channel in channels) {
      final sid = channel.serverId;
      if (sid == null || channel.isThread) continue;
      final count = mentionsByChannel[channel.id] ?? 0;
      if (count != 0 &&
          _canViewChannelFast(
            channel,
            serverById,
            myRolesCache,
            getChannelById,
          )) {
        totals[sid] = (totals[sid] ?? 0) + count;
      }
    }
    return totals;
  }

  int notificationCountForServer(String serverId) =>
      notificationCounts()[serverId] ?? 0;

  YapinServer? _serverById(String serverId) {
    for (final s in servers) {
      if (s.id == serverId) return s;
    }
    return null;
  }

  YapinChannel? _parentChannelFor(YapinChannel channel) {
    final pid = channel.parentId;
    if (!channel.isThread || pid == null || pid.isEmpty) return null;
    for (final c in channels) {
      if (c.id == pid) return c;
    }
    return null;
  }

  bool isFeatureFlagEnabled(String key, {String? serverId}) {
    final flag = featureFlagsByKey[key];
    if (flag == null) return false;
    return flag.isEnabledFor(serverId: serverId, userId: currentUserId);
  }

  bool hasPermission(String serverId, String perm) {
    final server = _serverById(serverId);
    if (server == null) return false;
    return perms.hasServerPermission(
      server,
      rolesForMember(serverId, currentUserId),
      currentUserId,
      perm,
    );
  }

  bool hasChannelPermission(YapinChannel channel, String perm) {
    if (channel.isDm) return true;
    final sid = channel.serverId;
    if (sid == null) return true;
    final server = _serverById(sid);
    if (server == null) return false;
    return perms.hasChannelPermission(
      server,
      channel,
      rolesForMember(sid, currentUserId),
      currentUserId,
      perm,
      channelOverrides:
          channelOverridesByServer[sid] ?? const <YapinChannelOverride>[],
      channelOverridesEnabled: isFeatureFlagEnabled(
        'channel_perms',
        serverId: sid,
      ),
      parentChannel: _parentChannelFor(channel),
    );
  }

  bool shouldShowThread(YapinChannel thread) =>
      thread.isThread &&
      currentUserId.isNotEmpty &&
      (thread.threadCreatorId == currentUserId ||
          participatedThreadIds.contains(thread.id)) &&
      canViewChannel(thread);

  bool canViewChannel(YapinChannel channel) {
    if (channel.isDm) return true;
    final sid = channel.serverId;
    if (sid == null) return true;
    final server = _serverById(sid);
    if (server == null) return false;
    return perms.canViewChannel(
      server,
      channel,
      rolesForMember(sid, currentUserId),
      currentUserId,
      channelOverrides:
          channelOverridesByServer[sid] ?? const <YapinChannelOverride>[],
      channelOverridesEnabled: isFeatureFlagEnabled(
        'channel_perms',
        serverId: sid,
      ),
      parentChannel: _parentChannelFor(channel),
    );
  }

  bool canSendInChannel(YapinChannel channel) {
    if (!channel.isTextLike) return false;
    if (channel.isDm) return true;
    final sid = channel.serverId;
    if (sid == null) return true;
    final server = _serverById(sid);
    if (server == null) return false;
    return perms.canSendMessagesInChannel(
      server,
      channel,
      rolesForMember(sid, currentUserId),
      currentUserId,
      channelOverrides:
          channelOverridesByServer[sid] ?? const <YapinChannelOverride>[],
      channelOverridesEnabled: isFeatureFlagEnabled(
        'channel_perms',
        serverId: sid,
      ),
      rulesChannelEnabled: isFeatureFlagEnabled('rules_channel', serverId: sid),
      parentChannel: _parentChannelFor(channel),
    );
  }

  bool canCreateForumPost(YapinChannel channel) =>
      channel.isForum &&
      channel.serverId != null &&
      canSendInChannel(channel) &&
      hasChannelPermission(channel, 'send_messages') &&
      (!isFeatureFlagEnabled('forum_post_perms', serverId: channel.serverId) ||
          hasChannelPermission(channel, 'create_threads'));

  bool canCreatePollInChannel(YapinChannel channel) {
    if (!channel.isTextLike) return false;
    if (channel.isDm) return true;
    final sid = channel.serverId;
    if (sid == null) return true;
    final server = _serverById(sid);
    if (server == null) return false;
    return perms.canCreatePollInChannel(
      server,
      channel,
      rolesForMember(sid, currentUserId),
      currentUserId,
      channelOverrides:
          channelOverridesByServer[sid] ?? const <YapinChannelOverride>[],
      channelOverridesEnabled: isFeatureFlagEnabled(
        'channel_perms',
        serverId: sid,
      ),
      rulesChannelEnabled: isFeatureFlagEnabled('rules_channel', serverId: sid),
      parentChannel: _parentChannelFor(channel),
    );
  }

  bool canAttachFilesInChannel(YapinChannel channel) {
    if (!channel.isTextLike) return false;
    if (channel.isDm) return true;
    final sid = channel.serverId;
    if (sid == null) return true;
    final server = _serverById(sid);
    if (server == null) return false;
    return perms.canAttachFilesInChannel(
      server,
      channel,
      rolesForMember(sid, currentUserId),
      currentUserId,
      channelOverrides:
          channelOverridesByServer[sid] ?? const <YapinChannelOverride>[],
      channelOverridesEnabled: isFeatureFlagEnabled(
        'channel_perms',
        serverId: sid,
      ),
      rulesChannelEnabled: isFeatureFlagEnabled('rules_channel', serverId: sid),
      parentChannel: _parentChannelFor(channel),
    );
  }

  bool canSendVoiceInChannel(YapinChannel channel) {
    if (!channel.isTextLike) return false;
    if (channel.isDm) return true;
    final sid = channel.serverId;
    if (sid == null) return true;
    final server = _serverById(sid);
    if (server == null) return false;
    return perms.canSendVoiceInChannel(
      server,
      channel,
      rolesForMember(sid, currentUserId),
      currentUserId,
      channelOverrides:
          channelOverridesByServer[sid] ?? const <YapinChannelOverride>[],
      channelOverridesEnabled: isFeatureFlagEnabled(
        'channel_perms',
        serverId: sid,
      ),
      rulesChannelEnabled: isFeatureFlagEnabled('rules_channel', serverId: sid),
      parentChannel: _parentChannelFor(channel),
    );
  }

  bool canReactInChannel(YapinChannel channel) {
    if (!channel.isTextLike) return false;
    if (channel.isDm) return true;
    final sid = channel.serverId;
    if (sid == null) return true;
    final server = _serverById(sid);
    if (server == null) return false;
    return perms.canReactInChannel(
      server,
      channel,
      rolesForMember(sid, currentUserId),
      currentUserId,
      channelOverrides:
          channelOverridesByServer[sid] ?? const <YapinChannelOverride>[],
      channelOverridesEnabled: isFeatureFlagEnabled(
        'channel_perms',
        serverId: sid,
      ),
      parentChannel: _parentChannelFor(channel),
    );
  }

  bool canManageMessagesInChannel(YapinChannel channel) {
    if (channel.isDm) return true;
    return hasChannelPermission(channel, 'manage_messages');
  }

  String? channelSendRestrictionReason(YapinChannel channel) {
    if (!channel.isTextLike) {
      return 'You cannot send messages in this channel.';
    }
    if (channel.isDm) return null;
    final sid = channel.serverId;
    if (sid == null) return null;
    final server = _serverById(sid);
    if (server == null) {
      return 'You do not have permission to send messages in this channel.';
    }
    return perms.channelSendRestrictionReason(
      server,
      channel,
      rolesForMember(sid, currentUserId),
      currentUserId,
      channelOverrides:
          channelOverridesByServer[sid] ?? const <YapinChannelOverride>[],
      channelOverridesEnabled: isFeatureFlagEnabled(
        'channel_perms',
        serverId: sid,
      ),
      rulesChannelEnabled: isFeatureFlagEnabled('rules_channel', serverId: sid),
      parentChannel: _parentChannelFor(channel),
    );
  }

  bool canOpenServerSettings(String serverId) {
    final server = _serverById(serverId);
    if (server == null) return false;
    return perms.canOpenServerSettings(
      server,
      rolesForMember(serverId, currentUserId),
      currentUserId,
    );
  }

  /// Role management is limited to roles below the actor's highest manual role.
  bool canManageRole(String serverId, YapinRole role) {
    final server = _serverById(serverId);
    if (server == null ||
        role.serverId != serverId ||
        !hasPermission(serverId, 'manage_roles')) {
      return false;
    }
    if (server.ownerId == currentUserId) return true;
    return perms.topRolePosition(
          rolesForMember(serverId, currentUserId),
          manualOnly: true,
        ) >
        role.position;
  }

  bool canAssignOnboardingRole(String serverId, YapinRole role) {
    if (!canManageRole(serverId, role) ||
        !role.isManualRole ||
        role.manageServer ||
        role.manageMessages) {
      return false;
    }
    final basic = <String>{...perms.basicPerms, 'view_channel'};
    if (role.perms.entries.any(
      (entry) =>
          !basic.contains(entry.key) && entry.value.toString() != 'false',
    )) {
      return false;
    }
    const moderatorOverrides = <String>{
      'manage_messages',
      'mention_everyone',
      'manage_channels',
      'manage_roles',
      'manage_threads',
    };
    return !(channelOverridesByServer[serverId] ??
            const <YapinChannelOverride>[])
        .any(
          (override) =>
              override.roleId == role.id &&
              override.allow.any(moderatorOverrides.contains),
        );
  }

  bool outranksMember(String serverId, String targetUserId) {
    final server = _serverById(serverId);
    if (server == null) return false;
    return perms.outranksMember(
      server,
      currentUserId,
      rolesForMember(serverId, currentUserId),
      targetUserId,
      rolesForMember(serverId, targetUserId),
    );
  }

  int get unreadCountForDms {
    var total = 0;
    for (final c in dmChannels) {
      if (!mutedChannelIds.contains(c.id)) {
        total += unreadByChannel[c.id] ?? 0;
      }
    }
    return total;
  }

  List<String> get activeMemberIds {
    final active = activeChannel;
    if (navSection == WorkspaceNavSection.dms ||
        (active != null && active.isDm)) {
      return active?.memberIds ?? const <String>[];
    }
    final sid = activeServerId ?? active?.serverId;
    if (sid != null) {
      return membersByServer[sid] ?? const <String>[];
    }
    return const <String>[];
  }

  String serverNameFor(String? serverId) {
    if (serverId == null) return 'Direct Messages';
    for (final s in servers) {
      if (s.id == serverId) return s.name;
    }
    return 'Server';
  }

  WorkspaceState copyWith({
    bool? isBootstrapping,
    bool? isDemo,
    String? errorMessage,
    bool clearError = false,
    String? currentUserId,
    RealtimeConnectionState? connectionState,
    WorkspaceNavSection? navSection,
    WorkspaceExploreSection? exploreSection,
    Map<String, YapinProfile>? profiles,
    List<YapinServer>? servers,
    List<ChannelCategory>? categories,
    List<YapinChannel>? channels,
    List<YapinChannel>? dmChannels,
    Map<String, List<String>>? membersByServer,
    Map<String, Map<String, String>>? memberNicknames,
    Map<String, List<YapinRole>>? rolesByServer,
    Map<String, Map<String, List<String>>>? memberRolesByServer,
    Map<String, List<YapinChannelOverride>>? channelOverridesByServer,
    Map<String, YapinFeatureFlag>? featureFlagsByKey,
    Map<String, String>? presenceByUser,
    Map<String, int>? unreadByChannel,
    Map<String, int>? unreadBannerByChannel,
    Map<String, int>? mentionsByChannel,
    Set<String>? mutedChannelIds,
    Set<String>? mutedServerIds,
    Map<String, String>? serverNotificationLevels,
    Set<String>? serverQuietEveryoneIds,
    Set<String>? serverQuietRoleIds,
    Map<String, DateTime>? serverMuteUntil,
    Set<String>? blockedUserIds,
    Map<String, String>? friends,
    bool? showingFriendsView,
    bool? showingServerLobby,
    List<YapinServerFolder>? serverFolders,
    List<YapinServer>? discoverableServers,
    List<YapinCommunityBot>? discoverableBots,
    bool? isLoadingDiscover,
    bool? isLoadingDiscoverBots,
    String? discoverQuery,
    Map<String, YapinEmoji>? emojisById,
    Map<String, YapinSticker>? stickersById,
    Map<String, YapinInviteCard>? inviteCardsByCode,
    Map<String, List<YapinCommand>>? commandsByServer,
    Object? activeServerId = _sentinel,
    Object? activeChannelId = _sentinel,
    Map<String, List<YapinMessage>>? messagesByChannel,
    Set<String>? participatedThreadIds,
    Map<String, List<YapinReaction>>? reactionsByMessage,
    Map<String, List<YapinInteractionReply>>? ephemeralRepliesByMessage,
    Map<String, YapinPoll>? pollsByMessageId,
    Set<String>? loadingChannels,
    Set<String>? loadingMembersServers,
    Set<String>? memberLoadErrors,
    Map<String, bool>? hasMoreByChannel,
    Map<String, Map<String, String>>? typingByChannel,
    bool? showMembers,
    String? channelFilter,
    String? messageSearchQuery,
    String? noticeMessage,
    bool clearNotice = false,
  }) {
    return WorkspaceState(
      isBootstrapping: isBootstrapping ?? this.isBootstrapping,
      isDemo: isDemo ?? this.isDemo,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      currentUserId: currentUserId ?? this.currentUserId,
      connectionState: connectionState ?? this.connectionState,
      navSection: navSection ?? this.navSection,
      exploreSection: exploreSection ?? this.exploreSection,
      profiles: profiles ?? this.profiles,
      servers: servers ?? this.servers,
      categories: categories ?? this.categories,
      channels: channels ?? this.channels,
      dmChannels: dmChannels ?? this.dmChannels,
      membersByServer: membersByServer ?? this.membersByServer,
      memberNicknames: memberNicknames ?? this.memberNicknames,
      rolesByServer: rolesByServer ?? this.rolesByServer,
      memberRolesByServer: memberRolesByServer ?? this.memberRolesByServer,
      channelOverridesByServer:
          channelOverridesByServer ?? this.channelOverridesByServer,
      featureFlagsByKey: featureFlagsByKey ?? this.featureFlagsByKey,
      presenceByUser: presenceByUser ?? this.presenceByUser,
      unreadByChannel: unreadByChannel ?? this.unreadByChannel,
      unreadBannerByChannel:
          unreadBannerByChannel ?? this.unreadBannerByChannel,
      mentionsByChannel: mentionsByChannel ?? this.mentionsByChannel,
      mutedChannelIds: mutedChannelIds ?? this.mutedChannelIds,
      mutedServerIds: mutedServerIds ?? this.mutedServerIds,
      serverNotificationLevels:
          serverNotificationLevels ?? this.serverNotificationLevels,
      serverQuietEveryoneIds:
          serverQuietEveryoneIds ?? this.serverQuietEveryoneIds,
      serverQuietRoleIds: serverQuietRoleIds ?? this.serverQuietRoleIds,
      serverMuteUntil: serverMuteUntil ?? this.serverMuteUntil,
      blockedUserIds: blockedUserIds ?? this.blockedUserIds,
      friends: friends ?? this.friends,
      showingFriendsView: showingFriendsView ?? this.showingFriendsView,
      showingServerLobby: showingServerLobby ?? this.showingServerLobby,
      serverFolders: serverFolders ?? this.serverFolders,
      discoverableServers: discoverableServers ?? this.discoverableServers,
      discoverableBots: discoverableBots ?? this.discoverableBots,
      isLoadingDiscover: isLoadingDiscover ?? this.isLoadingDiscover,
      isLoadingDiscoverBots:
          isLoadingDiscoverBots ?? this.isLoadingDiscoverBots,
      discoverQuery: discoverQuery ?? this.discoverQuery,
      emojisById: emojisById ?? this.emojisById,
      stickersById: stickersById ?? this.stickersById,
      inviteCardsByCode: inviteCardsByCode ?? this.inviteCardsByCode,
      commandsByServer: commandsByServer ?? this.commandsByServer,
      activeServerId: identical(activeServerId, _sentinel)
          ? this.activeServerId
          : activeServerId as String?,
      activeChannelId: identical(activeChannelId, _sentinel)
          ? this.activeChannelId
          : activeChannelId as String?,
      messagesByChannel: messagesByChannel ?? this.messagesByChannel,
      participatedThreadIds:
          participatedThreadIds ?? this.participatedThreadIds,
      reactionsByMessage: reactionsByMessage ?? this.reactionsByMessage,
      ephemeralRepliesByMessage:
          ephemeralRepliesByMessage ?? this.ephemeralRepliesByMessage,
      pollsByMessageId: pollsByMessageId ?? this.pollsByMessageId,
      loadingChannels: loadingChannels ?? this.loadingChannels,
      loadingMembersServers:
          loadingMembersServers ?? this.loadingMembersServers,
      memberLoadErrors: memberLoadErrors ?? this.memberLoadErrors,
      hasMoreByChannel: hasMoreByChannel ?? this.hasMoreByChannel,
      typingByChannel: typingByChannel ?? this.typingByChannel,
      showMembers: showMembers ?? this.showMembers,
      channelFilter: channelFilter ?? this.channelFilter,
      messageSearchQuery: messageSearchQuery ?? this.messageSearchQuery,
      noticeMessage: clearNotice ? null : (noticeMessage ?? this.noticeMessage),
    );
  }
}

const Object _sentinel = Object();
