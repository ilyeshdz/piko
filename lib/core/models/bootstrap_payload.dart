import 'channel.dart';
import 'message.dart';
import 'profile.dart';
import 'server.dart';

/// Parsed output of Yapin's `bootstrap_v5` / `bootstrap_lazy` / `bootstrap`
/// RPCs.
class BootstrapPayload {
  const BootstrapPayload({
    required this.profiles,
    required this.servers,
    required this.categories,
    required this.channels,
    required this.dmChannels,
    required this.membersByServer,
    required this.memberNicknames,
    required this.rolesByServer,
    this.memberRolesByServer =
        const <String, Map<String, List<String>>>{},
    required this.friends,
    required this.blockedIds,
    required this.unreadByChannel,
    required this.mentionsByChannel,
    required this.mutedChannelIds,
    required this.featureFlags,
  });

  final Map<String, YapinProfile> profiles;
  final List<YapinServer> servers;
  final List<ChannelCategory> categories;
  final List<YapinChannel> channels;
  final List<YapinChannel> dmChannels;
  final Map<String, List<String>> membersByServer;
  final Map<String, Map<String, String>> memberNicknames;
  final Map<String, List<YapinRole>> rolesByServer;
  final Map<String, Map<String, List<String>>> memberRolesByServer;
  final Map<String, String> friends;
  final Set<String> blockedIds;
  final Map<String, int> unreadByChannel;
  final Map<String, int> mentionsByChannel;
  final Set<String> mutedChannelIds;
  final Set<String> featureFlags;

