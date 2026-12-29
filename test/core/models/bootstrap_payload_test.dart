import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/models/bootstrap_payload.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/profile.dart';

void main() {
  group('BootstrapPayload', () {
    test('hydrates packed Yapin bootstrap_fast / bootstrap_v5 JSON', () {
      final payload = BootstrapPayload.fromJson(
        <String, dynamic>{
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
            <String, dynamic>{'id': 'cat-2', 'server_id': 's-1', 'name': 'Two', 'position': 2},
            <String, dynamic>{'id': 'cat-1', 'server_id': 's-1', 'name': 'One', 'position': 1},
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
            <String, dynamic>{'id': 'r-low', 'server_id': 's-1', 'name': 'Mod', 'color': '#34D399', 'position': 5},
            <String, dynamic>{'id': 'r-high', 'server_id': 's-1', 'name': 'Staff', 'color': '#60A5FA', 'position': 20},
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
            <String, dynamic>{'channel_id': 'c-2', 'unread': 5, 'mentions': 2, 'muted': false},
            <String, dynamic>{'channel_id': 'c-1', 'unread': 0, 'mentions': 0, 'muted': true},
          ],
          'flags': <dynamic>[
            'api_hetzner',
            <String, dynamic>{'key': 'rt_binary', 'mode': 'everyone'},
            <String, dynamic>{'key': 'off_flag', 'mode': 'off'},
          ],
        },
        currentUserId: 'u-me',
      );

      expect(payload.profiles, hasLength(2));
      expect(payload.dmChannels.single.memberIds, <String>['u-me', 'u-2']);
      expect(payload.categories.map((c) => c.id).toList(), <String>['cat-1', 'cat-2']);
      expect(payload.channels.map((c) => c.id).toList(), <String>['c-1', 'c-2']);
      expect(payload.channels.first.topic, 'Main discussion');
      expect(payload.channels.last.topic, 'Off-topic chats');
      expect(payload.rolesByServer['s-1']?.map((r) => r.id).toList(), <String>['r-high', 'r-low']);
      expect(payload.rolesByServer['s-1']?.first.color, '#60A5FA');
      expect(payload.memberRolesByServer['s-1']?['u-2'], <String>['r-low', 'r-high']);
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
  });

  group('ChannelMessagesPage', () {
    test('parses and chronologically sorts messages with profiles and reactions', () {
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
          <String, dynamic>{'id': 'rx-1', 'message_id': 'm-1', 'user_id': 'u-2', 'emoji': '👍'},
        ],
      });

      expect(page.messages.map((m) => m.id).toList(), <String>['m-1', 'm-2']);
      expect(page.profiles.single.username, 'alice');
      expect(page.reactions.single.emoji, '👍');
    });
  });

  group('YapinChannel.resolveTitle', () {
    const profiles = <String, YapinProfile>{
      'u-me': YapinProfile(id: 'u-me', username: 'me'),
      'u-a': YapinProfile(id: 'u-a', username: 'alice', displayName: 'Alice'),
      'u-b': YapinProfile(id: 'u-b', username: 'bob'),
    };

    test('resolves 1:1 DM, group DM, saved notes, and server channel names', () {
      const dm = YapinChannel(id: '1', kind: 'dm', memberIds: <String>['u-me', 'u-a']);
      const group = YapinChannel(id: '2', kind: 'group', memberIds: <String>['u-me', 'u-a', 'u-b']);
      const self = YapinChannel(id: '3', kind: 'dm', memberIds: <String>['u-me']);
      const named = YapinChannel(id: '4', kind: 'text', serverId: 's1', name: 'announcements');

      expect(dm.resolveTitle('u-me', profiles), 'Alice');
      expect(group.resolveTitle('u-me', profiles), 'Alice, bob');
      expect(self.resolveTitle('u-me', profiles), 'Saved Notes');
      expect(named.resolveTitle('u-me', profiles), 'announcements');
    });
  });
}
