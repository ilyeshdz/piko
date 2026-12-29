import 'package:flutter_test/flutter_test.dart';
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
      hasServerPermission(server, const <YapinRole>[], 'u-owner', 'ban_members'),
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

  test('everyone_perms allows basic perms by default and denies explicit false',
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
  });

  test('legacy manage_server, manage_messages, and administrator flags work',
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
  });

  test('outranksMember enforces owner immunity and role hierarchy', () {
    const high = YapinRole(id: 'r-1', serverId: 's-1', name: 'High', position: 20);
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
}
