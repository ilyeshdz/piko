import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/profile.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/features/workspace/widgets/invite_server_dialog.dart';
import 'package:piko/features/workspace/widgets/server_settings_dialog.dart';
import 'package:piko/features/workspace/workspace_controller.dart';
import 'package:piko/features/workspace/workspace_state.dart';
import 'package:piko/ui/piko_ui.dart';

class _StubWorkspaceController extends WorkspaceController {
  _StubWorkspaceController(this._initial);

  final WorkspaceState _initial;
  String? sentInviteUser;
  String? sentInviteText;
  String? lastVanity;
  String? createdRoleName;
  YapinRole? updatedRole;
  String? deletedRoleId;
  bool failNextUnban = false;
  bool failNextDeleteInvite = false;

  @override
  Future<String?> updateRole(YapinRole role) async {
    updatedRole = role;
    return null;
  }

  @override
  Future<String?> deleteRole(String serverId, String roleId) async {
    deletedRoleId = roleId;
    return null;
  }

  @override
  WorkspaceState build() => _initial;

  @override
  Future<List<YapinServerInvite>> fetchServerInvites(String serverId) async =>
      <YapinServerInvite>[
        YapinServerInvite(
          code: 'piko-main',
          serverId: serverId,
          createdBy: 'u-me',
          uses: 7,
          vanity: true,
        ),
      ];

  @override
  Future<YapinServerInvite?> createServerInviteLink(String serverId) async =>
      YapinServerInvite(
        code: 'fresh123',
        serverId: serverId,
        createdBy: 'u-me',
      );

  @override
  Future<void> sendDirectMessage(String userId, String rawContent) async {
    sentInviteUser = userId;
    sentInviteText = rawContent;
  }

  @override
  Future<String?> setVanityInvite(String serverId, String code) async {
    lastVanity = code;
    return null;
  }

  @override
  Future<String?> deleteServerInvite(String code) async {
    if (failNextDeleteInvite) return 'Cannot revoke invite';
    return null;
  }

  @override
  Future<String?> unbanMember(String serverId, String userId) async {
    if (failNextUnban) return 'Cannot unban user';
    return null;
  }

  @override
  Future<List<YapinServerBan>> fetchServerBans(String serverId) async =>
      const <YapinServerBan>[
        YapinServerBan(serverId: 's-1', userId: 'u-banned', reason: 'Spam'),
      ];

  @override
  Future<List<YapinServerTimeout>> fetchServerTimeouts(String serverId) async =>
      const <YapinServerTimeout>[];

  @override
  Future<List<YapinAuditEntry>> fetchAuditLog(String serverId) async =>
      const <YapinAuditEntry>[
        YapinAuditEntry(
          id: 'a-1',
          serverId: 's-1',
          actorId: 'u-me',
          action: 'role_update',
          details: 'Updated Moderator',
        ),
      ];

  @override
  Future<YapinRole?> createRole(
    String serverId, {
    required String name,
    String? color,
    int position = 1,
    Map<String, dynamic> perms = const <String, dynamic>{},
  }) async {
    createdRoleName = name;
    final role = YapinRole(
      id: 'r-new',
      serverId: serverId,
      name: name,
      color: color,
      position: position,
    );
    final byServer = Map<String, List<YapinRole>>.from(state.rolesByServer);
    byServer[serverId] = <YapinRole>[
      ...(byServer[serverId] ?? const <YapinRole>[]),
      role,
    ];
    state = state.copyWith(rolesByServer: byServer);
    return role;
  }
}

