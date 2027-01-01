import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/features/workspace/widgets/server_menu_actions.dart';

void main() {
  const server = YapinServer(id: 'server-1', name: 'Test', ownerId: 'owner');

  test(
    'server actions respect permissions and invoke the supplied callbacks',
    () {
      final calls = <String>[];
      final actions = serverMenuActions(
        server: server,
        isOwner: false,
        isMuted: false,
        notificationLevel: 'mentions',
        quietEveryone: false,
        quietRoles: false,
        mutedUntil: null,
        canSuppressMentions: true,
        canInvite: true,
        canOpenSettings: true,
        onEditProfile: () => calls.add('profile'),
        eventsEnabled: true,
        canChangeNickname: true,
        onChangeNickname: () => calls.add('nickname'),
        onEvents: () => calls.add('events'),
        onInvite: () => calls.add('invite'),
        onMarkRead: () => calls.add('read'),
        onToggleMute: () => calls.add('mute'),
        onSetNotificationLevel: (_) => calls.add('level'),
        onSetQuietEveryone: (_) => calls.add('everyone'),
        onSetQuietRoles: (_) => calls.add('roles'),
        onSetMuteDuration: (_) => calls.add('duration'),
        onOpenSettings: () => calls.add('settings'),
        onLeave: () => calls.add('leave'),
      );
      for (final label in <String>[
        'Invite people',
        'Server settings',
        'Edit server profile',
        'Mark as read',
        'Leave server',
      ]) {
        actions.singleWhere((entry) => entry.label == label).onTap!();
      }
      expect(calls, <String>['invite', 'settings', 'profile', 'read', 'leave']);
      final notifications = actions.singleWhere(
        (entry) => entry.label == 'Notifications',
      );
      final mute15 = notifications.submenuEntries!.singleWhere(
        (entry) => entry.label == 'For 15 minutes',
      );
      mute15.onTap!();
      expect(calls.last, 'duration');
      expect(
        actions.singleWhere((entry) => entry.label == 'Leave server').isDanger,
        isTrue,
      );
      expect(actions.any((entry) => entry.label == 'Copy server ID'), isTrue);
    },
  );

  test('owner and restricted member menus hide unavailable actions', () {
    final actions = serverMenuActions(
      server: server,
      isOwner: true,
      isMuted: true,
      notificationLevel: 'none',
      quietEveryone: false,
      quietRoles: false,
      mutedUntil: null,
      canSuppressMentions: false,
      canInvite: false,
      canOpenSettings: false,
      eventsEnabled: false,
      canChangeNickname: false,
      onChangeNickname: () {},
      onEvents: () {},
      onInvite: () {},
      onMarkRead: () {},
      onToggleMute: () {},
      onSetNotificationLevel: (_) {},
      onSetQuietEveryone: (_) {},
      onSetQuietRoles: (_) {},
      onSetMuteDuration: (_) {},
      onOpenSettings: () {},
      onEditProfile: () {},
      onLeave: () {},
    );
    expect(
      actions.map((entry) => entry.label),
      isNot(contains('Invite people')),
    );
    expect(
      actions.map((entry) => entry.label),
      isNot(contains('Server settings')),
    );
    expect(
      actions.map((entry) => entry.label),
      isNot(contains('Leave server')),
    );
    expect(actions.map((entry) => entry.label), contains('Notifications'));
  });
}
