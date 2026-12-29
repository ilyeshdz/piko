import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/models/server.dart';
import '../workspace_state.dart';
import 'message_formatters.dart';

class MemberListPane extends StatelessWidget {
  const MemberListPane({super.key, required this.state});

  final WorkspaceState state;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final memberIds = state.activeMemberIds;
    final serverId = state.activeServerId;
    final nicknames = serverId != null
        ? (state.memberNicknames[serverId] ?? const <String, String>{})
        : const <String, String>{};

    final roleGroups = <String, _RoleGroup>{};
    final onlineNoRole = <String>[];
    final offline = <String>[];

    for (final uid in memberIds) {
      final status = state.presenceByUser[uid];
      final isOnline =
          status == 'online' || status == 'idle' || status == 'dnd';
      if (!isOnline) {
        offline.add(uid);
        continue;
      }

      final role =
          serverId != null ? state.primaryRoleForMember(serverId, uid) : null;
      if (role != null) {
        roleGroups
            .putIfAbsent(
              role.id,
              () => _RoleGroup(role: role, members: <String>[]),
            )
            .members
            .add(uid);
      } else {
        onlineNoRole.add(uid);
      }
    }

    final sortedRoleGroups = roleGroups.values.toList()
      ..sort((a, b) => b.role.position.compareTo(a.role.position));

    return Container(
      width: 236,
      decoration: BoxDecoration(
        color: colors.sidebarBg,
        border: Border(left: BorderSide(color: colors.border)),
      ),
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        children: <Widget>[
          for (final group in sortedRoleGroups) ...<Widget>[
            _SectionHeader(
              label: '${group.role.name}—${group.members.length}',
              showRoleIcon: true,
            ),
            for (final uid in group.members)
              _buildMemberRow(
                uid: uid,
                name: nicknames[uid] ??
                    state.profiles[uid]?.effectiveName ??
                    uid,
                status: state.presenceByUser[uid],
                roleColor: parseHexColor(group.role.color),
              ),
            const SizedBox(height: 14),
          ],
          if (onlineNoRole.isNotEmpty) ...<Widget>[
            _SectionHeader(label: 'Online—${onlineNoRole.length}'),
            for (final uid in onlineNoRole)
              _buildMemberRow(
                uid: uid,
                name: nicknames[uid] ??
                    state.profiles[uid]?.effectiveName ??
                    uid,
                status: state.presenceByUser[uid],
              ),
            const SizedBox(height: 14),
          ],
          if (offline.isNotEmpty) ...<Widget>[
            _SectionHeader(label: 'Offline—${offline.length}'),
            for (final uid in offline)
              _buildMemberRow(
                uid: uid,
                name: nicknames[uid] ??
                    state.profiles[uid]?.effectiveName ??
                    uid,
                status: 'off',
                dimmed: true,
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildMemberRow({
    required String uid,
    required String name,
    required String? status,
    Color? roleColor,
    bool dimmed = false,
  }) {
    final profile = state.profiles[uid];
    return _MemberRow(
      name: name,
      initials: profile?.initials ?? '?',
      subtitle: profile?.customStatus,
      status: status,
      roleColor: roleColor,
      avatarColor: parseHexColor(profile?.accentColor),
      isBot: profile?.badges.contains('bot') ?? false,
      dimmed: dimmed,
    );
  }
}

class _RoleGroup {
  _RoleGroup({required this.role, required this.members});

  final YapinRole role;
  final List<String> members;
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.label,
    this.showRoleIcon = false,
  });

  final String label;
  final bool showRoleIcon;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 5),
      child: Row(
        children: <Widget>[
          if (showRoleIcon) ...<Widget>[
            Icon(
              Icons.shield_outlined,
              size: 12,
              color: colors.textMuted,
            ),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: colors.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.name,
    required this.initials,
    required this.status,
    this.subtitle,
    this.roleColor,
    this.avatarColor,
    this.isBot = false,
    this.dimmed = false,
  });

  final String name;
  final String initials;
  final String? subtitle;
  final String? status;
  final Color? roleColor;
  final Color? avatarColor;
  final bool isBot;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final tint = avatarColor ?? colors.accent;

    return Opacity(
      opacity: dimmed ? 0.5 : 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 32,
              height: 32,
              child: Stack(
                children: <Widget>[
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: tint.withValues(alpha: 0.25),
                    child: Text(
                      initials,
                      style: TextStyle(
                        color: tint,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: colors.presenceColor(status),
                        shape: BoxShape.circle,
                        border: Border.all(color: colors.sidebarBg, width: 2),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          name,
                          style: TextStyle(
                            color: roleColor ?? colors.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isBot) ...<Widget>[
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: colors.accent,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'APP',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty)
                    Text(
                      subtitle!,
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize: 11,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
