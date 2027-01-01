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

class MemberListPane extends StatefulWidget {
  const MemberListPane({
    super.key,
    required this.state,
    required this.onMemberTap,
    this.onMemberSecondaryTap,
    this.onSearchMembers,
    this.onRequestProfiles,
  });

  final WorkspaceState state;
  final void Function(String userId, Offset globalPosition) onMemberTap;
  final void Function(String userId, Offset globalPosition)?
  onMemberSecondaryTap;
  final Future<List<String>> Function(String serverId, String query)?
  onSearchMembers;
  final ValueChanged<List<String>>? onRequestProfiles;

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

  // Memoized flat member list entries so unrelated builds avoid re-sorting.
  String? _cachedServerId;
  List<String>? _cachedMemberIds;
  Map<String, String>? _cachedPresence;
  Map<String, String> _cachedActivePresence = const <String, String>{};
  List<YapinRole>? _cachedRoles;
  Map<String, List<String>>? _cachedMemberRoles;
  Map<String, String>? _cachedNicknames;
  Map<String, YapinProfile>? _cachedProfiles;
  String? _cachedQuery;
  List<String>? _cachedRemoteHits;
  List<_MemberListEntry> _cachedEntries = const <_MemberListEntry>[];
  int _cachedFilteredCount = 0;
  final Set<String> _profileRequests = <String>{};
  bool _profileFlushScheduled = false;

