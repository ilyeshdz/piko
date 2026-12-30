import 'channel.dart';
import 'emoji.dart';
import 'message.dart';
import 'profile.dart';
import 'server.dart';

/// Feature flag entry parsed from Yapin's `flags` bootstrap payload.
class YapinFeatureFlag {
  const YapinFeatureFlag({
    required this.key,
    this.mode,
    this.enabled = false,
    this.serverIds = const <String>{},
    this.userIds = const <String>{},
  });

  final String key;
  final String? mode;
  final bool enabled;
  final Set<String> serverIds;
  final Set<String> userIds;

  bool isEnabledFor({String? serverId, String? userId}) {
    if (enabled) return true;
    final normalized = mode?.trim().toLowerCase();
    if (normalized == null || normalized.isEmpty) return false;
    if (normalized == 'everyone' || normalized == 'on' || normalized == 'all') {
      return true;
    }
    if (normalized == 'off' ||
        normalized == 'none' ||
        normalized == 'disabled') {
      return false;
    }
    if (serverId != null && serverIds.contains(serverId)) return true;
    if (userId != null && userIds.contains(userId)) return true;
    return false;
  }

  factory YapinFeatureFlag.fromJson(Map<String, dynamic> json) {
    Set<String> parseIdSet(dynamic raw) {
      if (raw is! List) return const <String>{};
      return raw
          .map((e) => e?.toString() ?? '')
          .where((e) => e.isNotEmpty)
          .toSet();
    }

    final mode = json['mode']?.toString();
    final serverIds = parseIdSet(json['servers']);
    final userIds = parseIdSet(json['users']);
    final hasTargets = serverIds.isNotEmpty || userIds.isNotEmpty;
    final enabled = json['enabled'] == true || (mode == null && !hasTargets);
    return YapinFeatureFlag(
      key: (json['key'] ?? '').toString(),
      mode: mode,
      enabled: enabled,
      serverIds: serverIds,
      userIds: userIds,
    );
  }
}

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
    this.memberRolesByServer = const <String, Map<String, List<String>>>{},
    required this.friends,
    required this.blockedIds,
    required this.unreadByChannel,
    required this.mentionsByChannel,
    required this.mutedChannelIds,
    this.mutedServerIds = const <String>{},
    this.emojis = const <YapinEmoji>[],
    required this.featureFlags,
    this.featureFlagsByKey = const <String, YapinFeatureFlag>{},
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
  final Set<String> mutedServerIds;
  final List<YapinEmoji> emojis;
  final Set<String> featureFlags;
  final Map<String, YapinFeatureFlag> featureFlagsByKey;

  factory BootstrapPayload.fromJson(
    Map<String, dynamic> json, {
    required String currentUserId,
  }) {
    final profiles = <String, YapinProfile>{};
    for (final raw in unpackTable(json['profiles'])) {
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

    final dmChannels = unpackTable(json['dm_channels']).map((raw) {
      final id = (raw['id'] ?? '').toString();
      return YapinChannel.fromJson(
        raw,
        memberIds: dmMembersByChannel[id] ?? const <String>[],
      );
    }).toList();

    final servers = unpackTable(json['servers'])
        .map(YapinServer.fromJson)
        // Yapin includes soft-deleted servers in bootstrap so its web client
        // can show the restore screen. They should not remain in Piko's rail.
        .where((server) => server.deletedAt == null)
        .toList();
    final serverOrder =
        profiles[currentUserId]?.serverOrder ?? const <String>[];
    if (serverOrder.isNotEmpty) {
      final orderIndex = <String, int>{
        for (var i = 0; i < serverOrder.length; i++) serverOrder[i]: i,
      };
      final originalIndex = <String, int>{
        for (var i = 0; i < servers.length; i++) servers[i].id: i,
      };
      servers.sort((a, b) {
        final ai = orderIndex[a.id];
        final bi = orderIndex[b.id];
        if (ai != null && bi != null) return ai.compareTo(bi);
        if (ai != null) return -1;
        if (bi != null) return 1;
        return (originalIndex[a.id] ?? 0).compareTo(originalIndex[b.id] ?? 0);
      });
    }

    final categories =
        unpackTable(json['categories']).map(ChannelCategory.fromJson).toList()
          ..sort((a, b) => a.position.compareTo(b.position));

    final allowedRolesByChannel = _parseChannelRoleMap(json['channel_roles']);
    final postRolesByChannel = _parseChannelRoleMap(
      json['post_roles'] ?? json['channel_post_roles'],
    );
    final channels = unpackTable(json['channels']).map((raw) {
      final id = (raw['id'] ?? '').toString();
      return YapinChannel.fromJson(
        raw,
        allowedRoles: allowedRolesByChannel[id],
        postRoles: postRolesByChannel[id],
      );
    }).toList()..sort((a, b) => a.position.compareTo(b.position));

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
    for (final rawRole in unpackTable(json['roles'])) {
      final role = YapinRole.fromJson(rawRole);
      if (role.id.isNotEmpty && role.serverId.isNotEmpty) {
        rolesByServer.putIfAbsent(role.serverId, () => <YapinRole>[]).add(role);
      }
    }
    for (final list in rolesByServer.values) {
      list.sort((a, b) => b.position.compareTo(a.position));
    }

    final memberRolesByServer = <String, Map<String, List<String>>>{};
    void addMemberRole(String sid, String uid, String rid) {
      if (sid.isEmpty || uid.isEmpty || rid.isEmpty) return;
      final list = memberRolesByServer
          .putIfAbsent(sid, () => <String, List<String>>{})
          .putIfAbsent(uid, () => <String>[]);
      if (!list.contains(rid)) list.add(rid);
    }

    final rawMemberRoles = json['member_roles'];
    if (rawMemberRoles is List) {
      for (final entry in rawMemberRoles) {
        if (entry is List && entry.length >= 3) {
          addMemberRole(
            entry[0]?.toString() ?? '',
            entry[1]?.toString() ?? '',
            entry[2]?.toString() ?? '',
          );
        } else if (entry is Map) {
          addMemberRole(
            entry['server_id']?.toString() ?? '',
            entry['user_id']?.toString() ?? '',
            entry['role_id']?.toString() ?? '',
          );
        }
      }
    } else if (rawMemberRoles is Map) {
      for (final row in unpackTable(rawMemberRoles)) {
        addMemberRole(
          row['server_id']?.toString() ?? '',
          row['user_id']?.toString() ?? '',
          row['role_id']?.toString() ?? '',
        );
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
    for (final row in unpackTable(json['unread'])) {
      final cid = row['channel_id']?.toString() ?? '';
      if (cid.isEmpty) continue;
      final unread = row['unread'] is num ? (row['unread'] as num).toInt() : 0;
      final mentions = row['mentions'] is num
          ? (row['mentions'] as num).toInt()
          : 0;
      if (unread > 0) unreadByChannel[cid] = unread;
      if (mentions > 0) mentionsByChannel[cid] = mentions;
      if (row['muted'] == true) mutedChannelIds.add(cid);
    }

    final mutedServerIds = <String>{};
    if (json['server_mutes'] is List) {
      mutedServerIds.addAll((json['server_mutes'] as List).whereType<String>());
    }

    final emojis = unpackTable(json['emojis'])
        .map(YapinEmoji.fromJson)
        .where((e) => e.id.isNotEmpty)
        .toList();

    final featureFlags = <String>{};
    final featureFlagsByKey = <String, YapinFeatureFlag>{};
    void registerFlag(YapinFeatureFlag flag) {
      if (flag.key.isEmpty) return;
      featureFlagsByKey[flag.key] = flag;
      if (flag.isEnabledFor()) {
        featureFlags.add(flag.key);
      }
    }

    final rawFlags = json['flags'];
    if (rawFlags is Map) {
      for (final row in unpackTable(rawFlags)) {
        registerFlag(YapinFeatureFlag.fromJson(row));
      }
    } else if (rawFlags is List) {
      for (final item in rawFlags) {
        if (item is String && item.isNotEmpty) {
          registerFlag(
            YapinFeatureFlag(key: item, mode: 'everyone', enabled: true),
          );
        } else if (item is Map) {
          registerFlag(
            YapinFeatureFlag.fromJson(Map<String, dynamic>.from(item)),
          );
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
      mutedServerIds: mutedServerIds,
      emojis: emojis,
      featureFlags: featureFlags,
      featureFlagsByKey: featureFlagsByKey,
    );
  }

  static Map<String, List<String>> _parseChannelRoleMap(dynamic raw) {
    final result = <String, List<String>>{};
    void addPair(String cid, String rid) {
      if (cid.isEmpty || rid.isEmpty) return;
      final list = result.putIfAbsent(cid, () => <String>[]);
      if (!list.contains(rid)) list.add(rid);
    }

    if (raw is List) {
      for (final entry in raw) {
        if (entry is List && entry.length >= 2) {
          addPair(entry[0]?.toString() ?? '', entry[1]?.toString() ?? '');
        } else if (entry is Map) {
          addPair(
            entry['channel_id']?.toString() ?? '',
            entry['role_id']?.toString() ?? '',
          );
        }
      }
    } else if (raw is Map) {
      if (raw['c'] is List && raw['r'] is List) {
        for (final row in unpackTable(raw)) {
          addPair(
            row['channel_id']?.toString() ?? '',
            row['role_id']?.toString() ?? '',
          );
        }
      } else {
        raw.forEach((key, value) {
          final cid = key.toString();
          if (value is List) {
            for (final rid in value) {
              addPair(cid, rid?.toString() ?? '');
            }
          }
        });
      }
    }
    return result;
  }

  /// Unpacks Yapin's `boot_pack` columnar table format `{c, r, k, d}` as well
  /// as plain JSON row lists into `List<Map<String, dynamic>>`.
  static List<Map<String, dynamic>> unpackTable(dynamic raw) {
    if (raw == null) return const <Map<String, dynamic>>[];
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    if (raw is Map && raw['c'] is List && raw['r'] is List) {
      final cols = (raw['c'] as List).map((e) => e.toString()).toList();
      final rows = raw['r'] as List;
      final consts = raw['k'] is Map
          ? Map<String, dynamic>.from(raw['k'] as Map)
          : null;
      final dict = raw['d'] is Map
          ? Map<String, dynamic>.from(raw['d'] as Map)
          : null;

      final result = <Map<String, dynamic>>[];
      for (final row in rows) {
        final record = <String, dynamic>{};
        for (var i = 0; i < cols.length; i++) {
          final col = cols[i];
          final rawVal = (row is List && i < row.length) ? row[i] : null;
          final colDict = dict != null && dict[col] is List
              ? dict[col] as List
              : null;
          if (colDict != null &&
              rawVal is int &&
              rawVal >= 0 &&
              rawVal < colDict.length) {
            record[col] = _deepClone(colDict[rawVal]);
          } else {
            record[col] = _deepClone(rawVal);
          }
        }
        if (consts != null) {
          consts.forEach((key, value) {
            record[key] = _deepClone(value);
          });
        }
        result.add(record);
      }
      return result;
    }
    return const <Map<String, dynamic>>[];
  }

  static dynamic _deepClone(dynamic value) {
    if (value is Map) {
      return value.map<String, dynamic>(
        (k, v) => MapEntry(k.toString(), _deepClone(v)),
      );
    }
    if (value is List) {
      return value.map(_deepClone).toList();
    }
    return value;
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
    final messages =
        BootstrapPayload.unpackTable(json['messages'])
            .map(YapinMessage.fromJson)
            .toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    final profiles = BootstrapPayload.unpackTable(json['profiles'])
        .map(YapinProfile.fromJson)
        .toList();

    final reactions = BootstrapPayload.unpackTable(json['reactions'])
        .map(YapinReaction.fromJson)
        .toList();

    return ChannelMessagesPage(
      messages: messages,
      profiles: profiles,
      reactions: reactions,
    );
  }
}
