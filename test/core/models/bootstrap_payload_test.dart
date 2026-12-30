import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/models/bootstrap_payload.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/profile.dart';

void main() {
  group('BootstrapPayload', () {
    test('omits servers soft-deleted in Yapin bootstrap responses', () {
      final payload = BootstrapPayload.fromJson(<String, dynamic>{
        'servers': <Map<String, dynamic>>[
          <String, dynamic>{'id': 'active', 'name': 'Active'},
          <String, dynamic>{
            'id': 'deleted',
            'name': 'Deleted',
            'deleted_at': '2026-12-29T12:00:00Z',
          },
        ],
      }, currentUserId: 'u-me');

      expect(payload.servers.map((server) => server.id), <String>['active']);
    });

    test('hydrates packed Yapin bootstrap_fast / bootstrap_v5 JSON', () {
      final payload = BootstrapPayload.fromJson(<String, dynamic>{
        'profiles': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'u-me',
            'username': 'me',
            'display_name': 'Me Myself',
          },
          <String, dynamic>{
            'id': 'u-2',
            'username': 'alex',
            'display_name': 'Alex Chen',
            'badges': <String>['verified'],
          },
        ],
        'dm_channels': <Map<String, dynamic>>[
          <String, dynamic>{'id': 'dm-1', 'kind': 'dm'},
        ],
        'dm_members': <List<String>>[
          <String>['dm-1', 'u-me'],
          <String>['dm-1', 'u-2'],
        ],
        'servers': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 's-1',
            'name': 'Piko Dev',
            'owner_id': 'u-2',
            'member_count': 42,
          },
        ],
        'categories': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'cat-2',
            'server_id': 's-1',
            'name': 'Two',
            'position': 2,
          },
          <String, dynamic>{
            'id': 'cat-1',
            'server_id': 's-1',
            'name': 'One',
            'position': 1,
          },
        ],
        'channels': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'c-2',
            'server_id': 's-1',
            'kind': 'text',
            'name': 'random',
            'position': 2,
            'guidelines': 'Off-topic chats',
          },
          <String, dynamic>{
            'id': 'c-1',
            'server_id': 's-1',
            'kind': 'text',
            'name': 'general',
            'position': 0,
            'topic': 'Main discussion',
          },
        ],
        'members': <String, dynamic>{
          's-1': <List<dynamic>>[
            <dynamic>['u-me', 1700000000],
            <dynamic>['u-2', 1700000001, 'Captain Alex'],
          ],
        },
        'roles': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'r-low',
            'server_id': 's-1',
            'name': 'Mod',
            'color': '#34D399',
            'position': 5,
          },
          <String, dynamic>{
            'id': 'r-high',
            'server_id': 's-1',
            'name': 'Staff',
            'color': '#60A5FA',
            'position': 20,
          },
        ],
        'member_roles': <List<String>>[
          <String>['s-1', 'u-2', 'r-low'],
          <String>['s-1', 'u-2', 'r-high'],
        ],
        'friends': <List<String>>[
          <String>['u-me', 'u-2', 'accepted'],
          <String>['u-3', 'u-me', 'pending'],
        ],
        'blocks': <String>['u-blocked'],
        'unread': <Map<String, dynamic>>[
          <String, dynamic>{
            'channel_id': 'c-2',
            'unread': 5,
            'mentions': 2,
            'muted': false,
          },
          <String, dynamic>{
            'channel_id': 'c-1',
            'unread': 0,
            'mentions': 0,
            'muted': true,
          },
        ],
        'flags': <dynamic>[
          'api_hetzner',
          <String, dynamic>{'key': 'rt_binary', 'mode': 'everyone'},
          <String, dynamic>{'key': 'off_flag', 'mode': 'off'},
        ],
      }, currentUserId: 'u-me');

      expect(payload.profiles, hasLength(2));
      expect(payload.dmChannels.single.memberIds, <String>['u-me', 'u-2']);
      expect(payload.categories.map((c) => c.id).toList(), <String>[
        'cat-1',
        'cat-2',
      ]);
      expect(payload.channels.map((c) => c.id).toList(), <String>[
        'c-1',
        'c-2',
      ]);
      expect(payload.channels.first.topic, 'Main discussion');
      expect(payload.channels.last.topic, 'Off-topic chats');
      expect(payload.rolesByServer['s-1']?.map((r) => r.id).toList(), <String>[
        'r-high',
        'r-low',
      ]);
      expect(payload.rolesByServer['s-1']?.first.color, '#60A5FA');
      expect(payload.memberRolesByServer['s-1']?['u-2'], <String>[
        'r-low',
        'r-high',
      ]);
      expect(payload.membersByServer['s-1'], <String>['u-me', 'u-2']);
      expect(payload.memberNicknames['s-1']?['u-2'], 'Captain Alex');
      expect(payload.friends['u-2'], 'accepted');
      expect(payload.friends['u-3'], 'incoming');
      expect(payload.blockedIds, <String>{'u-blocked'});
      expect(payload.unreadByChannel['c-2'], 5);
      expect(payload.mentionsByChannel['c-2'], 2);
      expect(payload.mutedChannelIds, <String>{'c-1'});
      expect(payload.featureFlags, <String>{'api_hetzner', 'rt_binary'});
    });

    test('unpacks boot_pack columnar {c, r, k, d} tables and sorts by server_order', () {
      final payload = BootstrapPayload.fromJson(<String, dynamic>{
        'profiles': <String, dynamic>{
          'c': <String>[
            'id',
            'username',
            'display_name',
            'server_order',
            'badges',
          ],
          'r': <List<dynamic>>[
            <dynamic>[
              'u-me',
              'kari',
              'Kari',
              <String>['s-2', 's-1'],
              0,
            ],
            <dynamic>['u-2', 'alex', 'Alex', null, 1],
          ],
          'd': <String, dynamic>{
            'badges': <List<String>>[
              <String>['verified'],
              <String>['bot'],
            ],
          },
        },
        'servers': <String, dynamic>{
          'c': <String>['id', 'name', 'owner_id'],
          'r': <List<dynamic>>[
            <dynamic>['s-1', 'Alpha', 'u-me'],
            <dynamic>['s-3', 'Gamma', 'u-2'],
            <dynamic>['s-2', 'Beta', 'u-2'],
          ],
        },
        'categories': <String, dynamic>{
          'c': <String>['id', 'name', 'position'],
          'k': <String, dynamic>{'server_id': 's-1'},
          'r': <List<dynamic>>[
            <dynamic>['cat-1', 'Main', 0],
          ],
        },
        'channels': <String, dynamic>{
          'c': <String>['id', 'name', 'position'],
          'k': <String, dynamic>{'server_id': 's-1', 'kind': 'text'},
          'r': <List<dynamic>>[
            <dynamic>['c-1', 'general', 0],
          ],
        },
        'dm_channels': <String, dynamic>{
          'c': <String>['id', 'kind'],
          'r': <List<dynamic>>[
            <dynamic>['dm-1', 'dm'],
          ],
        },
        'dm_members': <List<String>>[
          <String>['dm-1', 'u-me'],
          <String>['dm-1', 'u-2'],
        ],
        'roles': <String, dynamic>{
          'c': <String>['id', 'name', 'color', 'position'],
          'k': <String, dynamic>{'server_id': 's-1'},
          'r': <List<dynamic>>[
            <dynamic>['r-1', 'Staff', '#60A5FA', 10],
          ],
        },
        'unread': <String, dynamic>{
          'c': <String>['channel_id', 'unread', 'muted', 'mentions'],
          'r': <List<dynamic>>[
            <dynamic>['c-1', 4, false, 1],
          ],
        },
        'flags': <String, dynamic>{
          'c': <String>['key', 'mode'],
          'r': <List<dynamic>>[
            <dynamic>['boot_pack', 'everyone'],
            <dynamic>['disabled_flag', 'off'],
          ],
        },
      }, currentUserId: 'u-me');

      expect(payload.profiles['u-me']?.badges, <String>['verified']);
      expect(payload.profiles['u-2']?.badges, <String>['bot']);
      // Mutating one row's cloned dictionary list should not corrupt others
      expect(payload.servers.map((s) => s.id).toList(), <String>[
        's-2',
        's-1',
        's-3',
      ]);
      expect(payload.categories.single.serverId, 's-1');
      expect(payload.channels.single.kind, 'text');
      expect(payload.dmChannels.single.id, 'dm-1');
      expect(payload.rolesByServer['s-1']?.single.name, 'Staff');
      expect(payload.unreadByChannel['c-1'], 4);
      expect(payload.mentionsByChannel['c-1'], 1);
      expect(payload.featureFlags, <String>{'boot_pack'});
    });

    test('parses channel_roles, post_roles, map member_roles, server flags, and string roles.auto', () {
      final payload = BootstrapPayload.fromJson(<String, dynamic>{
        'servers': <Map<String, dynamic>>[
          <String, dynamic>{'id': 's-1', 'name': 'One', 'owner_id': 'u-2'},
          <String, dynamic>{'id': 's-2', 'name': 'Two', 'owner_id': 'u-2'},
        ],
        'channels': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'c-ann',
            'server_id': 's-1',
            'kind': 'text',
            'name': 'announcements',
            'read_only': true,
          },
          <String, dynamic>{
            'id': 'c-priv',
            'server_id': 's-1',
            'kind': 'text',
            'name': 'staff',
            'private': true,
          },
        ],
        'channel_roles': <List<String>>[
          <String>['c-priv', 'r-staff'],
          <String>['c-priv', 'r-staff'],
        ],
        'post_roles': <Map<String, String>>[
          <String, String>{'channel_id': 'c-ann', 'role_id': 'r-ann'},
          <String, String>{'channel_id': 'c-ann', 'role_id': 'r-ann'},
        ],
        'roles': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'r-staff',
            'server_id': 's-1',
            'name': 'Staff',
            'auto': 'none',
            'position': 10,
          },
          <String, dynamic>{
            'id': 'r-boost',
            'server_id': 's-1',
            'name': 'Booster',
            'auto': 'booster',
            'position': 50,
          },
        ],
        'member_roles': <Map<String, String>>[
          <String, String>{
            'server_id': 's-1',
            'user_id': 'u-me',
            'role_id': 'r-staff',
          },
          <String, String>{
            'server_id': 's-1',
            'user_id': 'u-me',
            'role_id': 'r-staff',
          },
        ],
        'flags': <Map<String, dynamic>>[
          <String, dynamic>{
            'key': 'channel_perms',
            'mode': 'servers',
            'servers': <String>['s-1'],
          },
          <String, dynamic>{
            'key': 'rules_channel',
            'mode': 'allowlist',
            'users': <String>['u-me'],
          },
        ],
      }, currentUserId: 'u-me');

      expect(payload.channels.first.postRoles, <String>['r-ann']);
      expect(payload.channels.last.allowedRoles, <String>['r-staff']);
      expect(payload.memberRolesByServer['s-1']?['u-me'], <String>['r-staff']);
      final staff = payload.rolesByServer['s-1']!.firstWhere(
        (r) => r.id == 'r-staff',
      );
      final booster = payload.rolesByServer['s-1']!.firstWhere(
        (r) => r.id == 'r-boost',
      );
      expect(staff.auto, isFalse);
      expect(staff.autoMode, 'none');
      expect(staff.isManualRole, isTrue);
      expect(booster.auto, isTrue);
      expect(booster.autoMode, 'booster');
      expect(booster.isManualRole, isFalse);
      expect(booster.toJson()['auto'], 'booster');
      expect(
        payload.featureFlagsByKey['channel_perms']?.isEnabledFor(
          serverId: 's-1',
        ),
        isTrue,
      );
      expect(
        payload.featureFlagsByKey['channel_perms']?.isEnabledFor(
          serverId: 's-2',
        ),
        isFalse,
      );
      expect(
        payload.featureFlagsByKey['rules_channel']?.isEnabledFor(
          userId: 'u-me',
        ),
        isTrue,
      );
      expect(payload.featureFlags, isNot(contains('channel_perms')));
    });
  });

  group('ChannelMessagesPage', () {
    test(
      'parses and chronologically sorts messages with profiles and reactions',
      () {
        final page = ChannelMessagesPage.fromJson(<String, dynamic>{
          'messages': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'm-2',
              'channel_id': 'c-1',
              'author_id': 'u-2',
              'content': 'second',
              'created_at': '2026-12-29T10:01:00Z',
            },
            <String, dynamic>{
              'id': 'm-1',
              'channel_id': 'c-1',
              'author_id': 'u-1',
              'content': 'first',
              'created_at': '2026-12-29T10:00:00Z',
            },
          ],
          'profiles': <Map<String, dynamic>>[
            <String, dynamic>{'id': 'u-1', 'username': 'alice'},
          ],
          'reactions': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'rx-1',
              'message_id': 'm-1',
              'user_id': 'u-2',
              'emoji': '👍',
            },
          ],
        });

        expect(page.messages.map((m) => m.id).toList(), <String>['m-1', 'm-2']);
        expect(page.profiles.single.username, 'alice');
        expect(page.reactions.single.emoji, '👍');
      },
    );
  });

  group('YapinChannel.resolveTitle', () {
    const profiles = <String, YapinProfile>{
      'u-me': YapinProfile(id: 'u-me', username: 'me'),
      'u-a': YapinProfile(id: 'u-a', username: 'alice', displayName: 'Alice'),
      'u-b': YapinProfile(id: 'u-b', username: 'bob'),
    };

    test(
      'resolves 1:1 DM, group DM, saved notes, and server channel names',
      () {
        const dm = YapinChannel(
          id: '1',
          kind: 'dm',
          memberIds: <String>['u-me', 'u-a'],
        );
        const group = YapinChannel(
          id: '2',
          kind: 'group',
          memberIds: <String>['u-me', 'u-a', 'u-b'],
        );
        const self = YapinChannel(
          id: '3',
          kind: 'dm',
          memberIds: <String>['u-me'],
        );
        const named = YapinChannel(
          id: '4',
          kind: 'text',
          serverId: 's1',
          name: 'announcements',
        );

        expect(dm.resolveTitle('u-me', profiles), 'Alice');
        expect(group.resolveTitle('u-me', profiles), 'Alice, bob');
        expect(self.resolveTitle('u-me', profiles), 'Saved Notes');
        expect(named.resolveTitle('u-me', profiles), 'announcements');
      },
    );
  });
}