  factory BootstrapPayload.fromJson(
    Map<String, dynamic> json, {
    required String currentUserId,
  }) {
    final profiles = <String, YapinProfile>{};
    for (final raw in _listOfMaps(json['profiles'])) {
      final profile = YapinProfile.fromJson(raw);
      if (profile.id.isNotEmpty) {
        profiles[profile.id] = profile;
      }
    }

    final dmMembersByChannel = <String, List<String>>{};
    final rawDmMembers = json['dm_members'];
    if (rawDmMembers is List) {
      for (final entry in rawDmMembers) {
        if (entry is List && entry.length >= 2) {
          final cid = entry[0]?.toString() ?? '';
          final uid = entry[1]?.toString() ?? '';
          if (cid.isNotEmpty && uid.isNotEmpty) {
            dmMembersByChannel.putIfAbsent(cid, () => <String>[]).add(uid);
          }
        }
      }
    }

    final dmChannels = _listOfMaps(json['dm_channels']).map((raw) {
      final id = (raw['id'] ?? '').toString();
      return YapinChannel.fromJson(
        raw,
        memberIds: dmMembersByChannel[id] ?? const <String>[],
      );
    }).toList();

    final servers = _listOfMaps(json['servers'])
        .map(YapinServer.fromJson)
        .toList();

    final categories = _listOfMaps(json['categories'])
        .map(ChannelCategory.fromJson)
        .toList()
      ..sort((a, b) => a.position.compareTo(b.position));

    final channels = _listOfMaps(json['channels'])
        .map(YapinChannel.fromJson)
        .toList()
      ..sort((a, b) => a.position.compareTo(b.position));

    final membersByServer = <String, List<String>>{};
    final memberNicknames = <String, Map<String, String>>{};
    final rawMembers = json['members'];
    if (rawMembers is Map) {
      rawMembers.forEach((key, value) {
        final sid = key.toString();
        final list = <String>[];
        final nicks = <String, String>{};
        if (value is List) {
          for (final entry in value) {
            if (entry is List && entry.isNotEmpty) {
              final uid = entry[0]?.toString() ?? '';
              if (uid.isNotEmpty) {
                list.add(uid);
                if (entry.length >= 3 && entry[2] is String) {
                  nicks[uid] = entry[2] as String;
                }
              }
            }
          }
        }
        membersByServer[sid] = list;
        if (nicks.isNotEmpty) {
          memberNicknames[sid] = nicks;
        }
      });
    }

    final rolesByServer = <String, List<YapinRole>>{};
    for (final rawRole in _listOfMaps(json['roles'])) {
      final role = YapinRole.fromJson(rawRole);
      if (role.id.isNotEmpty && role.serverId.isNotEmpty) {
        rolesByServer
            .putIfAbsent(role.serverId, () => <YapinRole>[])
            .add(role);
      }
    }
    for (final list in rolesByServer.values) {
      list.sort((a, b) => b.position.compareTo(a.position));
    }

    final memberRolesByServer = <String, Map<String, List<String>>>{};
    final rawMemberRoles = json['member_roles'];
    if (rawMemberRoles is List) {
      for (final entry in rawMemberRoles) {
        if (entry is List && entry.length >= 3) {
          final sid = entry[0]?.toString() ?? '';
          final uid = entry[1]?.toString() ?? '';
          final rid = entry[2]?.toString() ?? '';
          if (sid.isNotEmpty && uid.isNotEmpty && rid.isNotEmpty) {
            memberRolesByServer
                .putIfAbsent(sid, () => <String, List<String>>{})
                .putIfAbsent(uid, () => <String>[])
                .add(rid);
          }
        }
      }
    }

    final friends = <String, String>{};
    final rawFriends = json['friends'];
    if (rawFriends is List) {
      for (final entry in rawFriends) {
        if (entry is List && entry.length >= 3) {
          final a = entry[0]?.toString() ?? '';
          final b = entry[1]?.toString() ?? '';
          final status = entry[2]?.toString() ?? '';
          final other = a == currentUserId ? b : a;
          if (other.isNotEmpty) {
            friends[other] = status == 'accepted'
                ? 'accepted'
                : (a == currentUserId ? 'outgoing' : 'incoming');
          }
        }
      }
    }

    final blockedIds = <String>{};
    if (json['blocks'] is List) {
      blockedIds.addAll((json['blocks'] as List).whereType<String>());
    }

    final unreadByChannel = <String, int>{};
    final mentionsByChannel = <String, int>{};
    final mutedChannelIds = <String>{};
    for (final row in _listOfMaps(json['unread'])) {
      final cid = row['channel_id']?.toString() ?? '';
      if (cid.isEmpty) continue;
      final unread = row['unread'] is num ? (row['unread'] as num).toInt() : 0;
      final mentions =
          row['mentions'] is num ? (row['mentions'] as num).toInt() : 0;
      if (unread > 0) unreadByChannel[cid] = unread;
      if (mentions > 0) mentionsByChannel[cid] = mentions;
      if (row['muted'] == true) mutedChannelIds.add(cid);
    }

    final featureFlags = <String>{};
    final rawFlags = json['flags'];
    if (rawFlags is List) {
      for (final item in rawFlags) {
        if (item is String) {
          featureFlags.add(item);
        } else if (item is Map && item['key'] is String) {
          final mode = item['mode']?.toString();
          if (mode == null || mode == 'everyone' || item['enabled'] == true) {
            featureFlags.add(item['key'] as String);
          }
        }
      }
    }

    return BootstrapPayload(
      profiles: profiles,
      servers: servers,
      categories: categories,
      channels: channels,
      dmChannels: dmChannels,
      membersByServer: membersByServer,
      memberNicknames: memberNicknames,
      rolesByServer: rolesByServer,
      memberRolesByServer: memberRolesByServer,
      friends: friends,
      blockedIds: blockedIds,
      unreadByChannel: unreadByChannel,
      mentionsByChannel: mentionsByChannel,
      mutedChannelIds: mutedChannelIds,
      featureFlags: featureFlags,
    );
  }

  static List<Map<String, dynamic>> _listOfMaps(dynamic raw) {
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }
}

/// Parsed page returned by Yapin's `channel_messages` RPC.
class ChannelMessagesPage {
  const ChannelMessagesPage({
    required this.messages,
    required this.profiles,
    required this.reactions,
  });

  final List<YapinMessage> messages;
  final List<YapinProfile> profiles;
  final List<YapinReaction> reactions;

  factory ChannelMessagesPage.fromJson(Map<String, dynamic> json) {
    final messages = (json['messages'] is List
            ? (json['messages'] as List)
                .whereType<Map>()
                .map((m) => YapinMessage.fromJson(Map<String, dynamic>.from(m)))
                .toList()
            : <YapinMessage>[])
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    final profiles = json['profiles'] is List
        ? (json['profiles'] as List)
            .whereType<Map>()
            .map((p) => YapinProfile.fromJson(Map<String, dynamic>.from(p)))
            .toList()
        : <YapinProfile>[];

    final reactions = json['reactions'] is List
        ? (json['reactions'] as List)
            .whereType<Map>()
            .map((r) => YapinReaction.fromJson(Map<String, dynamic>.from(r)))
            .toList()
        : <YapinReaction>[];

    return ChannelMessagesPage(
      messages: messages,
      profiles: profiles,
      reactions: reactions,
    );
  }
}
