import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/core/permissions/yapin_permissions.dart';

void main() {
  const server = YapinServer(
    id: 's-1',
    name: 'Test Server',
    ownerId: 'u-owner',
    everyonePerms: <String, dynamic>{
      'attach_files': false,
      'send_messages': true,
    },
  );

  test('owner holds every permission regardless of roles', () {
    expect(
      hasServerPermission(
        server,
        const <YapinRole>[],
        'u-owner',
        'ban_members',
      ),
      isTrue,
    );
    expect(
      hasServerPermission(
        server,
        const <YapinRole>[],
        'u-owner',
        'attach_files',
      ),
      isTrue,
    );
    expect(
      canOpenServerSettings(server, const <YapinRole>[], 'u-owner'),
      isTrue,
    );
  });

  test(
    'everyone_perms allows basic perms by default and denies explicit false',
    () {
      expect(
        hasServerPermission(
          server,
          const <YapinRole>[],
          'u-member',
          'send_messages',
        ),
        isTrue,
      );
      expect(
        hasServerPermission(
          server,
          const <YapinRole>[],
          'u-member',
          'attach_files',
        ),
        isFalse,
      );
      expect(
        hasServerPermission(
          server,
          const <YapinRole>[],
          'u-member',
          'kick_members',
        ),
        isFalse,
      );
      expect(
        canOpenServerSettings(server, const <YapinRole>[], 'u-member'),
        isFalse,
      );
    },
  );

  test(
    'legacy manage_server, manage_messages, and administrator flags work',
    () {
      const adminRole = YapinRole(
        id: 'r-admin',
        serverId: 's-1',
        name: 'Admin',
        position: 30,
        perms: <String, dynamic>{'administrator': true},
      );
      const modRole = YapinRole(
        id: 'r-mod',
        serverId: 's-1',
        name: 'Mod',
        position: 20,
        manageMessages: true,
      );
      const srvRole = YapinRole(
        id: 'r-srv',
        serverId: 's-1',
        name: 'Manager',
        position: 15,
        manageServer: true,
      );

      expect(
        hasServerPermission(
          server,
          const <YapinRole>[adminRole],
          'u-a',
          'view_audit_log',
        ),
        isTrue,
      );
      expect(
        hasServerPermission(
          server,
          const <YapinRole>[modRole],
          'u-m',
          'manage_messages',
        ),
        isTrue,
      );
      expect(
        hasServerPermission(
          server,
          const <YapinRole>[modRole],
          'u-m',
          'ban_members',
        ),
        isFalse,
      );
      expect(
        hasServerPermission(
          server,
          const <YapinRole>[srvRole],
          'u-s',
          'kick_members',
        ),
        isTrue,
      );
      expect(
        hasServerPermission(
          server,
          const <YapinRole>[srvRole],
          'u-s',
          'manage_roles',
        ),
        isTrue,
      );
      expect(
        canOpenServerSettings(server, const <YapinRole>[srvRole], 'u-s'),
        isTrue,
      );
    },
  );

  test('outranksMember enforces owner immunity and role hierarchy', () {
    const high = YapinRole(
      id: 'r-1',
      serverId: 's-1',
      name: 'High',
      position: 20,
    );
    const low = YapinRole(id: 'r-2', serverId: 's-1', name: 'Low', position: 5);

    expect(
      outranksMember(server, 'u-owner', const [], 'u-high', const [high]),
      isTrue,
    );
    expect(
      outranksMember(server, 'u-high', const [high], 'u-owner', const []),
      isFalse,
    );
    expect(
      outranksMember(server, 'u-high', const [high], 'u-low', const [low]),
      isTrue,
    );
    expect(
      outranksMember(server, 'u-low', const [low], 'u-high', const [high]),
      isFalse,
    );
    expect(
      outranksMember(server, 'u-high', const [high], 'u-high', const [high]),
      isFalse,
    );
  });

  group('channel permissions', () {
    const adminRole = YapinRole(
      id: 'r-admin',
      serverId: 's-1',
      name: 'Admin',
      position: 40,
      perms: <String, dynamic>{'administrator': true},
    );
    const managerRole = YapinRole(
      id: 'r-mgr',
      serverId: 's-1',
      name: 'Manager',
      position: 30,
      perms: <String, dynamic>{'manage_server': true},
    );
    const announcerRole = YapinRole(
      id: 'r-ann',
      serverId: 's-1',
      name: 'Announcer',
      position: 10,
    );
    const autoAdminRole = YapinRole(
      id: 'r-auto-admin',
      serverId: 's-1',
      name: 'Auto Admin',
      position: 99,
      auto: true,
      autoMode: 'join',
      perms: <String, dynamic>{'administrator': true},
    );
    const rulesServer = YapinServer(
      id: 's-1',
      name: 'Test Server',
      ownerId: 'u-owner',
      rulesChannelId: 'c-rules',
    );
    const announcements = YapinChannel(
      id: 'c-ann',
      kind: 'text',
      name: 'announcements',
      serverId: 's-1',
      categoryId: 'cat-1',
      readOnly: true,
      postRoles: <String>['r-ann'],
    );
    const rules = YapinChannel(
      id: 'c-rules',
      kind: 'text',
      name: 'rules',
      serverId: 's-1',
      readOnly: true,
      postRoles: <String>['r-ann'],
    );
    const privateChannel = YapinChannel(
      id: 'c-priv',
      kind: 'text',
      name: 'staff',
      serverId: 's-1',
      isPrivate: true,
      allowedRoles: <String>['r-ann'],
    );
    const lockedThread = YapinChannel(
      id: 't-1',
      kind: 'thread',
      name: 'locked-topic',
      serverId: 's-1',
      parentId: 'c-general',
      locked: true,
    );
    const general = YapinChannel(
      id: 'c-general',
      kind: 'text',
      name: 'general',
      serverId: 's-1',
      categoryId: 'cat-1',
    );

    test('read_only allows owner, admin, manage_server, and postRoles', () {
      expect(
        canSendMessagesInChannel(
          rulesServer,
          announcements,
          const [],
          'u-owner',
        ),
        isTrue,
      );
      expect(
        canSendMessagesInChannel(rulesServer, announcements, const [
          adminRole,
        ], 'u-admin'),
        isTrue,
      );
      expect(
        canSendMessagesInChannel(rulesServer, announcements, const [
          managerRole,
        ], 'u-mgr'),
        isTrue,
      );
      expect(
        canSendMessagesInChannel(rulesServer, announcements, const [
          announcerRole,
        ], 'u-ann'),
        isTrue,
      );
      expect(
        canSendMessagesInChannel(
          rulesServer,
          announcements,
          const [],
          'u-member',
        ),
        isFalse,
      );
      expect(
        channelSendRestrictionReason(
          rulesServer,
          announcements,
          const [],
          'u-member',
        ),
        'This channel is read-only.',
      );
    });

    test('everyone_perms send_messages false still permits manage_server and postRoles in read_only', () {
      const restrictedServer = YapinServer(
        id: 's-1',
        name: 'Test Server',
        ownerId: 'u-owner',
        everyonePerms: <String, dynamic>{'send_messages': false},
      );
      expect(
        canSendMessagesInChannel(
          restrictedServer,
          general,
          const [],
          'u-member',
        ),
        isFalse,
      );
      expect(
        canSendMessagesInChannel(
          restrictedServer,
          announcements,
          const [],
          'u-member',
        ),
        isFalse,
      );
      expect(
        canSendMessagesInChannel(restrictedServer, announcements, const [
          managerRole,
        ], 'u-mgr'),
        isTrue,
      );
      expect(
        canSendMessagesInChannel(restrictedServer, announcements, const [
          announcerRole,
        ], 'u-ann'),
        isTrue,
      );
    });

    test('rules_channel blocks postRoles when flag enabled unless manage_server/admin', () {
      expect(
        canSendMessagesInChannel(
          rulesServer,
          rules,
          const [announcerRole],
          'u-ann',
          rulesChannelEnabled: true,
        ),
        isFalse,
      );
      expect(
        canSendMessagesInChannel(
          rulesServer,
          rules,
          const [managerRole],
          'u-mgr',
          rulesChannelEnabled: true,
        ),
        isTrue,
      );
      expect(
        canSendMessagesInChannel(
          rulesServer,
          rules,
          const [adminRole],
          'u-admin',
          rulesChannelEnabled: true,
        ),
        isTrue,
      );
      expect(
        canSendMessagesInChannel(
          rulesServer,
          rules,
          const [announcerRole],
          'u-ann',
          rulesChannelEnabled: false,
        ),
        isTrue,
      );
    });

    test('reactions remain allowed in read_only channels unless denied', () {
      expect(
        canReactInChannel(rulesServer, announcements, const [], 'u-member'),
        isTrue,
      );
      expect(
        canReactInChannel(
          rulesServer,
          announcements,
          const [],
          'u-member',
          channelOverridesEnabled: true,
          channelOverrides: const [
            YapinChannelOverride(
              id: 'ov-1',
              serverId: 's-1',
              channelId: 'c-ann',
              deny: <String>{'add_reactions'},
            ),
          ],
        ),
        isFalse,
      );
    });

    test('private channel visibility respects owner, admin, allowedRoles, and overrides', () {
      expect(
        canViewChannel(rulesServer, privateChannel, const [], 'u-member'),
        isFalse,
      );
      expect(
        canViewChannel(rulesServer, privateChannel, const [
          announcerRole,
        ], 'u-ann'),
        isTrue,
      );
      expect(
        canViewChannel(rulesServer, privateChannel, const [
          adminRole,
        ], 'u-admin'),
        isTrue,
      );
      expect(
        canViewChannel(rulesServer, privateChannel, const [], 'u-owner'),
        isTrue,
      );
      expect(
        canViewChannel(
          rulesServer,
          privateChannel,
          const [announcerRole],
          'u-ann',
          channelOverridesEnabled: true,
          channelOverrides: const [
            YapinChannelOverride(
              id: 'ov-deny',
              serverId: 's-1',
              channelId: 'c-priv',
              deny: <String>{'view_channel'},
            ),
          ],
        ),
        isTrue,
      );
    });

    test('channel_overrides apply category then channel with role allow beating deny', () {
      const overrides = <YapinChannelOverride>[
        YapinChannelOverride(
          id: 'ov-cat',
          serverId: 's-1',
          categoryId: 'cat-1',
          deny: <String>{'send_messages'},
        ),
        YapinChannelOverride(
          id: 'ov-ch-deny',
          serverId: 's-1',
          channelId: 'c-general',
          roleId: 'r-mgr',
          deny: <String>{'send_messages'},
        ),
        YapinChannelOverride(
          id: 'ov-ch-allow',
          serverId: 's-1',
          channelId: 'c-general',
          roleId: 'r-ann',
          allow: <String>{'send_messages'},
        ),
      ];

      expect(
        canSendMessagesInChannel(
          rulesServer,
          general,
          const [],
          'u-member',
          channelOverridesEnabled: true,
          channelOverrides: overrides,
        ),
        isFalse,
      );
      expect(
        canSendMessagesInChannel(
          rulesServer,
          general,
          const [managerRole],
          'u-mgr',
          channelOverridesEnabled: true,
          channelOverrides: overrides,
        ),
        isFalse,
      );
      expect(
        canSendMessagesInChannel(
          rulesServer,
          general,
          const [managerRole, announcerRole],
          'u-both',
          channelOverridesEnabled: true,
          channelOverrides: overrides,
        ),
        isTrue,
      );
      expect(
        canSendMessagesInChannel(
          rulesServer,
          general,
          const [adminRole],
          'u-admin',
          channelOverridesEnabled: true,
          channelOverrides: overrides,
        ),
        isTrue,
      );
    });

    test('locked threads block members without manage_threads and report locked reason', () {
      const modRole = YapinRole(
        id: 'r-thread-mod',
        serverId: 's-1',
        name: 'Thread Mod',
        position: 15,
        perms: <String, dynamic>{'manage_threads': true},
      );
      expect(
        canSendMessagesInChannel(
          rulesServer,
          lockedThread,
          const [],
          'u-member',
          channelsById: const {'c-general': general},
        ),
        isFalse,
      );
      expect(
        channelSendRestrictionReason(
          rulesServer,
          lockedThread,
          const [],
          'u-member',
          channelsById: const {'c-general': general},
        ),
        'This thread is locked.',
      );
      expect(
        canSendMessagesInChannel(
          rulesServer,
          lockedThread,
          const [modRole],
          'u-mod',
          channelsById: const {'c-general': general},
        ),
        isTrue,
      );
    });

    test('auto roles are ignored for perms and hierarchy', () {
      const lowManual = YapinRole(
        id: 'r-low-manual',
        serverId: 's-1',
        name: 'Member',
        position: 2,
      );
      expect(
        isServerAdministrator(rulesServer, const [autoAdminRole], 'u-auto'),
        isFalse,
      );
      expect(
        hasServerPermission(
          rulesServer,
          const [autoAdminRole],
          'u-auto',
          'ban_members',
        ),
        isFalse,
      );
      expect(
        outranksMember(
          rulesServer,
          'u-auto',
          const [autoAdminRole],
          'u-low',
          const [lowManual],
        ),
        isFalse,
      );
    });
  });
}
