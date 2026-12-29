import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/models/channel.dart';
import '../../../core/models/emoji.dart';
import '../../../core/models/profile.dart';
import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../ui/piko_ui.dart';
import '../workspace_state.dart';
import 'message_formatters.dart';
import 'rich_text_renderer.dart';

class MemberListPane extends StatefulWidget {
  const MemberListPane({
    super.key,
    required this.state,
    required this.onMemberTap,
    this.onMemberSecondaryTap,
    this.onSearchMembers,
  });

  final WorkspaceState state;
  final void Function(String userId, Offset globalPosition) onMemberTap;
  final void Function(String userId, Offset globalPosition)?
  onMemberSecondaryTap;
  final Future<List<String>> Function(String serverId, String query)?
  onSearchMembers;

  @override
  State<MemberListPane> createState() => _MemberListPaneState();
}

class _MemberListPaneState extends State<MemberListPane> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  String _query = '';
  List<String> _remoteHitIds = const <String>[];
  bool _searchLoading = false;
  String? _searchError;
  int _searchSerial = 0;

  @override
  void didUpdateWidget(covariant MemberListPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.activeServerId != widget.state.activeServerId) {
      _debounce?.cancel();
      _searchController.clear();
      _query = '';
      _remoteHitIds = const <String>[];
      _searchLoading = false;
      _searchError = null;
      _searchSerial++;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String raw) {
    final trimmed = raw.trim();
    setState(() {
      _query = trimmed.toLowerCase();
      _searchError = null;
      _searchLoading = trimmed.length >= 2 && widget.onSearchMembers != null;
      if (trimmed.length < 2) {
        _remoteHitIds = const <String>[];
        _searchLoading = false;
      }
    });
    final serial = ++_searchSerial;
    _debounce?.cancel();
    final sid =
        widget.state.activeServerId ?? widget.state.activeChannel?.serverId;
    if (sid == null || trimmed.length < 2 || widget.onSearchMembers == null) {
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 280), () async {
      try {
        final hits = await widget.onSearchMembers!(sid, trimmed);
        if (mounted &&
            serial == _searchSerial &&
            _query == trimmed.toLowerCase()) {
          setState(() => _remoteHitIds = hits);
        }
      } on Object {
        if (mounted && serial == _searchSerial) {
          setState(
            () => _searchError = 'Member search could not load. Try again.',
          );
        }
      } finally {
        if (mounted && serial == _searchSerial) {
          setState(() => _searchLoading = false);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final state = widget.state;
    final serverId = state.activeServerId ?? state.activeChannel?.serverId;
    final nicknames = serverId != null
        ? (state.memberNicknames[serverId] ?? const <String, String>{})
        : const <String, String>{};
    final isLoading =
        serverId != null && state.loadingMembersServers.contains(serverId);
    final loadFailed =
        serverId != null && state.memberLoadErrors.contains(serverId);

    final baseIds = <String>{
      ...state.activeMemberIds,
      ..._remoteHitIds,
    }.toList();

    final memberIds = _query.isEmpty
        ? baseIds
        : baseIds.where((uid) {
            if (_remoteHitIds.contains(uid)) return true;
            final p = state.profiles[uid];
            final nick = nicknames[uid] ?? '';
            return nick.toLowerCase().contains(_query) ||
                (p?.effectiveName.toLowerCase().contains(_query) ?? false) ||
                (p?.username.toLowerCase().contains(_query) ?? false) ||
                uid.toLowerCase().contains(_query);
          }).toList();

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

      final role = serverId != null
          ? state.primaryRoleForMember(serverId, uid)
          : null;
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
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
            child: PikoInput(
              controller: _searchController,
              isDense: true,
              hintText: 'Search members',
              prefixIcon: LucideIcons.search,
              suffix: _query.isNotEmpty
                  ? PikoIconButton(
                      icon: LucideIcons.x,
                      tooltip: 'Clear search',
                      size: 22,
                      iconSize: 13,
                      onPressed: () {
                        _searchController.clear();
                        _onSearchChanged('');
                      },
                    )
                  : null,
              onChanged: _onSearchChanged,
            ),
          ),
          if (_searchLoading || _searchError != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                children: <Widget>[
                  if (_searchLoading)
                    const PikoSpinner(size: 11, strokeWidth: 1.5),
                  if (_searchLoading) const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      _searchError ?? 'Searching members…',
                      style: TextStyle(
                        color: _searchError == null
                            ? colors.textMuted
                            : colors.danger,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: isLoading && memberIds.isEmpty
                ? const Center(child: PikoSpinner(size: 24))
                : memberIds.isEmpty
                ? Center(
                    child: Text(
                      _searchError != null
                          ? _searchError!
                          : loadFailed
                          ? 'Members could not load. Try switching servers or reconnecting.'
                          : _query.isEmpty
                          ? 'No members loaded'
                          : 'No matching members',
                      style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    children: <Widget>[
                      _SectionHeader(label: 'Members—${memberIds.length}'),
                      const SizedBox(height: 6),
                      for (final group in sortedRoleGroups) ...<Widget>[
                        _SectionHeader(
                          label: '${group.role.name}—${group.members.length}',
                          showRoleIcon: true,
                        ),
                        for (final uid in group.members)
                          _buildMemberRow(
                            uid: uid,
                            name:
                                nicknames[uid] ??
                                state.profiles[uid]?.effectiveName ??
                                (isLoading ? 'Loading member…' : 'Member'),
                            status: state.presenceByUser[uid],
                            roleColor: parseHexColor(group.role.color),
                          ),
                        const SizedBox(height: 12),
                      ],
                      if (onlineNoRole.isNotEmpty) ...<Widget>[
                        _SectionHeader(label: 'Online—${onlineNoRole.length}'),
                        for (final uid in onlineNoRole)
                          _buildMemberRow(
                            uid: uid,
                            name:
                                nicknames[uid] ??
                                state.profiles[uid]?.effectiveName ??
                                (isLoading ? 'Loading member…' : 'Member'),
                            status: state.presenceByUser[uid],
                          ),
                        const SizedBox(height: 12),
                      ],
                      if (offline.isNotEmpty) ...<Widget>[
                        _SectionHeader(label: 'Offline—${offline.length}'),
                        for (final uid in offline)
                          _buildMemberRow(
                            uid: uid,
                            name:
                                nicknames[uid] ??
                                state.profiles[uid]?.effectiveName ??
                                (isLoading ? 'Loading member…' : 'Member'),
                            status: 'off',
                            dimmed: true,
                          ),
                      ],
                    ],
                  ),
          ),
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
    final state = widget.state;
    final profile = state.profiles[uid];
    return _MemberRow(
      name: name,
      initials: profile?.initials ?? '?',
      avatarUrl: YapinMediaUrlBuilder.resolve('avatars', profile?.avatarPath),
      decoration: profile?.avatarDeco,
      nameStyle: profile?.nameStyle,
      nameBanner: profile?.nameBanner,
      subtitle: profile?.customStatus,
      emojisById: state.emojisById,
      status: status,
      roleColor: roleColor,
      avatarColor: parseHexColor(profile?.accentColor),
      isBot: profile?.badges.contains('bot') ?? false,
      dimmed: dimmed,
      onTapDown: (details) => widget.onMemberTap(uid, details.globalPosition),
      onSecondaryTapDown: widget.onMemberSecondaryTap == null
          ? null
          : (details) =>
                widget.onMemberSecondaryTap!(uid, details.globalPosition),
    );
  }
}

class _RoleGroup {
  _RoleGroup({required this.role, required this.members});

  final YapinRole role;
  final List<String> members;
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.label, this.showRoleIcon = false});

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
            Icon(LucideIcons.shield, size: 12, color: colors.textMuted),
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

class _MemberRow extends StatefulWidget {
  const _MemberRow({
    required this.name,
    required this.initials,
    required this.status,
    required this.onTapDown,
    this.onSecondaryTapDown,
    this.avatarUrl,
    this.decoration,
    this.nameStyle,
    this.nameBanner,
    this.subtitle,
    this.emojisById = const <String, YapinEmoji>{},
    this.roleColor,
    this.avatarColor,
    this.isBot = false,
    this.dimmed = false,
  });

  final String name;
  final String initials;
  final String? avatarUrl;
  final String? decoration;
  final YapinNameStyle? nameStyle;
  final String? nameBanner;
  final String? subtitle;
  final Map<String, YapinEmoji> emojisById;
  final String? status;
  final Color? roleColor;
  final Color? avatarColor;
  final bool isBot;
  final bool dimmed;
  final GestureTapDownCallback onTapDown;
  final GestureTapDownCallback? onSecondaryTapDown;

  @override
  State<_MemberRow> createState() => _MemberRowState();
}

class _MemberRowState extends State<_MemberRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final rawBanner = widget.nameBanner?.trim() ?? '';
    final hasNameplate =
        PikoCosmeticsScope.of(context).effectiveNameplates &&
        rawBanner.isNotEmpty &&
        rawBanner.toLowerCase() != 'none';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTapDown: widget.onTapDown,
          onSecondaryTapDown: widget.onSecondaryTapDown,
          child: Opacity(
            opacity: widget.dimmed && !_hovered ? 0.52 : 1,
            child: PikoNameplate(
              value: widget.nameBanner,
              minHeight: 42,
              padding: EdgeInsets.zero,
              borderRadius: PikoRadii.md,
              scrimColor: colors.sidebarBg,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                decoration: BoxDecoration(
                  color: !hasNameplate
                      ? (_hovered ? colors.hoverBg : Colors.transparent)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(PikoRadii.md),
                ),
                child: Row(
                  children: <Widget>[
                    PikoAvatar(
                      initials: widget.initials,
                      imageUrl: widget.avatarUrl,
                      radius: 15,
                      tint: widget.avatarColor,
                      decoration: widget.decoration,
                      presenceStatus: widget.status ?? 'off',
                      cutoutColor: _hovered && !hasNameplate
                          ? colors.hoverBg
                          : colors.sidebarBg,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Flexible(
                                child: PikoStyledName(
                                  text: widget.name,
                                  nameStyle: widget.nameStyle,
                                  fallbackColor:
                                      widget.roleColor ?? colors.textPrimary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  hoverUnderline: true,
                                ),
                              ),
                              if (widget.isBot) ...<Widget>[
                                const SizedBox(width: 5),
                                const PikoBotBadge(),
                              ],
                            ],
                          ),
                          if (widget.subtitle != null &&
                              widget.subtitle!.isNotEmpty)
                            PikoRichText(
                              text: widget.subtitle!,
                              profiles: const <String, YapinProfile>{},
                              channels: const <YapinChannel>[],
                              roles: const <YapinRole>[],
                              emojisById: widget.emojisById,
                              interactive: false,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              baseStyle: TextStyle(
                                color: colors.textMuted,
                                fontSize: 11,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
