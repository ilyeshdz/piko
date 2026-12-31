import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/channel.dart';
import '../../../core/models/server.dart';
import '../../../core/models/bot.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../core/permissions/yapin_permissions.dart';
import '../../../ui/piko_ui.dart';
import '../workspace_controller.dart';
import '../workspace_state.dart';
import 'message_formatters.dart';
import 'server_onboarding_panel.dart';
import 'server_discovery_settings_panel.dart';
import 'server_profile_panel.dart';
import 'server_automod_panel.dart';
import 'server_lobby_panel.dart';
import 'server_assets_panel.dart';

enum ServerSettingsTab {
  overview('Overview', LucideIcons.slidersHorizontal),
  lobby('Lobby', LucideIcons.panelTop),
  discovery('Discovery', LucideIcons.compass),
  onboarding('Onboarding', LucideIcons.listChecks),
  roles('Roles', LucideIcons.shield),
  members('Members', LucideIcons.users),
  invites('Invites', LucideIcons.link),
  bans('Bans & Timeouts', LucideIcons.gavel),
  auditLog('Audit Log', LucideIcons.history),
  automod('AutoMod', LucideIcons.shieldAlert),
  assets('Emoji', LucideIcons.smilePlus),
  stickers('Stickers', LucideIcons.sticker),
  trash('Trash', LucideIcons.trash2),
  bots('Server tools', LucideIcons.bot);

  const ServerSettingsTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

const Map<String, List<ServerSettingsTab>> _serverSettingsGroups =
    <String, List<ServerSettingsTab>>{
      'Server': <ServerSettingsTab>[
        ServerSettingsTab.overview,
        ServerSettingsTab.lobby,
        ServerSettingsTab.discovery,
        ServerSettingsTab.onboarding,
      ],
      'Moderation': <ServerSettingsTab>[
        ServerSettingsTab.automod,
        ServerSettingsTab.bans,
      ],
      'People': <ServerSettingsTab>[
        ServerSettingsTab.roles,
        ServerSettingsTab.members,
        ServerSettingsTab.invites,
      ],
      'Expression': <ServerSettingsTab>[
        ServerSettingsTab.assets,
        ServerSettingsTab.stickers,
      ],
      'Activity & tools': <ServerSettingsTab>[
        ServerSettingsTab.auditLog,
        ServerSettingsTab.trash,
        ServerSettingsTab.bots,
      ],
    };

const List<String> _roleColorSwatches = <String>[
  '#4E5CF6',
  '#60A5FA',
  '#34D399',
  '#FBBF24',
  '#F472B6',
  '#A78BFA',
  '#14B8A6',
  '#EF4444',
];

/// Full two-pane server settings modal mirroring `SettingsModal` layout
/// with permission-gated sections (`Overview`, `Roles`, `Members`, `Invites`,
/// `Bans & Timeouts`, `Audit Log`).
class ServerSettingsDialog extends ConsumerStatefulWidget {
  const ServerSettingsDialog({
    super.key,
    required this.server,
    this.initialTab,
  });

  final YapinServer server;
  final ServerSettingsTab? initialTab;

  static Future<void> show({
    required BuildContext context,
    required YapinServer server,
    ServerSettingsTab? initialTab,
  }) {
    return showPikoDialog<void>(
      context: context,
      barrierLabel: 'Server settings',
      builder: (_) =>
          ServerSettingsDialog(server: server, initialTab: initialTab),
    );
  }

  @override
  ConsumerState<ServerSettingsDialog> createState() =>
      _ServerSettingsDialogState();
}

class _ServerSettingsDialogState extends ConsumerState<ServerSettingsDialog> {
  final _navSearchController = TextEditingController();
  final _onboardingKey = GlobalKey<ServerOnboardingPanelState>();
  bool _confirmingOnboarding = false;
  bool _closingSettings = false;
  final _memberSearchController = TextEditingController();
  final _vanityController = TextEditingController();
  final _roleNameController = TextEditingController();
  final _permissionSearchController = TextEditingController();
  final _roleColorController = TextEditingController();

  String _navQuery = '';
  String _memberQuery = '';
  String _memberRoleFilter = '';
  bool _sortMembersByName = false;
  String _permissionQuery = '';
  ServerSettingsTab? _activeTab;

  String? _selectedRoleId; // null => @everyone
  YapinRole? _draftRole;
  YapinRole? _selectedRoleOriginal;
  Map<String, dynamic> _draftEveryonePerms = <String, dynamic>{};
  late Map<String, dynamic> _savedEveryonePerms;
  bool _savingRole = false;
  String? _roleNotice;

  List<YapinServerInvite> _invites = const <YapinServerInvite>[];
  List<YapinServerBan> _bans = const <YapinServerBan>[];
  List<YapinServerTimeout> _timeouts = const <YapinServerTimeout>[];
  List<YapinAuditEntry> _auditEntries = const <YapinAuditEntry>[];
  List<Map<String, dynamic>> _trashItems = const <Map<String, dynamic>>[];
  bool _loadingTrash = false;
  List<YapinServerBot> _serverBots = const <YapinServerBot>[];
  bool _loadingBots = false;
  String? _botError;
  final Set<String> _savingBots = <String>{};
  bool _loadingInvites = false;
  bool _loadingBans = false;
  bool _loadingAudit = false;
  final Set<String> _requestedProfileIds = <String>{};

