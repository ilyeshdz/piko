import '../../core/models/channel.dart';
import '../../core/models/message.dart';
import '../../core/models/profile.dart';
import '../../core/models/server.dart';
import '../../core/realtime/realtime_models.dart';

/// Immutable snapshot of the active Piko desktop workspace.
class WorkspaceState {
  const WorkspaceState({
    this.isBootstrapping = false,
    this.isDemo = false,
    this.errorMessage,
    this.currentUserId = '',
    this.connectionState = RealtimeConnectionState.disconnected,
    this.profiles = const <String, YapinProfile>{},
    this.servers = const <YapinServer>[],
    this.categories = const <ChannelCategory>[],
    this.channels = const <YapinChannel>[],
    this.dmChannels = const <YapinChannel>[],
    this.membersByServer = const <String, List<String>>{},
    this.memberNicknames = const <String, Map<String, String>>{},
    this.rolesByServer = const <String, List<YapinRole>>{},
    this.memberRolesByServer =
        const <String, Map<String, List<String>>>{},
    this.presenceByUser = const <String, String>{},
    this.unreadByChannel = const <String, int>{},
    this.unreadBannerByChannel = const <String, int>{},
    this.mentionsByChannel = const <String, int>{},
    this.mutedChannelIds = const <String>{},
    this.activeServerId,
    this.activeChannelId,
    this.messagesByChannel = const <String, List<YapinMessage>>{},
    this.reactionsByMessage = const <String, List<YapinReaction>>{},
    this.loadingChannels = const <String>{},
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

  final Map<String, YapinProfile> profiles;
  final List<YapinServer> servers;
  final List<ChannelCategory> categories;
  final List<YapinChannel> channels;
  final List<YapinChannel> dmChannels;
  final Map<String, List<String>> membersByServer;
  final Map<String, Map<String, String>> memberNicknames;
  final Map<String, List<YapinRole>> rolesByServer;
  final Map<String, Map<String, List<String>>> memberRolesByServer;
  final Map<String, String> presenceByUser;
  final Map<String, int> unreadByChannel;
  final Map<String, int> unreadBannerByChannel;
  final Map<String, int> mentionsByChannel;
  final Set<String> mutedChannelIds;

  /// `null` means Home / Direct Messages view.
  final String? activeServerId;
  final String? activeChannelId;

  final Map<String, List<YapinMessage>> messagesByChannel;
  final Map<String, List<YapinReaction>> reactionsByMessage;
  final Set<String> loadingChannels;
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
      if (assignedIds.contains(role.id)) {
        if (best == null || role.position > best.position) {
          best = role;
        }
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
      if (query.isEmpty) return true;
      return (c.name ?? '').toLowerCase().contains(query);
    }).toList()
      ..sort((a, b) => a.position.compareTo(b.position));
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
        .where((c) => c
            .resolveTitle(currentUserId, profiles)
            .toLowerCase()
            .contains(query))
        .toList();
  }

  int unreadCountForServer(String serverId) {
    var total = 0;
    for (final c in channels) {
      if (c.serverId == serverId && !mutedChannelIds.contains(c.id)) {
        total += unreadByChannel[c.id] ?? 0;
      }
    }
    return total;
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
    final sid = activeServerId;
    if (sid != null) {
      return membersByServer[sid] ?? const <String>[];
    }
    final active = activeChannel;
    if (active != null && active.isDm) {
      return active.memberIds;
    }
    return const <String>[];
  }

  WorkspaceState copyWith({
    bool? isBootstrapping,
    bool? isDemo,
    String? errorMessage,
    bool clearError = false,
    String? currentUserId,
    RealtimeConnectionState? connectionState,
    Map<String, YapinProfile>? profiles,
    List<YapinServer>? servers,
    List<ChannelCategory>? categories,
    List<YapinChannel>? channels,
    List<YapinChannel>? dmChannels,
    Map<String, List<String>>? membersByServer,
    Map<String, Map<String, String>>? memberNicknames,
    Map<String, List<YapinRole>>? rolesByServer,
    Map<String, Map<String, List<String>>>? memberRolesByServer,
    Map<String, String>? presenceByUser,
    Map<String, int>? unreadByChannel,
    Map<String, int>? unreadBannerByChannel,
    Map<String, int>? mentionsByChannel,
    Set<String>? mutedChannelIds,
    Object? activeServerId = _sentinel,
    Object? activeChannelId = _sentinel,
    Map<String, List<YapinMessage>>? messagesByChannel,
    Map<String, List<YapinReaction>>? reactionsByMessage,
    Set<String>? loadingChannels,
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
      profiles: profiles ?? this.profiles,
      servers: servers ?? this.servers,
      categories: categories ?? this.categories,
      channels: channels ?? this.channels,
      dmChannels: dmChannels ?? this.dmChannels,
      membersByServer: membersByServer ?? this.membersByServer,
      memberNicknames: memberNicknames ?? this.memberNicknames,
      rolesByServer: rolesByServer ?? this.rolesByServer,
      memberRolesByServer: memberRolesByServer ?? this.memberRolesByServer,
      presenceByUser: presenceByUser ?? this.presenceByUser,
      unreadByChannel: unreadByChannel ?? this.unreadByChannel,
      unreadBannerByChannel:
          unreadBannerByChannel ?? this.unreadBannerByChannel,
      mentionsByChannel: mentionsByChannel ?? this.mentionsByChannel,
      mutedChannelIds: mutedChannelIds ?? this.mutedChannelIds,
      activeServerId: identical(activeServerId, _sentinel)
          ? this.activeServerId
          : activeServerId as String?,
      activeChannelId: identical(activeChannelId, _sentinel)
          ? this.activeChannelId
          : activeChannelId as String?,
      messagesByChannel: messagesByChannel ?? this.messagesByChannel,
      reactionsByMessage: reactionsByMessage ?? this.reactionsByMessage,
      loadingChannels: loadingChannels ?? this.loadingChannels,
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
