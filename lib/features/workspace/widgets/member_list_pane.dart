import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../workspace_state.dart';

class MemberListPane extends StatelessWidget {
  const MemberListPane({super.key, required this.state});

  final WorkspaceState state;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final memberIds = state.activeMemberIds;
    final nicknames = state.activeServerId != null
        ? (state.memberNicknames[state.activeServerId!] ??
            const <String, String>{})
        : const <String, String>{};

    final online = <String>[];
    final offline = <String>[];
    for (final uid in memberIds) {
      final status = state.presenceByUser[uid];
      if (status == 'online' || status == 'idle' || status == 'dnd') {
        online.add(uid);
      } else {
        offline.add(uid);
      }
    }

    return Container(
      width: 232,
      decoration: BoxDecoration(
        color: colors.sidebarBg,
        border: Border(left: BorderSide(color: colors.border)),
      ),
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        children: <Widget>[
          _SectionLabel(label: 'ONLINE — ${online.length}'),
          for (final uid in online)
            _MemberRow(
              name: nicknames[uid] ??
                  state.profiles[uid]?.effectiveName ??
                  uid,
              initials: state.profiles[uid]?.initials ?? '?',
              subtitle: state.profiles[uid]?.customStatus,
              status: state.presenceByUser[uid],
              isBot:
                  state.profiles[uid]?.badges.contains('bot') ?? false,
            ),
          const SizedBox(height: 16),
          _SectionLabel(label: 'OFFLINE — ${offline.length}'),
          for (final uid in offline)
            _MemberRow(
              name: nicknames[uid] ??
                  state.profiles[uid]?.effectiveName ??
                  uid,
              initials: state.profiles[uid]?.initials ?? '?',
              subtitle: state.profiles[uid]?.customStatus,
              status: 'off',
              isBot:
                  state.profiles[uid]?.badges.contains('bot') ?? false,
              dimmed: true,
            ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 2, 6, 6),
      child: Text(
        label,
        style: TextStyle(
          color: context.pikoColors.textMuted,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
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
    this.isBot = false,
    this.dimmed = false,
  });

  final String name;
  final String initials;
  final String? subtitle;
  final String? status;
  final bool isBot;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Opacity(
      opacity: dimmed ? 0.55 : 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 32,
              height: 32,
              child: Stack(
                children: <Widget>[
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: colors.accentSoft,
                    child: Text(
                      initials,
                      style: TextStyle(
                        color: colors.accent,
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
                            color: colors.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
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
                            'BOT',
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