void main() {
  const ownerServer = YapinServer(
    id: 's-1',
    name: 'Piko HQ',
    ownerId: 'u-me',
    description: 'Main workspace',
  );

  WorkspaceState makeState({required String ownerId}) => WorkspaceState(
    currentUserId: 'u-me',
    servers: <YapinServer>[
      YapinServer(
        id: 's-1',
        name: 'Piko HQ',
        ownerId: ownerId,
        description: 'Main workspace',
      ),
    ],
    profiles: const <String, YapinProfile>{
      'u-me': YapinProfile(id: 'u-me', username: 'me', displayName: 'Me'),
      'u-2': YapinProfile(id: 'u-2', username: 'alex', displayName: 'Alex'),
      'u-banned': YapinProfile(
        id: 'u-banned',
        username: 'spammer',
        displayName: 'Spammer',
      ),
    },
    dmChannels: const <YapinChannel>[
      YapinChannel(id: 'dm-1', kind: 'dm', memberIds: <String>['u-me', 'u-2']),
    ],
    membersByServer: const <String, List<String>>{
      's-1': <String>['u-me', 'u-2'],
    },
    rolesByServer: const <String, List<YapinRole>>{
      's-1': <YapinRole>[
        YapinRole(
          id: 'r-mod',
          serverId: 's-1',
          name: 'Moderator',
          color: '#34D399',
          position: 10,
          manageMessages: true,
        ),
      ],
    },
    memberRolesByServer: const <String, Map<String, List<String>>>{
      's-1': <String, List<String>>{
        'u-2': <String>['r-mod'],
      },
    },
  );

  testWidgets(
    'ServerSettingsDialog navigates tabs and creates roles for owner',
    (tester) async {
      final stub = _StubWorkspaceController(makeState(ownerId: 'u-me'));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [workspaceControllerProvider.overrideWith(() => stub)],
          child: MaterialApp(
            theme: PikoTheme.forPreset(PikoThemePreset.oled),
            home: const Scaffold(
              body: ServerSettingsDialog(server: ownerServer),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Overview'), findsWidgets);
      expect(find.text('Roles'), findsOneWidget);
      expect(find.text('Members'), findsOneWidget);
      expect(find.text('Invites'), findsOneWidget);
      expect(find.text('Bans & Timeouts'), findsOneWidget);

      await tester.tap(find.text('Roles'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New Role'));
      await tester.pumpAndSettle();
      expect(stub.createdRoleName, 'New Role');

      await tester.tap(find.text('Bans & Timeouts'));
      await tester.pumpAndSettle();
      expect(find.text('Spammer'), findsOneWidget);

      for (
        var attempt = 0;
        attempt < 4 && find.text('Audit Log').evaluate().isEmpty;
        attempt++
      ) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -420));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Audit Log'));
      await tester.pumpAndSettle();
      expect(find.text('ROLE_UPDATE'), findsOneWidget);
    },
  );

  testWidgets('role permission draft updates, resets and saves', (
    tester,
  ) async {
    final stub = _StubWorkspaceController(makeState(ownerId: 'u-me'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceControllerProvider.overrideWith(() => stub)],
        child: MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: const Scaffold(body: ServerSettingsDialog(server: ownerServer)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Roles'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Moderator'));
    await tester.pumpAndSettle();

    final tile = find.ancestor(
      of: find.text('Administrator'),
      matching: find.byType(PikoSettingTile),
    );
    final toggle = find.descendant(of: tile, matching: find.byType(PikoSwitch));
    expect(tester.widget<PikoSwitch>(toggle).value, isFalse);
    tester.widget<PikoSwitch>(toggle).onChanged!(true);
    await tester.pumpAndSettle();
    expect(tester.widget<PikoSwitch>(toggle).value, isTrue);
    await tester.ensureVisible(find.text('Reset'));
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(tester.widget<PikoSwitch>(toggle).value, isFalse);

    tester.widget<PikoSwitch>(toggle).onChanged!(true);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(stub.updatedRole?.perms['administrator'], isTrue);
    expect(tester.widget<PikoSwitch>(toggle).value, isTrue);
  });

  testWidgets('role deletion requires confirmation', (tester) async {
    final stub = _StubWorkspaceController(makeState(ownerId: 'u-me'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceControllerProvider.overrideWith(() => stub)],
        child: MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: const Scaffold(body: ServerSettingsDialog(server: ownerServer)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Roles'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Moderator'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Delete role'));
    await tester.tap(find.text('Delete role'));
    await tester.pumpAndSettle();
    expect(find.text('Delete role?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(stub.deletedRoleId, isNull);
    await tester.tap(find.text('Delete role'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete role').last);
    await tester.pumpAndSettle();
    expect(stub.deletedRoleId, 'r-mod');
  });

  testWidgets('role search and switching preserve unsaved changes', (
    tester,
  ) async {
    final stub = _StubWorkspaceController(makeState(ownerId: 'u-me'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceControllerProvider.overrideWith(() => stub)],
        child: MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: const Scaffold(body: ServerSettingsDialog(server: ownerServer)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Roles'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Moderator'));
    await tester.pumpAndSettle();
    final search = find.byWidgetPredicate(
      (widget) =>
          widget is PikoInput && widget.hintText == 'Search permissions',
    );
    await tester.enterText(search, 'administrator');
    await tester.pumpAndSettle();
    expect(find.text('Administrator'), findsOneWidget);
    expect(find.text('Manage Channels'), findsNothing);
    final tile = find.ancestor(
      of: find.text('Administrator'),
      matching: find.byType(PikoSettingTile),
    );
    final toggle = find.descendant(of: tile, matching: find.byType(PikoSwitch));
    tester.widget<PikoSwitch>(toggle).onChanged!(true);
    await tester.pumpAndSettle();
    await tester.tap(find.text('@everyone'));
    await tester.pumpAndSettle();
    expect(find.text('Discard unsaved changes?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(tester.widget<PikoSwitch>(toggle).value, isTrue);
    await tester.tap(find.text('@everyone'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Moderator'));
    await tester.pumpAndSettle();
    expect(tester.widget<PikoSwitch>(toggle).value, isFalse);
    await tester.enterText(search, 'no permission matches this');
    await tester.pumpAndSettle();
    expect(find.text('No matching permissions'), findsOneWidget);
  });

  testWidgets('manager cannot edit roles at or above their own role', (
    tester,
  ) async {
    final base = makeState(ownerId: 'someone-else');
    final state = base.copyWith(
      rolesByServer: const {
        's-1': [
          YapinRole(
            id: 'r-manager',
            serverId: 's-1',
            name: 'Manager',
            position: 10,
            perms: {'manage_roles': true},
          ),
          YapinRole(
            id: 'r-above',
            serverId: 's-1',
            name: 'Senior',
            position: 20,
          ),
          YapinRole(
            id: 'r-below',
            serverId: 's-1',
            name: 'Junior',
            position: 1,
          ),
        ],
      },
      memberRolesByServer: const {
        's-1': {
          'u-me': ['r-manager'],
        },
      },
    );
    expect(state.canManageRole('s-1', state.rolesByServer['s-1']![0]), isFalse);
    expect(state.canManageRole('s-1', state.rolesByServer['s-1']![1]), isFalse);
    expect(state.canManageRole('s-1', state.rolesByServer['s-1']![2]), isTrue);
    final stub = _StubWorkspaceController(state);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceControllerProvider.overrideWith(() => stub)],
        child: MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: Scaffold(
            body: ServerSettingsDialog(server: state.servers.first),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Senior'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.text('View role'), findsOneWidget);
    expect(find.text('Copy role ID'), findsOneWidget);
    expect(find.text('Delete role'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Senior'));
    await tester.pumpAndSettle();
    expect(
      find.text('You can only manage roles below your highest role.'),
      findsOneWidget,
    );
    expect(find.text('Delete role'), findsNothing);
    await tester.tap(find.text('Junior'));
    await tester.pumpAndSettle();
    expect(find.text('Role name'), findsOneWidget);
  });

  testWidgets('member search matches user identifiers', (tester) async {
    final stub = _StubWorkspaceController(makeState(ownerId: 'u-me'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceControllerProvider.overrideWith(() => stub)],
        child: MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: const Scaffold(body: ServerSettingsDialog(server: ownerServer)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Members'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byWidgetPredicate(
        (w) => w is PikoInput && w.hintText == 'Search members',
      ),
      'u-2',
    );
    await tester.pumpAndSettle();
    expect(find.text('Alex'), findsOneWidget);
    expect(find.text('Me'), findsNothing);
  });

  testWidgets('members can be filtered by role and sorted by name', (
    tester,
  ) async {
    final stub = _StubWorkspaceController(makeState(ownerId: 'u-me'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceControllerProvider.overrideWith(() => stub)],
        child: MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: const Scaffold(body: ServerSettingsDialog(server: ownerServer)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Members'));
    await tester.pumpAndSettle();
    final sort = find.byType(PikoDropdown<bool>);
    tester.widget<PikoDropdown<bool>>(sort).onChanged!(true);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Alex')).dy,
      lessThan(tester.getTopLeft(find.text('Me')).dy),
    );
    final filter = find.byType(PikoDropdown<String>);
    tester.widget<PikoDropdown<String>>(filter).onChanged!('r-mod');
    await tester.pumpAndSettle();
    expect(find.text('Alex'), findsOneWidget);
    expect(find.text('Me'), findsNothing);
    tester.widget<PikoDropdown<String>>(filter).onChanged!('');
    await tester.pumpAndSettle();
    expect(find.text('Me'), findsOneWidget);
  });

  testWidgets(
    'role list and settings scroll independently with fixed actions',
    (tester) async {
      final roles = List.generate(
        35,
        (i) => YapinRole(
          id: 'role-$i',
          serverId: 's-1',
          name: 'Role $i',
          position: i,
        ),
      );
      final state = makeState(ownerId: 'u-me')
          .copyWith(rolesByServer: {'s-1': roles});
      final stub = _StubWorkspaceController(state);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [workspaceControllerProvider.overrideWith(() => stub)],
          child: MaterialApp(
            theme: PikoTheme.forPreset(PikoThemePreset.oled),
            home: const Scaffold(
              body: ServerSettingsDialog(server: ownerServer),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Roles'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Role 34'));
      await tester.pumpAndSettle();
      final adminTile = find.ancestor(
        of: find.text('Administrator'),
        matching: find.byType(PikoSettingTile),
      );
      final adminToggle = find.descendant(
        of: adminTile,
        matching: find.byType(PikoSwitch),
      );
      tester.widget<PikoSwitch>(adminToggle).onChanged!(true);
      await tester.pumpAndSettle();
      final list = find.byKey(const ValueKey<String>('role-list-scroll'));
      final detail = find.byKey(const ValueKey<String>('role-detail-scroll'));
      ScrollableState scrollState(Finder parent) =>
          tester.state<ScrollableState>(
            find
                .descendant(of: parent, matching: find.byType(Scrollable))
                .first,
          );
      await tester.drag(detail, const Offset(0, -350));
      await tester.pumpAndSettle();
      final detailOffset = scrollState(detail).position.pixels;
      expect(detailOffset, greaterThan(0));
      expect(find.text('Delete role'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
      expect(find.text('Reset'), findsOneWidget);
      await tester.drag(list, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(scrollState(list).position.pixels, greaterThan(0));
      expect(scrollState(detail).position.pixels, detailOffset);
      expect(find.text('Delete role'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
      expect(find.text('Reset'), findsOneWidget);
    },
  );

  testWidgets('role editor fits a narrow window in each theme', (tester) async {
    tester.view.physicalSize = const Size(600, 650);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final preset in PikoThemePreset.values) {
      final stub = _StubWorkspaceController(makeState(ownerId: 'u-me'));
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(preset),
          overrides: [workspaceControllerProvider.overrideWith(() => stub)],
          child: MaterialApp(
            theme: PikoTheme.forPreset(preset),
            home: const Scaffold(
              body: ServerSettingsDialog(server: ownerServer),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Roles'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Moderator'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Delete role'), findsOneWidget);
    }
  });

  testWidgets('role context menu deletes its target only after confirmation', (
    tester,
  ) async {
    final stub = _StubWorkspaceController(makeState(ownerId: 'u-me'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceControllerProvider.overrideWith(() => stub)],
        child: MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: const Scaffold(body: ServerSettingsDialog(server: ownerServer)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Roles'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Moderator'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.text('Copy role ID'), findsOneWidget);
    await tester.tap(find.text('Delete role'));
    await tester.pumpAndSettle();
    expect(find.text('Delete role?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(stub.deletedRoleId, isNull);
    await tester.tap(find.text('Moderator'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete role'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete role').last);
    await tester.pumpAndSettle();
    expect(stub.deletedRoleId, 'r-mod');
  });

  testWidgets(
    'InviteServerDialog lists DM contacts, sends invite, and shows vanity badge',
    (tester) async {
      final stub = _StubWorkspaceController(makeState(ownerId: 'u-me'));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [workspaceControllerProvider.overrideWith(() => stub)],
          child: MaterialApp(
            theme: PikoTheme.forPreset(PikoThemePreset.oled),
            home: const Scaffold(body: InviteServerDialog(server: ownerServer)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Invite friends to Piko HQ'), findsOneWidget);
      expect(find.text('Alex'), findsOneWidget);
      expect(find.text('VANITY'), findsOneWidget);

      await tester.tap(find.text('Invite'));
      await tester.pumpAndSettle();
      expect(stub.sentInviteUser, 'u-2');
      expect(stub.sentInviteText, 'https://www.yapin.gg/invite/piko-main');
      expect(find.text('Sent'), findsOneWidget);
    },
  );

  testWidgets(
    'ServerSettingsDialog keeps rows and shows toast on failed revoke/unban',
    (tester) async {
      final stub = _StubWorkspaceController(makeState(ownerId: 'u-me'))
        ..failNextDeleteInvite = true
        ..failNextUnban = true;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [workspaceControllerProvider.overrideWith(() => stub)],
          child: MaterialApp(
            theme: PikoTheme.forPreset(PikoThemePreset.oled),
            home: const Scaffold(
              body: ServerSettingsDialog(server: ownerServer),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Invites'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Revoke'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Revoke'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Revoke'), findsOneWidget);
      expect(find.text('Cannot revoke invite'), findsOneWidget);

      await tester.tap(find.text('Bans & Timeouts'));
      await tester.pumpAndSettle();
      expect(find.text('Spammer'), findsOneWidget);
      await tester.tap(find.text('Unban'));
      await tester.pumpAndSettle();
      expect(find.text('Spammer'), findsOneWidget);
      expect(find.text('Cannot unban user'), findsOneWidget);
    },
  );

  testWidgets('ServerSettingsDialog virtualizes large member lists', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final ids = List<String>.generate(200, (i) => 'u-$i');
    final profiles = <String, YapinProfile>{
      for (var i = 0; i < 200; i++)
        'u-$i': YapinProfile(
          id: 'u-$i',
          username: 'member_$i',
          displayName: 'Member $i',
        ),
    };
    final stub = _StubWorkspaceController(
      WorkspaceState(
        currentUserId: 'u-0',
        servers: const <YapinServer>[
          YapinServer(
            id: 's-1',
            name: 'Piko HQ',
            ownerId: 'u-0',
            description: 'Main workspace',
          ),
        ],
        profiles: profiles,
        membersByServer: <String, List<String>>{'s-1': ids},
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceControllerProvider.overrideWith(() => stub)],
        child: MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: const Scaffold(
            body: ServerSettingsDialog(
              server: YapinServer(
                id: 's-1',
                name: 'Piko HQ',
                ownerId: 'u-0',
                description: 'Main workspace',
              ),
              initialTab: ServerSettingsTab.members,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Member 0'), findsOneWidget);
    expect(find.text('Member 199'), findsNothing);
    expect(find.textContaining('Member ').evaluate().length, lessThan(40));
  });

  testWidgets(
    'server assets page switches between emoji and sticker management',
    (tester) async {
      final stub = _StubWorkspaceController(makeState(ownerId: 'u-me'));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [workspaceControllerProvider.overrideWith(() => stub)],
          child: MaterialApp(
            theme: PikoTheme.forPreset(PikoThemePreset.oled),
            home: const Scaffold(
              body: ServerSettingsDialog(
                server: ownerServer,
                initialTab: ServerSettingsTab.assets,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Add an emoji'), findsOneWidget);
      await tester.ensureVisible(find.text('Stickers', skipOffstage: false));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stickers'));
      await tester.pumpAndSettle();
      expect(find.text('Add a sticker'), findsOneWidget);
      expect(
        find.text('No stickers have been added to this server yet.'),
        findsOneWidget,
      );
    },
  );
}