  void _scheduleProfileRequest(String uid) {
    final onRequest = widget.onRequestProfiles;
    if (onRequest == null || widget.state.profiles.containsKey(uid)) return;
    _profileRequests.add(uid);
    if (_profileFlushScheduled) return;
    _profileFlushScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _profileFlushScheduled = false;
      if (!mounted) return;
      final ids = _profileRequests
          .where((id) => !widget.state.profiles.containsKey(id))
          .toList();
      _profileRequests.clear();
      if (ids.isNotEmpty) onRequest(ids);
    });
  }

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

    final rawMemberIds = state.activeMemberIds;
    final rolesList = serverId != null ? state.rolesByServer[serverId] : null;
    final memberRolesMap = serverId != null
        ? state.memberRolesByServer[serverId]
        : null;
    final structuralMatch =
        _cachedServerId == serverId &&
        identical(_cachedMemberIds, rawMemberIds) &&
        identical(_cachedRoles, rolesList) &&
        identical(_cachedMemberRoles, memberRolesMap) &&
        (_query.isEmpty ||
            (identical(_cachedNicknames, nicknames) &&
                identical(_cachedProfiles, state.profiles))) &&
        _cachedQuery == _query &&
        identical(_cachedRemoteHits, _remoteHitIds);

    var cacheValid = structuralMatch && identical(_cachedPresence, state.presenceByUser);
    if (structuralMatch && !cacheValid) {
      var activeChanged = false;
      for (final entry in _cachedActivePresence.entries) {
        if ((state.presenceByUser[entry.key] ?? '') != entry.value) {
          activeChanged = true;
          break;
        }
      }
      if (!activeChanged) {
        _cachedPresence = state.presenceByUser;
        cacheValid = true;
      }
    }

    if (!cacheValid) {
      final baseIds = <String>{...rawMemberIds, ..._remoteHitIds}.toList();
      final activePresence = <String, String>{
        for (final uid in baseIds) uid: state.presenceByUser[uid] ?? '',
      };

      final remoteSet = _remoteHitIds.isEmpty
          ? const <String>{}
          : _remoteHitIds.toSet();
      final memberIds = _query.isEmpty
          ? baseIds
          : baseIds.where((uid) {
              if (remoteSet.contains(uid)) return true;
              final p = state.profiles[uid];
              final nick = nicknames[uid] ?? '';
              return nick.toLowerCase().contains(_query) ||
                  (p?.effectiveName.toLowerCase().contains(_query) ?? false) ||
                  (p?.username.toLowerCase().contains(_query) ?? false) ||
                  uid.toLowerCase().contains(_query);
            }).toList();

      final roleById = <String, YapinRole>{
        if (rolesList != null)
          for (final role in rolesList) role.id: role,
      };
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

        YapinRole? primary;
        final assigned = memberRolesMap?[uid];
        if (assigned != null && assigned.isNotEmpty && roleById.isNotEmpty) {
          for (final rid in assigned) {
            final role = roleById[rid];
            if (role == null) continue;
            if (primary == null || role.position > primary.position) {
              primary = role;
            }
          }
        }
        if (primary != null) {
          roleGroups
              .putIfAbsent(
                primary.id,
                () => _RoleGroup(role: primary!, members: <String>[]),
              )
              .members
              .add(uid);
        } else {
          onlineNoRole.add(uid);
        }
      }

      final sortedRoleGroups = roleGroups.values.toList()
        ..sort((a, b) => b.role.position.compareTo(a.role.position));

      final entries = <_MemberListEntry>[
        _MemberHeaderEntry('Members—${memberIds.length}'),
        const _MemberSpacerEntry(6),
      ];
      for (final group in sortedRoleGroups) {
        entries.add(
          _MemberHeaderEntry(
            '${group.role.name}—${group.members.length}',
            showRoleIcon: true,
          ),
        );
        final roleColor = parseHexColor(group.role.color);
        for (final uid in group.members) {
          entries.add(
            _MemberRowEntry(
              uid: uid,
              status: state.presenceByUser[uid],
              roleColor: roleColor,
            ),
          );
        }
        entries.add(const _MemberSpacerEntry(12));
      }
      if (onlineNoRole.isNotEmpty) {
        entries.add(_MemberHeaderEntry('Online—${onlineNoRole.length}'));
        for (final uid in onlineNoRole) {
          entries.add(
            _MemberRowEntry(uid: uid, status: state.presenceByUser[uid]),
          );
        }
        entries.add(const _MemberSpacerEntry(12));
      }
      if (offline.isNotEmpty) {
        entries.add(_MemberHeaderEntry('Offline—${offline.length}'));
        for (final uid in offline) {
          entries.add(_MemberRowEntry(uid: uid, status: 'off', dimmed: true));
        }
      }

      _cachedServerId = serverId;
      _cachedMemberIds = rawMemberIds;
      _cachedPresence = state.presenceByUser;
      _cachedActivePresence = activePresence;
      _cachedRoles = rolesList;
      _cachedMemberRoles = memberRolesMap;
      _cachedNicknames = _query.isEmpty ? null : nicknames;
      _cachedProfiles = _query.isEmpty ? null : state.profiles;
      _cachedQuery = _query;
      _cachedRemoteHits = _remoteHitIds;
      _cachedEntries = entries;
      _cachedFilteredCount = memberIds.length;
    }

    final entries = _cachedEntries;
    final filteredCount = _cachedFilteredCount;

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
            child: isLoading && filteredCount == 0
                ? const Center(child: PikoSpinner(size: 24))
                : filteredCount == 0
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
                : ListView.builder(
                    addAutomaticKeepAlives: false,
                    addRepaintBoundaries: false,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    itemCount: entries.length,
                    itemBuilder: (context, index) => switch (entries[index]) {
                      _MemberHeaderEntry(:final label, :final showRoleIcon) =>
                        _SectionHeader(
                          label: label,
                          showRoleIcon: showRoleIcon,
                        ),
                      _MemberSpacerEntry(:final height) => SizedBox(
                        height: height,
                      ),
                      _MemberRowEntry(
                        :final uid,
                        :final status,
                        :final roleColor,
                        :final dimmed,
                      ) =>
                        _buildMemberRow(
                          uid: uid,
                          name:
                              nicknames[uid] ??
                              state.profiles[uid]?.effectiveName ??
                              (isLoading ? 'Loading member…' : 'Member'),
                          status: status,
                          roleColor: roleColor,
                          dimmed: dimmed,
                        ),
                    },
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
    if (profile == null) _scheduleProfileRequest(uid);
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

sealed class _MemberListEntry {
  const _MemberListEntry();
}

class _MemberHeaderEntry extends _MemberListEntry {
  const _MemberHeaderEntry(this.label, {this.showRoleIcon = false});

  final String label;
  final bool showRoleIcon;
}

class _MemberSpacerEntry extends _MemberListEntry {
  const _MemberSpacerEntry(this.height);

  final double height;
}

class _MemberRowEntry extends _MemberListEntry {
  const _MemberRowEntry({
    required this.uid,
    required this.status,
    this.roleColor,
    this.dimmed = false,
  });

  final String uid;
  final String? status;
  final Color? roleColor;
  final bool dimmed;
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTapDown: widget.onTapDown,
          onSecondaryTapDown: widget.onSecondaryTapDown,
          child: PikoMemberRow(
            name: widget.name,
            initials: widget.initials,
            avatarUrl: widget.avatarUrl,
            status: widget.status,
            decoration: widget.decoration,
            nameStyle: widget.nameStyle,
            nameBanner: widget.nameBanner,
            roleColor: widget.roleColor,
            avatarColor: widget.avatarColor,
            isBot: widget.isBot,
            hovered: _hovered,
            dimmed: widget.dimmed && !_hovered,
            subtitle: widget.subtitle == null || widget.subtitle!.isEmpty
                ? null
                : PikoRichText(
                    text: widget.subtitle!,
                    profiles: const <String, YapinProfile>{},
                    channels: const <YapinChannel>[],
                    roles: const <YapinRole>[],
                    emojisById: widget.emojisById,
                    interactive: false,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    baseStyle: TextStyle(
                      color: widget.dimmed && !_hovered
                          ? colors.textMuted.withValues(alpha: 0.52)
                          : colors.textMuted,
                      fontSize: 11,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