  @override
  void initState() {
    super.initState();
    final srv = widget.server;
    _draftEveryonePerms = Map<String, dynamic>.from(srv.everyonePerms);
    _savedEveryonePerms = Map<String, dynamic>.from(srv.everyonePerms);
    _activeTab = widget.initialTab;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final allowed = _allowedTabs(ref.read(workspaceControllerProvider));
      final chosen = (_activeTab != null && allowed.contains(_activeTab))
          ? _activeTab!
          : (allowed.isNotEmpty ? allowed.first : ServerSettingsTab.overview);
      setState(() => _activeTab = chosen);
      _loadTabData(chosen);
    });
  }

  @override
  void dispose() {
    _navSearchController.dispose();
    _memberSearchController.dispose();
    _vanityController.dispose();
    _roleNameController.dispose();
    _permissionSearchController.dispose();
    _roleColorController.dispose();
    super.dispose();
  }

  List<ServerSettingsTab> _allowedTabs(WorkspaceState state) {
    final sid = widget.server.id;
    final canManageServer = state.hasPermission(sid, 'manage_server');
    final canManageRoles = state.hasPermission(sid, 'manage_roles');
    final canKick = state.hasPermission(sid, 'kick_members');
    final canBan = state.hasPermission(sid, 'ban_members');
    final canTimeout = state.hasPermission(sid, 'timeout_members');
    final canNick = state.hasPermission(sid, 'manage_nicknames');
    final canInvite = state.hasPermission(sid, 'create_invite');
    final canAudit = state.hasPermission(sid, 'view_audit_log');

    return <ServerSettingsTab>[
      if (canManageServer) ServerSettingsTab.overview,
      if (canManageServer) ServerSettingsTab.lobby,
      if (canManageServer) ServerSettingsTab.automod,
      if (canManageServer) ServerSettingsTab.assets,
      if (canManageServer) ServerSettingsTab.stickers,
      if (canManageServer) ServerSettingsTab.trash,
      if (canManageServer) ServerSettingsTab.discovery,
      if (canManageServer &&
          canManageRoles &&
          (state.isDemo ||
              state.isFeatureFlagEnabled('server_onboarding', serverId: sid)))
        ServerSettingsTab.onboarding,
      if (canManageServer) ServerSettingsTab.bots,
      if (canManageRoles) ServerSettingsTab.roles,
      if (canManageRoles || canKick || canBan || canTimeout || canNick)
        ServerSettingsTab.members,
      if (canInvite || canManageServer) ServerSettingsTab.invites,
      if (canBan || canTimeout) ServerSettingsTab.bans,
      if (canManageServer || canAudit) ServerSettingsTab.auditLog,
    ];
  }

  Future<void> _loadTabData(ServerSettingsTab tab) async {
    final controller = ref.read(workspaceControllerProvider.notifier);
    final sid = widget.server.id;
    switch (tab) {
      case ServerSettingsTab.invites:
        setState(() => _loadingInvites = true);
        final list = await controller.fetchServerInvites(sid);
        if (!mounted) return;
        final vanity = list.where((i) => i.vanity).firstOrNull;
        setState(() {
          _invites = list;
          _loadingInvites = false;
          if (vanity != null && _vanityController.text.isEmpty) {
            _vanityController.text = vanity.code;
          }
        });
      case ServerSettingsTab.bans:
        setState(() => _loadingBans = true);
        final bans = await controller.fetchServerBans(sid);
        final timeouts = await controller.fetchServerTimeouts(sid);
        if (!mounted) return;
        setState(() {
          _bans = bans;
          _timeouts = timeouts;
          _loadingBans = false;
        });
      case ServerSettingsTab.auditLog:
        setState(() => _loadingAudit = true);
        final entries = await controller.fetchAuditLog(sid);
        if (!mounted) return;
        setState(() {
          _auditEntries = entries;
          _loadingAudit = false;
        });
      case ServerSettingsTab.bots:
        setState(() {
          _loadingBots = true;
          _botError = null;
        });
        List<YapinServerBot> bots;
        try {
          bots = await controller.fetchServerBots(sid);
        } on Object catch (error) {
          if (!mounted) return;
          setState(() {
            _botError = error.toString();
            _loadingBots = false;
          });
          return;
        }
        if (!mounted) return;
        setState(() {
          _serverBots = bots;
          _loadingBots = false;
        });
      case ServerSettingsTab.trash:
        setState(() => _loadingTrash = true);
        try {
          final items = await controller.fetchServerTrash(sid);
          if (!mounted) return;
          setState(() {
            _trashItems = items;
            _loadingTrash = false;
          });
        } on Object catch (error) {
          if (!mounted) return;
          setState(() => _loadingTrash = false);
          showPikoToast(
            context: context,
            message: error.toString(),
            variant: PikoToastVariant.danger,
          );
        }
      case ServerSettingsTab.overview:
      case ServerSettingsTab.lobby:
      case ServerSettingsTab.discovery:
      case ServerSettingsTab.onboarding:
      case ServerSettingsTab.roles:
      case ServerSettingsTab.members:
      case ServerSettingsTab.automod:
      case ServerSettingsTab.assets:
      case ServerSettingsTab.stickers:
        break;
    }
  }

  Future<bool> _confirmLeaveOnboarding() async {
    if (_activeTab != ServerSettingsTab.onboarding ||
        _onboardingKey.currentState?.hasChanges != true) {
      return true;
    }
    if (_onboardingKey.currentState?.saving == true || _confirmingOnboarding) {
      return false;
    }
    _confirmingOnboarding = true;
    final discard = await showPikoDialog<bool>(
      context: context,
      barrierLabel: 'Discard onboarding changes',
      builder: (dialogContext) => PikoDialog(
        title: 'Discard unsaved changes?',
        content: const Text('Your onboarding changes have not been saved.'),
        actions: [
          PikoButton(
            label: 'Cancel',
            variant: PikoButtonVariant.secondary,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          PikoButton(
            label: 'Discard',
            variant: PikoButtonVariant.danger,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    _confirmingOnboarding = false;
    return mounted && discard == true;
  }

  Future<void> _selectTab(ServerSettingsTab tab) async {
    if (_activeTab == tab) return;
    if (!await _confirmLeaveOnboarding()) return;
    if (!mounted) return;
    setState(() => _activeTab = tab);
    await _loadTabData(tab);
  }

  Future<void> _closeSettings() async {
    if (_closingSettings || ModalRoute.of(context)?.isCurrent != true) return;
    _closingSettings = true;
    if (!await _confirmLeaveOnboarding()) {
      _closingSettings = false;
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  void _selectRole(YapinRole? role) {
    setState(() {
      _roleNotice = null;
      _selectedRoleId = role?.id;
      _draftRole = role;
      _selectedRoleOriginal = role;
      if (role != null) {
        _roleNameController.text = role.name;
        _roleColorController.text = role.color ?? '#4E5CF6';
      }
    });
  }

  Future<bool> _confirmDiscardRoleChanges() async {
    if (_savingRole) return false;
    if (!_hasRoleChanges(_selectedRoleOriginal)) return true;
    final discard = await showPikoDialog<bool>(
      context: context,
      barrierLabel: 'Discard role changes',
      builder: (dialogContext) => PikoDialog(
        title: 'Discard unsaved changes?',
        content: const Text('Your changes to this role have not been saved.'),
        actions: <Widget>[
          PikoButton(
            label: 'Cancel',
            variant: PikoButtonVariant.secondary,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          PikoButton(
            label: 'Discard',
            variant: PikoButtonVariant.danger,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (!mounted || discard != true) return false;
    _resetRoleDraft();
    return true;
  }

  Future<void> _requestSelectRole(YapinRole? role) async {
    if (role?.id == _selectedRoleId) return;
    if (!await _confirmDiscardRoleChanges()) return;
    if (!mounted) return;
    _selectRole(role);
  }

  Future<void> _createRole() async {
    if (!await _confirmDiscardRoleChanges()) return;
    if (!mounted) return;
    final created = await ref
        .read(workspaceControllerProvider.notifier)
        .createRole(
          widget.server.id,
          name: 'New Role',
          color: '#60A5FA',
          position: 1,
        );
    if (!mounted || created == null) return;
    _selectRole(created);
    setState(() => _roleNotice = 'Created "${created.name}".');
  }

  Future<void> _saveRoleOrEveryone() async {
    if (_savingRole) return;
    setState(() {
      _savingRole = true;
      _roleNotice = null;
    });
    final controller = ref.read(workspaceControllerProvider.notifier);
    String? err;
    YapinRole? savedRole;
    Map<String, dynamic>? savedEveryonePerms;
    if (_selectedRoleId == null) {
      err = await controller.setEveryonePerms(
        widget.server.id,
        _draftEveryonePerms,
      );
      if (err == null) {
        savedEveryonePerms = Map<String, dynamic>.from(_draftEveryonePerms);
      }
    } else if (_draftRole != null) {
      final updated = _draftRole!.copyWith(
        name: _roleNameController.text.trim().isEmpty
            ? _draftRole!.name
            : _roleNameController.text.trim(),
        color: _roleColorController.text.trim(),
      );
      err = await controller.updateRole(updated);
      if (err == null) savedRole = updated;
    }
    if (!mounted) return;
    setState(() {
      if (savedEveryonePerms != null) {
        _savedEveryonePerms = savedEveryonePerms;
      }
      if (savedRole != null) {
        _draftRole = savedRole;
        _selectedRoleOriginal = savedRole;
      }
      _savingRole = false;
      _roleNotice = err ?? 'Saved.';
    });
  }

  bool _mapsEqual(Map<String, dynamic> a, Map<String, dynamic> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key) || b[entry.key] != entry.value) {
        return false;
      }
    }
    return true;
  }

  bool _hasRoleChanges(YapinRole? activeRole) {
    if (_selectedRoleId == null) {
      return !_mapsEqual(_draftEveryonePerms, _savedEveryonePerms);
    }
    final original = _selectedRoleOriginal ?? activeRole;
    if (original == null) return false;
    final draft = _draftRole ?? original;
    return _roleNameController.text.trim() != original.name ||
        _roleColorController.text.trim() != (original.color ?? '#4E5CF6') ||
        draft.auto != original.auto ||
        draft.mentionable != original.mentionable ||
        !_mapsEqual(draft.perms, original.perms);
  }

  void _resetRoleDraft() {
    setState(() {
      _roleNotice = null;
      if (_selectedRoleId == null) {
        _draftEveryonePerms = Map<String, dynamic>.from(_savedEveryonePerms);
      } else {
        final original = _selectedRoleOriginal;
        if (original != null) {
          _draftRole = original;
          _roleNameController.text = original.name;
          _roleColorController.text = original.color ?? '#4E5CF6';
        }
      }
    });
  }

  Future<void> _deleteSelectedRole() async {
    final role = _draftRole;
    if (role != null) await _deleteRole(role);
  }

  Future<void> _deleteRole(YapinRole role) async {
    final confirmed = await showPikoDialog<bool>(
      context: context,
      barrierLabel: 'Confirm role deletion',
      builder: (dialogContext) => PikoDialog(
        title: 'Delete role?',
        content: Text('Delete "${role.name}"? Members will lose this role.'),
        actions: <Widget>[
          PikoButton(
            label: 'Cancel',
            variant: PikoButtonVariant.secondary,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          PikoButton(
            label: 'Delete role',
            variant: PikoButtonVariant.danger,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final state = ref.read(workspaceControllerProvider);
    final current =
        (state.rolesByServer[widget.server.id] ?? const <YapinRole>[])
            .where((candidate) => candidate.id == role.id)
            .firstOrNull;
    if (current == null || !state.canManageRole(widget.server.id, current)) {
      setState(() => _roleNotice = 'This role can no longer be managed.');
      return;
    }
    final err = await ref
        .read(workspaceControllerProvider.notifier)
        .deleteRole(widget.server.id, role.id);
    if (!mounted) return;
    if (err == null) {
      if (_selectedRoleId == role.id) _selectRole(null);
      setState(() => _roleNotice = 'Deleted "${role.name}".');
    } else {
      setState(() => _roleNotice = err);
    }
  }

  Future<void> _moveRole(List<YapinRole> roles, int index, int delta) async {
    if (index < 0 || index >= roles.length) return;
    final state = ref.read(workspaceControllerProvider);
    final current = List<YapinRole>.from(
      state.rolesByServer[widget.server.id] ?? const <YapinRole>[],
    )..sort((a, b) => b.position.compareTo(a.position));
    final source = current.indexWhere((role) => role.id == roles[index].id);
    final target = source + delta;
    if (source < 0 ||
        target < 0 ||
        target >= current.length ||
        !state.canManageRole(widget.server.id, current[source]) ||
        !state.canManageRole(widget.server.id, current[target])) {
      return;
    }
    final ids = current.map((role) => role.id).toList();
    final moved = ids.removeAt(source);
    ids.insert(target, moved);
    final error = await ref
        .read(workspaceControllerProvider.notifier)
        .reorderRoles(widget.server.id, ids);
    if (!mounted) return;
    if (error != null) setState(() => _roleNotice = error);
  }

  void _openRoleMenu(
    YapinRole role,
    List<YapinRole> roles,
    int index,
    WorkspaceState state,
    Offset position,
  ) {
    final canEdit = state.canManageRole(widget.server.id, role);
    final canMoveUp =
        canEdit &&
        index > 0 &&
        state.canManageRole(widget.server.id, roles[index - 1]);
    final canMoveDown =
        canEdit &&
        index < roles.length - 1 &&
        state.canManageRole(widget.server.id, roles[index + 1]);
    showPikoPopoverMenu(
      context: context,
      position: position,
      width: 200,
      entries: <PikoMenuEntry>[
        PikoMenuEntry(
          label: canEdit ? 'Edit role' : 'View role',
          icon: LucideIcons.settings,
          onTap: () => _requestSelectRole(role),
        ),
        if (canMoveUp)
          PikoMenuEntry(
            label: 'Move up',
            icon: LucideIcons.arrowUp,
            onTap: () => _moveRole(roles, index, -1),
          ),
        if (canMoveDown)
          PikoMenuEntry(
            label: 'Move down',
            icon: LucideIcons.arrowDown,
            onTap: () => _moveRole(roles, index, 1),
          ),
        PikoMenuEntry(
          label: 'Copy role ID',
          icon: LucideIcons.copy,
          onTap: () => Clipboard.setData(ClipboardData(text: role.id)),
        ),
        if (canEdit) ...<PikoMenuEntry>[
          const PikoMenuEntry.divider(),
          PikoMenuEntry(
            label: 'Delete role',
            icon: LucideIcons.trash2,
            isDanger: true,
            onTap: () => _deleteRole(role),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final state = ref.watch(workspaceControllerProvider);
    final server =
        state.servers.where((s) => s.id == widget.server.id).firstOrNull ??
        widget.server;
    final allowedTabs = _allowedTabs(state);
    final visibleGroups = _serverSettingsGroups.entries
        .map(
          (entry) => MapEntry(
            entry.key,
            entry.value.where((tab) {
              if (!allowedTabs.contains(tab)) return false;
              if (_navQuery.isEmpty) return true;
              return tab.label.toLowerCase().contains(_navQuery) ||
                  entry.key.toLowerCase().contains(_navQuery);
            }).toList(),
          ),
        )
        .where((entry) => entry.value.isNotEmpty)
        .toList();
    final currentTab =
        _activeTab ??
        (allowedTabs.isNotEmpty
            ? allowedTabs.first
            : ServerSettingsTab.overview);

    final frame = PikoModalFrame(
      maxWidth: 920,
      maxHeight: 640,
      child: Row(
        children: <Widget>[
          // Left sidebar
          Container(
            width: 220,
            decoration: BoxDecoration(
              color: colors.sidebarBg,
              border: Border(right: BorderSide(color: colors.border)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 16, 14, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        server.name.toUpperCase(),
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 10),
                      PikoInput(
                        controller: _navSearchController,
                        isDense: true,
                        hintText: 'Search settings',
                        prefixIcon: LucideIcons.search,
                        onChanged: (v) =>
                            setState(() => _navQuery = v.trim().toLowerCase()),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    children: <Widget>[
                      for (final group in visibleGroups) ...<Widget>[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(9, 14, 8, 6),
                          child: Text(
                            group.key.toUpperCase(),
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: .6,
                            ),
                          ),
                        ),
                        for (final tab in group.value)
                          _SidebarTabTile(
                            tab: tab,
                            selected: currentTab == tab,
                            onTap: () => _selectTab(tab),
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Right pane
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: colors.border)),
                  ),
                  child: Row(
                    children: <Widget>[
                      Text(
                        currentTab.label,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      PikoIconButton(
                        icon: LucideIcons.x,
                        tooltip: 'Close',
                        shortcuts: const <String>['Esc'],
                        tooltipDirection: PikoTooltipDirection.bottom,
                        onPressed: _closeSettings,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    children: <Widget>[
                      Expanded(
                        child:
                            currentTab == ServerSettingsTab.members ||
                                currentTab == ServerSettingsTab.roles
                            ? Padding(
                                padding: const EdgeInsets.all(20),
                                child: currentTab == ServerSettingsTab.members
                                    ? _buildMembers(colors, state, server)
                                    : _buildRoles(colors, state, server),
                              )
                            : SingleChildScrollView(
                                padding: const EdgeInsets.all(20),
                                child: switch (currentTab) {
                                  ServerSettingsTab.overview =>
                                    ServerProfilePanel(serverId: server.id),
                                  ServerSettingsTab.lobby => ServerLobbyPanel(
                                    serverId: server.id,
                                  ),
                                  ServerSettingsTab.discovery =>
                                    ServerDiscoverySettingsPanel(
                                      serverId: server.id,
                                    ),
                                  ServerSettingsTab.onboarding =>
                                    ServerOnboardingPanel(
                                      key: _onboardingKey,
                                      server: server,
                                    ),
                                  ServerSettingsTab.roles =>
                                    const SizedBox.shrink(),
                                  ServerSettingsTab.members =>
                                    const SizedBox.shrink(),
                                  ServerSettingsTab.invites => _buildInvites(
                                    colors,
                                    state,
                                    server,
                                  ),
                                  ServerSettingsTab.bans => _buildBans(
                                    colors,
                                    state,
                                  ),
                                  ServerSettingsTab.auditLog => _buildAuditLog(
                                    colors,
                                    state,
                                  ),
                                  ServerSettingsTab.automod =>
                                    ServerAutoModPanel(serverId: server.id),
                                  ServerSettingsTab.assets => ServerAssetsPanel(
                                    key: const ValueKey<String>('emoji-assets'),
                                    serverId: server.id,
                                  ),
                                  ServerSettingsTab.stickers =>
                                    ServerAssetsPanel(
                                      key: const ValueKey<String>(
                                        'sticker-assets',
                                      ),
                                      serverId: server.id,
                                      stickers: true,
                                    ),
                                  ServerSettingsTab.trash => _buildTrash(
                                    colors,
                                  ),
                                  ServerSettingsTab.bots => _buildBots(state),
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return PopScope<Object?>(
      canPop: currentTab != ServerSettingsTab.onboarding,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && ModalRoute.of(context)?.isCurrent == true) {
          _closeSettings();
        }
      },
      child: frame,
    );
  }

  Widget _buildBots(WorkspaceState state) {
    final channels = state.channels
        .where(
          (channel) => channel.serverId == widget.server.id && !channel.isDm,
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        PikoBanner(
          variant: PikoBannerVariant.info,
          message: 'Built-in tools run as Yapin’ bots. They’re free to enable, and each one can be configured for this server.',
        ),
        const SizedBox(height: 16),
        if (_loadingBots) const Center(child: PikoSpinner()),
        if (_botError != null) ...<Widget>[
          PikoBanner(variant: PikoBannerVariant.danger, message: _botError!),
          const SizedBox(height: 12),
        ],
        for (final definition in _builtInBotCatalog) ...<Widget>[
          _BuiltInBotCard(
            definition: definition,
            value: _serverBots
                .where((bot) => bot.bot == definition.key)
                .firstOrNull,
            channels: channels,
            saving: _savingBots.contains(definition.key),
            onEnabledChanged: (enabled) => _updateServerBot(
              definition,
              enabled: enabled,
              state: state,
              channels: channels,
            ),
            onChannelChanged: (channelId) => _updateServerBot(
              definition,
              configChanges: <String, dynamic>{
                definition.channelConfigKey!: channelId,
              },
              state: state,
              channels: channels,
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Future<void> _updateServerBot(
    _BuiltInBotDefinition definition, {
    bool? enabled,
    Map<String, dynamic> configChanges = const <String, dynamic>{},
    required WorkspaceState state,
    required List<YapinChannel> channels,
  }) async {
    final previous = _serverBots
        .where((bot) => bot.bot == definition.key)
        .firstOrNull;
    final config = <String, dynamic>{...?previous?.config, ...configChanges};
    if (enabled == true && definition.channelConfigKey != null) {
      final channelKey = definition.channelConfigKey!;
      final currentChannel = (config[channelKey] ?? '').toString();
      if (currentChannel.isEmpty && channels.isNotEmpty) {
        final preferred = channels.where((channel) {
          final name = (channel.name ?? '').toLowerCase();
          return definition.channelHints.any(name.contains);
        }).firstOrNull;
        config[channelKey] = preferred?.id ?? channels.first.id;
      }
    }
    final next = YapinServerBot(
      bot: definition.key,
      enabled: enabled ?? previous?.enabled ?? false,
      config: config,
    );
    setState(() {
      _botError = null;
      _savingBots.add(definition.key);
      _serverBots = <YapinServerBot>[
        ..._serverBots.where((bot) => bot.bot != definition.key),
        next,
      ];
    });
    final error = await ref
        .read(workspaceControllerProvider.notifier)
        .setServerBot(widget.server.id, definition.key, next.enabled, config);
    if (!mounted) return;
    setState(() {
      _savingBots.remove(definition.key);
      if (error != null) {
        _botError = error;
        _serverBots = <YapinServerBot>[
          ..._serverBots.where((bot) => bot.bot != definition.key),
          ...?(previous == null ? null : <YapinServerBot>[previous]),
        ];
      }
    });
  }

  bool _matchesPermission(PermissionMeta permission) =>
      _permissionQuery.isEmpty ||
      permission.label.toLowerCase().contains(_permissionQuery) ||
      permission.description.toLowerCase().contains(_permissionQuery) ||
      permission.key.toLowerCase().contains(_permissionQuery);

  Widget _buildRoles(
    PikoColors colors,
    WorkspaceState state,
    YapinServer server,
  ) {
    final roles = List<YapinRole>.from(
      state.rolesByServer[server.id] ?? const <YapinRole>[],
    )..sort((a, b) => b.position.compareTo(a.position));
    final isEveryone = _selectedRoleId == null;
    final activeRole = isEveryone
        ? null
        : (roles.where((r) => r.id == _selectedRoleId).firstOrNull ??
              _draftRole);
    final canEditRole =
        isEveryone ||
        (activeRole != null && state.canManageRole(server.id, activeRole));
    final activePerms = isEveryone
        ? _draftEveryonePerms
        : (_draftRole?.perms ?? activeRole?.perms ?? const <String, dynamic>{});

    return LayoutBuilder(
      builder: (context, constraints) {
        final listWidth = ((constraints.maxWidth - 16) * 0.4).clamp(0.0, 196.0);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: listWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (listWidth < 120)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: PikoIconButton(
                        icon: LucideIcons.plus,
                        tooltip: 'New Role',
                        onPressed: _createRole,
                      ),
                    )
                  else
                    PikoButton(
                      label: 'New Role',
                      icon: LucideIcons.plus,
                      size: PikoButtonSize.sm,
                      expand: true,
                      onPressed: _createRole,
                    ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ListView.builder(
                      key: const ValueKey<String>('role-list-scroll'),
                      itemCount: roles.length + 1,
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: _RoleListTile(
                              label: '@everyone',
                              color: colors.textMuted,
                              selected: isEveryone,
                              onTap: () => _requestSelectRole(null),
                            ),
                          );
                        }
                        final i = index - 1;
                        return _RoleListTile(
                          label: roles[i].name,
                          color: parseHexColor(roles[i].color) ?? colors.accent,
                          selected: _selectedRoleId == roles[i].id,
                          onTap: () => _requestSelectRole(roles[i]),
                          onOpenMenu: (position) => _openRoleMenu(
                            roles[i],
                            roles,
                            i,
                            state,
                            position,
                          ),
                          onMoveUp:
                              listWidth >= 150 &&
                                  i > 0 &&
                                  state.canManageRole(server.id, roles[i]) &&
                                  state.canManageRole(server.id, roles[i - 1])
                              ? () => _moveRole(roles, i, -1)
                              : null,
                          onMoveDown:
                              listWidth >= 150 &&
                                  i < roles.length - 1 &&
                                  state.canManageRole(server.id, roles[i]) &&
                                  state.canManageRole(server.id, roles[i + 1])
                              ? () => _moveRole(roles, i, 1)
                              : null,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Text(
                        isEveryone ? '@everyone' : (activeRole?.name ?? 'Role'),
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (!isEveryone && activeRole != null)
                        PikoButton(
                          label: 'Copy role ID',
                          size: PikoButtonSize.sm,
                          variant: PikoButtonVariant.secondary,
                          onPressed: () => Clipboard.setData(
                            ClipboardData(text: activeRole.id),
                          ),
                        ),
                      if (!isEveryone && activeRole != null && canEditRole)
                        PikoButton(
                          label: 'Delete role',
                          size: PikoButtonSize.sm,
                          variant: PikoButtonVariant.danger,
                          onPressed: _savingRole ? null : _deleteSelectedRole,
                        ),
                    ],
                  ),
                  if (_roleNotice != null) ...<Widget>[
                    const SizedBox(height: 8),
                    Text(
                      _roleNotice!,
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  if (canEditRole && _hasRoleChanges(activeRole))
                    PikoUnsavedChangesBar(
                      message: 'Role changes are not saved',
                      saveLabel: 'Save',
                      loading: _savingRole,
                      onReset: _resetRoleDraft,
                      onSave: _saveRoleOrEveryone,
                    ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: SingleChildScrollView(
                      key: const ValueKey<String>('role-detail-scroll'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          if (!canEditRole)
                            const PikoBanner(
                              message: 'You can only manage roles below your highest role.',
                              variant: PikoBannerVariant.info,
                            )
                          else ...<Widget>[
                            if (!isEveryone && activeRole != null) ...<Widget>[
                              PikoInput(
                                label: 'Role name',
                                controller: _roleNameController,
                                onChanged: (_) =>
                                    setState(() => _roleNotice = null),
                              ),
                              const SizedBox(height: 12),
                              PikoColorField(
                                label: 'Role color',
                                value: _roleColorController.text,
                                swatches: _roleColorSwatches,
                                onChanged: (hex) => setState(() {
                                  _roleColorController.text = hex;
                                  _draftRole = (_draftRole ?? activeRole)
                                      .copyWith(color: hex);
                                  _roleNotice = null;
                                }),
                              ),
                              const SizedBox(height: 8),
                              PikoSettingTile(
                                compact: true,
                                title: 'Allow anyone to @mention this role',
                                trailing: PikoSwitch(
                                  value: (_draftRole ?? activeRole).mentionable,
                                  onChanged: (v) => setState(
                                    () =>
                                        _draftRole = (_draftRole ?? activeRole)
                                            .copyWith(mentionable: v),
                                  ),
                                ),
                              ),
                              PikoSettingTile(
                                compact: true,
                                title: 'Assign automatically to new members',
                                trailing: PikoSwitch(
                                  value: (_draftRole ?? activeRole).auto,
                                  onChanged: (v) => setState(
                                    () =>
                                        _draftRole = (_draftRole ?? activeRole)
                                            .copyWith(auto: v),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Divider(height: 1, color: colors.border),
                              const SizedBox(height: 14),
                            ],
                            PikoInput(
                              controller: _permissionSearchController,
                              hintText: 'Search permissions',
                              prefixIcon: LucideIcons.search,
                              isDense: true,
                              onChanged: (value) => setState(
                                () => _permissionQuery = value
                                    .trim()
                                    .toLowerCase(),
                              ),
                            ),
                            const SizedBox(height: 14),
                            if (_permissionQuery.isNotEmpty &&
                                !kPermissionGroups.any(
                                  (group) => group.permissions.any(
                                    (permission) =>
                                        _matchesPermission(permission),
                                  ),
                                ))
                              Text(
                                'No matching permissions',
                                style: TextStyle(color: colors.textMuted),
                              ),
                            for (final group in kPermissionGroups)
                              if (group.permissions.any(
                                _matchesPermission,
                              )) ...<Widget>[
                                Text(
                                  group.title.toUpperCase(),
                                  style: TextStyle(
                                    color: colors.textMuted,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                for (final perm in group.permissions.where(
                                  _matchesPermission,
                                ))
                                  PikoSettingTile(
                                    compact: true,
                                    danger: perm.dangerous,
                                    title: perm.label,
                                    description: perm.description,
                                    trailing: PikoSwitch(
                                      value: isEveryone
                                          ? (basicPerms.contains(perm.key)
                                                ? activePerms[perm.key] != false
                                                : activePerms[perm.key] == true)
                                          : activePerms[perm.key] == true,
                                      onChanged: (v) {
                                        setState(() {
                                          if (isEveryone) {
                                            _draftEveryonePerms =
                                                Map<String, dynamic>.from(
                                                  _draftEveryonePerms,
                                                )..[perm.key] = v;
                                          } else if (_draftRole != null ||
                                              activeRole != null) {
                                            final base =
                                                _draftRole ?? activeRole!;
                                            final nextPerms =
                                                Map<String, dynamic>.from(
                                                  base.perms,
                                                )..[perm.key] = v;
                                            _draftRole = base.copyWith(
                                              perms: nextPerms,
                                            );
                                          }
                                        });
                                      },
                                    ),
                                  ),
                                const SizedBox(height: 8),
                              ],
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildMembers(
    PikoColors colors,
    WorkspaceState state,
    YapinServer server,
  ) {
    final controller = ref.read(workspaceControllerProvider.notifier);
    final memberIds = state.membersByServer[server.id] ?? const <String>[];
    final roles = state.rolesByServer[server.id] ?? const <YapinRole>[];
    final canRoles = state.hasPermission(server.id, 'manage_roles');
    final canKick = state.hasPermission(server.id, 'kick_members');
    final canBan = state.hasPermission(server.id, 'ban_members');
    final canTimeout = state.hasPermission(server.id, 'timeout_members');

    final selectedRole = roles.any((role) => role.id == _memberRoleFilter)
        ? _memberRoleFilter
        : '';
    final filtered = memberIds.where((uid) {
      if (selectedRole.isNotEmpty &&
          !(state.memberRolesByServer[server.id]?[uid] ?? const <String>[])
              .contains(selectedRole)) {
        return false;
      }
      if (_memberQuery.isEmpty) return true;
      final p = state.profiles[uid];
      final nick = state.memberNicknames[server.id]?[uid] ?? '';
      return uid.toLowerCase().contains(_memberQuery) ||
          nick.toLowerCase().contains(_memberQuery) ||
          (p?.effectiveName.toLowerCase().contains(_memberQuery) ?? false) ||
          (p?.username.toLowerCase().contains(_memberQuery) ?? false);
    }).toList();
    if (_sortMembersByName) {
      String memberName(String id) =>
          (state.memberNicknames[server.id]?[id] ??
                  state.profiles[id]?.effectiveName ??
                  id)
              .toLowerCase();
      filtered.sort((a, b) {
        final order = memberName(a).compareTo(memberName(b));
        return order == 0 ? a.compareTo(b) : order;
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        PikoInput(
          controller: _memberSearchController,
          isDense: true,
          hintText: 'Search members',
          prefixIcon: LucideIcons.search,
          onChanged: (v) =>
              setState(() => _memberQuery = v.trim().toLowerCase()),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: <Widget>[
            PikoDropdown<String>(
              value: selectedRole,
              items: <String>['', ...roles.map((role) => role.id)],
              labelBuilder: (id) => id.isEmpty
                  ? 'All roles'
                  : roles.firstWhere((role) => role.id == id).name,
              onChanged: (id) => setState(() => _memberRoleFilter = id),
              width: 180,
            ),
            PikoDropdown<bool>(
              value: _sortMembersByName,
              items: const <bool>[false, true],
              labelBuilder: (byName) => byName ? 'Name A–Z' : 'Default order',
              onChanged: (value) => setState(() => _sortMembersByName = value),
              width: 160,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    'No matching members',
                    style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                  ),
                )
              : ListView.builder(
                  addAutomaticKeepAlives: false,
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final uid = filtered[index];
                    if (state.profiles[uid] == null &&
                        _requestedProfileIds.add(uid)) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (!mounted) return;
                        ref
                            .read(workspaceControllerProvider.notifier)
                            .ensureProfiles(<String>[uid]);
                      });
                    }
                    return Builder(
                      builder: (rowCtx) {
                        final profile = state.profiles[uid];
                        final nick = state.memberNicknames[server.id]?[uid];
                        final memberRoles = state.rolesForMember(
                          server.id,
                          uid,
                        );
                        final outranks = state.outranksMember(server.id, uid);
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: colors.composerBg,
                            borderRadius: BorderRadius.circular(PikoRadii.md),
                            border: Border.all(color: colors.border),
                          ),
                          child: Row(
                            children: <Widget>[
                              PikoAvatar(
                                initials: profile?.initials ?? '?',
                                imageUrl: YapinMediaUrlBuilder.resolve(
                                  'avatars',
                                  profile?.avatarPath,
                                ),
                                radius: 16,
                                tint: parseHexColor(profile?.accentColor),
                                decoration: profile?.avatarDeco,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      nick ?? profile?.effectiveName ?? uid,
                                      style: TextStyle(
                                        color: colors.textPrimary,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 4),
                                    Wrap(
                                      spacing: 4,
                                      runSpacing: 4,
                                      children: <Widget>[
                                        for (final role in memberRoles)
                                          PikoRolePill(
                                            name: role.name,
                                            color:
                                                parseHexColor(role.color) ??
                                                colors.accent,
                                          ),
                                        if (canRoles &&
                                            outranks &&
                                            roles.any(
                                              (role) => state.canManageRole(
                                                server.id,
                                                role,
                                              ),
                                            ))
                                          InkWell(
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                            onTap: () {
                                              final box =
                                                  rowCtx.findRenderObject()
                                                      as RenderBox?;
                                              final pos =
                                                  box?.localToGlobal(
                                                    Offset(
                                                      box.size.width - 200,
                                                      32,
                                                    ),
                                                  ) ??
                                                  const Offset(480, 260);
                                              final assignedIds = memberRoles
                                                  .map((r) => r.id)
                                                  .toSet();
                                              showPikoPopoverMenu(
                                                context: context,
                                                position: pos,
                                                width: 200,
                                                entries: <PikoMenuEntry>[
                                                  for (final role
                                                      in roles.where(
                                                        (role) =>
                                                            state.canManageRole(
                                                              server.id,
                                                              role,
                                                            ),
                                                      ))
                                                    PikoMenuEntry(
                                                      label: role.name,
                                                      checked: assignedIds
                                                          .contains(role.id),
                                                      onTap: () => controller
                                                          .toggleMemberRole(
                                                            server.id,
                                                            uid,
                                                            role.id,
                                                          ),
                                                    ),
                                                ],
                                              );
                                            },
                                            child: PikoBadgePill(
                                              label: '+ Role',
                                              backgroundColor:
                                                  colors.surfaceElevated,
                                              foregroundColor: colors.textMuted,
                                              borderColor: colors.borderStrong,
                                              compact: true,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              if (outranks && canTimeout)
                                PikoIconButton(
                                  icon: LucideIcons.timer,
                                  tooltip: 'Timeout 10 min',
                                  size: 28,
                                  iconSize: 15,
                                  onPressed: () => controller.timeoutMember(
                                    server.id,
                                    uid,
                                    minutes: 10,
                                  ),
                                ),
                              if (outranks && canKick)
                                PikoIconButton(
                                  icon: LucideIcons.userMinus,
                                  tooltip: 'Kick',
                                  danger: true,
                                  size: 28,
                                  iconSize: 15,
                                  onPressed: () =>
                                      controller.kickMember(server.id, uid),
                                ),
                              if (outranks && canBan)
                                PikoIconButton(
                                  icon: LucideIcons.gavel,
                                  tooltip: 'Ban',
                                  danger: true,
                                  size: 28,
                                  iconSize: 15,
                                  onPressed: () =>
                                      controller.banMember(server.id, uid),
                                ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildInvites(
    PikoColors colors,
    WorkspaceState state,
    YapinServer server,
  ) {
    final controller = ref.read(workspaceControllerProvider.notifier);
    final canManageServer = state.hasPermission(server.id, 'manage_server');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            PikoButton(
              label: 'Generate invite',
              icon: LucideIcons.link2,
              size: PikoButtonSize.sm,
              onPressed: () async {
                final inv = await controller.createServerInviteLink(server.id);
                if (inv != null && mounted) {
                  await _loadTabData(ServerSettingsTab.invites);
                }
              },
            ),
            if (canManageServer || server.joinApply)
              PikoButton(
                label: 'Skip-apply invite',
                variant: PikoButtonVariant.secondary,
                size: PikoButtonSize.sm,
                onPressed: () async {
                  final inv = await controller.createSkipApplyInvite(server.id);
                  if (inv != null && mounted) {
                    await _loadTabData(ServerSettingsTab.invites);
                  }
                },
              ),
          ],
        ),
        if (canManageServer) ...<Widget>[
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              Text(
                'yapin.gg/invite/',
                style: TextStyle(color: colors.textMuted, fontSize: 12.5),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: PikoInput(
                  controller: _vanityController,
                  isDense: true,
                  hintText: 'custom-code',
                ),
              ),
              const SizedBox(width: 8),
              PikoButton(
                label: 'Set vanity',
                variant: PikoButtonVariant.secondary,
                size: PikoButtonSize.sm,
                onPressed: () async {
                  final code = _vanityController.text.trim();
                  if (code.isEmpty) return;
                  final error = await controller.setVanityInvite(
                    server.id,
                    code,
                  );
                  if (!mounted) return;
                  if (error != null) {
                    showPikoToast(
                      context: context,
                      message: error,
                      variant: PikoToastVariant.danger,
                    );
                    return;
                  }
                  await _loadTabData(ServerSettingsTab.invites);
                },
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        if (_loadingInvites)
          const Center(child: PikoSpinner())
        else if (_invites.isEmpty)
          Text(
            'No active invites.',
            style: TextStyle(color: colors.textMuted, fontSize: 12.5),
          )
        else
          for (final inv in _invites)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: colors.composerBg,
                borderRadius: BorderRadius.circular(PikoRadii.sm),
                border: Border.all(color: colors.border),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Row(
                      children: <Widget>[
                        Text(
                          inv.code,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        if (inv.vanity) ...<Widget>[
                          const SizedBox(width: 6),
                          PikoBadgePill(
                            label: 'VANITY',
                            backgroundColor: colors.accentSoft,
                            foregroundColor: colors.accent,
                            compact: true,
                          ),
                        ],
                        if (inv.skipApply) ...<Widget>[
                          const SizedBox(width: 6),
                          PikoBadgePill(
                            label: 'SKIP APPLY',
                            backgroundColor: colors.online.withValues(
                              alpha: 0.16,
                            ),
                            foregroundColor: colors.online,
                            compact: true,
                          ),
                        ],
                      ],
                    ),
                  ),
                  Text(
                    '${inv.uses} uses',
                    style: TextStyle(color: colors.textMuted, fontSize: 11.5),
                  ),
                  const SizedBox(width: 8),
                  PikoIconButton(
                    icon: LucideIcons.copy,
                    tooltip: 'Copy URL',
                    size: 26,
                    iconSize: 14,
                    onPressed: () =>
                        Clipboard.setData(ClipboardData(text: inv.url)),
                  ),
                  PikoIconButton(
                    icon: LucideIcons.trash2,
                    tooltip: 'Revoke',
                    danger: true,
                    size: 26,
                    iconSize: 14,
                    onPressed: () async {
                      final error = await controller.deleteServerInvite(
                        inv.code,
                      );
                      if (!mounted) return;
                      if (error != null) {
                        showPikoToast(
                          context: context,
                          message: error,
                          variant: PikoToastVariant.danger,
                        );
                        return;
                      }
                      setState(
                        () => _invites = _invites
                            .where((i) => i.code != inv.code)
                            .toList(),
                      );
                    },
                  ),
                ],
              ),
            ),
      ],
    );
  }

  Widget _buildBans(PikoColors colors, WorkspaceState state) {
    final controller = ref.read(workspaceControllerProvider.notifier);
    if (_loadingBans) {
      return const Center(child: PikoSpinner());
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          'BANS (${_bans.length})',
          style: TextStyle(
            color: colors.textMuted,
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.4,
          ),
        ),
        const SizedBox(height: 8),
        if (_bans.isEmpty)
          Text(
            'No banned users.',
            style: TextStyle(color: colors.textMuted, fontSize: 12.5),
          )
        else
          for (final ban in _bans)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.composerBg,
                borderRadius: BorderRadius.circular(PikoRadii.sm),
                border: Border.all(color: colors.border),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          state.profiles[ban.userId]?.effectiveName ??
                              ban.userId,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (ban.reason != null && ban.reason!.isNotEmpty)
                          Text(
                            ban.reason!,
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 11.5,
                            ),
                          ),
                      ],
                    ),
                  ),
                  PikoButton(
                    label: 'Unban',
                    variant: PikoButtonVariant.secondary,
                    size: PikoButtonSize.sm,
                    onPressed: () async {
                      final error = await controller.unbanMember(
                        widget.server.id,
                        ban.userId,
                      );
                      if (!mounted) return;
                      if (error != null) {
                        showPikoToast(
                          context: context,
                          message: error,
                          variant: PikoToastVariant.danger,
                        );
                        return;
                      }
                      setState(
                        () => _bans = _bans
                            .where((b) => b.userId != ban.userId)
                            .toList(),
                      );
                    },
                  ),
                ],
              ),
            ),
        const SizedBox(height: 18),
        Text(
          'ACTIVE TIMEOUTS (${_timeouts.length})',
          style: TextStyle(
            color: colors.textMuted,
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.4,
          ),
        ),
        const SizedBox(height: 8),
        if (_timeouts.isEmpty)
          Text(
            'No active timeouts.',
            style: TextStyle(color: colors.textMuted, fontSize: 12.5),
          )
        else
          for (final t in _timeouts)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.composerBg,
                borderRadius: BorderRadius.circular(PikoRadii.sm),
                border: Border.all(color: colors.border),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          state.profiles[t.userId]?.effectiveName ?? t.userId,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          'Until ${formatMessageTimestamp(t.until)}'
                          '${t.reason != null ? ' · ${t.reason}' : ''}',
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PikoButton(
                    label: 'Clear timeout',
                    variant: PikoButtonVariant.secondary,
                    size: PikoButtonSize.sm,
                    onPressed: () async {
                      final error = await controller.timeoutMember(
                        widget.server.id,
                        t.userId,
                        minutes: 0,
                      );
                      if (!mounted) return;
                      if (error != null) {
                        showPikoToast(
                          context: context,
                          message: error,
                          variant: PikoToastVariant.danger,
                        );
                        return;
                      }
                      setState(
                        () => _timeouts = _timeouts
                            .where((x) => x.userId != t.userId)
                            .toList(),
                      );
                    },
                  ),
                ],
              ),
            ),
      ],
    );
  }

  Widget _buildAuditLog(PikoColors colors, WorkspaceState state) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'Recent moderation & configuration events',
                style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            PikoIconButton(
              icon: LucideIcons.rotateCw,
              tooltip: 'Refresh audit log',
              size: 28,
              iconSize: 16,
              onPressed: () => _loadTabData(ServerSettingsTab.auditLog),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_loadingAudit)
          const Center(child: PikoSpinner())
        else if (_auditEntries.isEmpty)
          Text(
            'No audit log entries yet.',
            style: TextStyle(color: colors.textMuted, fontSize: 12.5),
          )
        else
          for (final entry in _auditEntries)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.composerBg,
                borderRadius: BorderRadius.circular(PikoRadii.sm),
                border: Border.all(color: colors.border),
              ),
              child: Row(
                children: <Widget>[
                  PikoBadgePill(
                    label: entry.action.toUpperCase(),
                    backgroundColor: colors.accentSoft,
                    foregroundColor: colors.accent,
                    compact: true,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '${state.profiles[entry.actorId]?.effectiveName ?? entry.actorId}'
                          '${entry.targetId != null ? ' → ${state.profiles[entry.targetId]?.effectiveName ?? entry.targetId}' : ''}',
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (entry.details != null && entry.details!.isNotEmpty)
                          Text(
                            entry.details!,
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 11.5,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                  if (entry.createdAt != null)
                    Text(
                      formatMessageTimestamp(entry.createdAt!),
                      style: TextStyle(color: colors.textMuted, fontSize: 11),
                    ),
                ],
              ),
            ),
      ],
    );
  }

  Widget _buildTrash(PikoColors colors) {
    final controller = ref.read(workspaceControllerProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'Deleted channels, categories, threads, and roles can be restored during Yapin’s recovery window.',
                style: TextStyle(color: colors.textSecondary, fontSize: 12.5),
              ),
            ),
            PikoIconButton(
              icon: LucideIcons.rotateCw,
              tooltip: 'Refresh trash',
              size: 28,
              iconSize: 16,
              onPressed: () => _loadTabData(ServerSettingsTab.trash),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (_loadingTrash)
          const Center(child: PikoSpinner())
        else if (_trashItems.isEmpty)
          PikoBanner(
            message: 'Nothing in the trash for this server.',
            variant: PikoBannerVariant.info,
          )
        else
          for (final item in _trashItems)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: colors.surfaceElevated,
                border: Border.all(color: colors.border),
                borderRadius: BorderRadius.circular(PikoRadii.md),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    item['kind']?.toString() == 'role'
                        ? LucideIcons.shield
                        : LucideIcons.archiveRestore,
                    size: 16,
                    color: colors.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          item['name']?.toString() ??
                              item['label']?.toString() ??
                              'Deleted ${item['kind'] ?? 'item'}',
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${item['kind'] ?? 'Item'}${item['deleted_at'] == null ? '' : ' · ${item['deleted_at']}'}',
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PikoButton(
                    label: 'Restore',
                    size: PikoButtonSize.sm,
                    variant: PikoButtonVariant.secondary,
                    onPressed: item['id'] == null
                        ? null
                        : () async {
                            try {
                              await controller.restoreServerTrashItem(
                                item['id'].toString(),
                              );
                              if (!mounted) return;
                              setState(
                                () => _trashItems = _trashItems
                                    .where((row) => row['id'] != item['id'])
                                    .toList(),
                              );
                              showPikoToast(
                                context: context,
                                message: 'Item restored',
                                variant: PikoToastVariant.success,
                              );
                            } on Object catch (error) {
                              if (!mounted) return;
                              showPikoToast(
                                context: context,
                                message: error.toString(),
                                variant: PikoToastVariant.danger,
                              );
                            }
                          },
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

class _SidebarTabTile extends StatefulWidget {
  const _SidebarTabTile({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final ServerSettingsTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SidebarTabTile> createState() => _SidebarTabTileState();
}

class _SidebarTabTileState extends State<_SidebarTabTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: widget.selected
                ? colors.activeItemBg
                : (_hovered ? colors.hoverBg : Colors.transparent),
            borderRadius: BorderRadius.circular(PikoRadii.sm),
          ),
          child: Row(
            children: <Widget>[
              Icon(
                widget.tab.icon,
                size: 16,
                color: widget.selected
                    ? colors.textPrimary
                    : colors.textSecondary,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  widget.tab.label,
                  style: TextStyle(
                    color: widget.selected
                        ? colors.textPrimary
                        : colors.textSecondary,
                    fontSize: 13,
                    fontWeight: widget.selected
                        ? FontWeight.w600
                        : FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleListTile extends StatelessWidget {
  const _RoleListTile({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
    this.onMoveUp,
    this.onMoveDown,
    this.onOpenMenu,
  });

  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final ValueChanged<Offset>? onOpenMenu;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return InkWell(
      borderRadius: BorderRadius.circular(PikoRadii.sm),
      onTap: onTap,
      onSecondaryTapDown: onOpenMenu == null
          ? null
          : (details) => onOpenMenu!(details.globalPosition),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? colors.activeItemBg : Colors.transparent,
          borderRadius: BorderRadius.circular(PikoRadii.sm),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: selected ? colors.textPrimary : colors.textSecondary,
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (onOpenMenu != null)
              Builder(
                builder: (buttonContext) => PikoIconButton(
                  icon: LucideIcons.ellipsis,
                  tooltip: 'Role actions',
                  size: 22,
                  iconSize: 15,
                  onPressed: () {
                    final box = buttonContext.findRenderObject() as RenderBox?;
                    if (box != null) {
                      onOpenMenu!(
                        box.localToGlobal(Offset(0, box.size.height)),
                      );
                    }
                  },
                ),
              ),
            if (onMoveUp != null)
              PikoIconButton(
                icon: LucideIcons.arrowUp,
                tooltip: 'Move up',
                size: 22,
                iconSize: 13,
                onPressed: onMoveUp,
              ),
            if (onMoveDown != null)
              PikoIconButton(
                icon: LucideIcons.arrowDown,
                tooltip: 'Move down',
                size: 22,
                iconSize: 13,
                onPressed: onMoveDown,
              ),
          ],
        ),
      ),
    );
  }
}

class _BuiltInBotDefinition {
  const _BuiltInBotDefinition({
    required this.key,
    required this.name,
    required this.description,
    this.channelConfigKey,
    this.channelHints = const <String>[],
  });

  final String key;
  final String name;
  final String description;
  final String? channelConfigKey;
  final List<String> channelHints;
}

const List<_BuiltInBotDefinition> _builtInBotCatalog = <_BuiltInBotDefinition>[
  _BuiltInBotDefinition(
    key: 'wordle',
    name: 'Wordy',
    description: 'A daily word game, streaks, and a server leaderboard.',
    channelConfigKey: 'channel_id',
    channelHints: <String>['word', 'game', 'puzzle', 'play'],
  ),
  _BuiltInBotDefinition(
    key: 'welcome',
    name: 'Welcomer',
    description: 'Greets new members and can post a goodbye when they leave.',
    channelConfigKey: 'channel_id',
    channelHints: <String>['welcome', 'general', 'lobby'],
  ),
  _BuiltInBotDefinition(
    key: 'levels',
    name: 'Levels',
    description: 'Rewards chat activity and announces level-ups.',
    channelConfigKey: 'channel_id',
    channelHints: <String>['level', 'general', 'chat'],
  ),
  _BuiltInBotDefinition(
    key: 'helper',
    name: 'Helper',
    description: 'Quick games and utility commands. Nothing to set up.',
  ),
  _BuiltInBotDefinition(
    key: 'logger',
    name: 'Logger',
    description: 'Keeps a staff log of message and member events.',
    channelConfigKey: 'channel_id',
    channelHints: <String>['log', 'audit', 'staff', 'mod'],
  ),
  _BuiltInBotDefinition(
    key: 'starboard',
    name: 'Starboard',
    description: 'Collects the messages your community stars.',
    channelConfigKey: 'channel_id',
    channelHints: <String>['star', 'hall', 'highlight'],
  ),
  _BuiltInBotDefinition(
    key: 'giveaways',
    name: 'Giveaways',
    description: 'Run timed giveaways and choose winners fairly.',
  ),
  _BuiltInBotDefinition(
    key: 'tickets',
    name: 'Tickets',
    description: 'Give members a private place to contact your team.',
  ),
  _BuiltInBotDefinition(
    key: 'alerts',
    name: 'Alerts',
    description: 'Post creator video alerts to a channel you choose.',
    channelConfigKey: 'channel_id',
    channelHints: <String>['alert', 'video', 'creator', 'news'],
  ),
  _BuiltInBotDefinition(
    key: 'activities',
    name: 'Spark',
    description: 'Scheduled questions, trivia, polls, and community prompts.',
    channelConfigKey: 'channel_id',
    channelHints: <String>['activity', 'event', 'fun', 'general', 'chat'],
  ),
];

class _BuiltInBotCard extends StatelessWidget {
  const _BuiltInBotCard({
    required this.definition,
    required this.value,
    required this.channels,
    required this.saving,
    required this.onEnabledChanged,
    required this.onChannelChanged,
  });

  final _BuiltInBotDefinition definition;
  final YapinServerBot? value;
  final List<YapinChannel> channels;
  final bool saving;
  final ValueChanged<bool> onEnabledChanged;
  final ValueChanged<String> onChannelChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final enabled = value?.enabled ?? false;
    final channelKey = definition.channelConfigKey;
    final channelItems = <String>[
      '',
      for (final channel in channels) channel.id,
    ];
    final selectedChannel = (value?.config[channelKey] ?? '').toString();
    final dropdownValue = channelItems.contains(selectedChannel)
        ? selectedChannel
        : '';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(PikoRadii.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: colors.activeItemBg,
                  borderRadius: BorderRadius.circular(PikoRadii.sm),
                ),
                child: Icon(LucideIcons.bot, size: 20, color: colors.accent),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      definition.name,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Yapin’ bot · FREE',
                      style: TextStyle(color: colors.textMuted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              if (saving) const PikoSpinner(size: 16),
              const SizedBox(width: 8),
              PikoSwitch(
                value: enabled,
                onChanged: saving ? null : onEnabledChanged,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            definition.description,
            style: TextStyle(color: colors.textSecondary, fontSize: 12.5),
          ),
          if (enabled && channelKey != null) ...<Widget>[
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Bot channel',
                    style: TextStyle(color: colors.textSecondary, fontSize: 12),
                  ),
                ),
                PikoDropdown<String>(
                  value: dropdownValue,
                  items: channelItems,
                  width: 220,
                  enabled: !saving && channelItems.length > 1,
                  labelBuilder: (id) {
                    if (id.isEmpty) return 'Choose a channel';
                    return '#${channels.where((channel) => channel.id == id).firstOrNull?.name ?? 'channel'}';
                  },
                  onChanged: saving ? null : onChannelChanged,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
