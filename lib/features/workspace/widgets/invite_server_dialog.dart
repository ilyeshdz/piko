import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../ui/piko_ui.dart';
import '../workspace_controller.dart';
import '../workspace_state.dart';
import 'message_formatters.dart';

/// Interactive dialog for inviting friends/DM contacts, generating links,
/// creating skip-apply invites, editing vanity URL, and managing active invites.
class InviteServerDialog extends ConsumerStatefulWidget {
  const InviteServerDialog({
    super.key,
    required this.server,
  });

  final YapinServer server;

  static Future<void> show({
    required BuildContext context,
    required YapinServer server,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.62),
      builder: (_) => InviteServerDialog(server: server),
    );
  }

  @override
  ConsumerState<InviteServerDialog> createState() => _InviteServerDialogState();
}

class _InviteServerDialogState extends ConsumerState<InviteServerDialog> {
  final _searchController = TextEditingController();
  final _vanityController = TextEditingController();
  final Set<String> _sentUserIds = <String>{};
  List<YapinServerInvite> _invites = const <YapinServerInvite>[];
  String? _primaryUrl;
  bool _loadingInvites = true;
  bool _busy = false;
  bool _copiedPrimary = false;
  String? _vanityError;
  String? _vanitySaved;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _loadInvites();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _vanityController.dispose();
    super.dispose();
  }

  Future<void> _loadInvites() async {
    final controller = ref.read(workspaceControllerProvider.notifier);
    final list = await controller.fetchServerInvites(widget.server.id);
    if (!mounted) return;
    final vanity = list.where((i) => i.vanity).firstOrNull;
    setState(() {
      _invites = list;
      _loadingInvites = false;
      if (vanity != null && _vanityController.text.isEmpty) {
        _vanityController.text = vanity.code;
      }
      _primaryUrl ??= list.isNotEmpty ? list.first.url : null;
    });
  }

  Future<String?> _ensureInviteUrl() async {
    if (_primaryUrl != null && _primaryUrl!.isNotEmpty) return _primaryUrl;
    final inv = await ref
        .read(workspaceControllerProvider.notifier)
        .createServerInviteLink(widget.server.id);
    if (!mounted || inv == null) return null;
    setState(() {
      _primaryUrl = inv.url;
      _invites = <YapinServerInvite>[
        inv,
        ..._invites.where((i) => i.code != inv.code),
      ];
    });
    return inv.url;
  }

  Future<void> _generateNewLink() async {
    if (_busy) return;
    setState(() => _busy = true);
    final inv = await ref
        .read(workspaceControllerProvider.notifier)
        .createServerInviteLink(widget.server.id);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (inv != null) {
        _primaryUrl = inv.url;
        _invites = <YapinServerInvite>[
          inv,
          ..._invites.where((i) => i.code != inv.code),
        ];
      }
    });
    if (inv != null) {
      await Clipboard.setData(ClipboardData(text: inv.url));
      if (mounted) setState(() => _copiedPrimary = true);
    }
  }

  Future<void> _createSkipApply() async {
    if (_busy) return;
    setState(() => _busy = true);
    final inv = await ref
        .read(workspaceControllerProvider.notifier)
        .createSkipApplyInvite(widget.server.id);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (inv != null) {
        _primaryUrl = inv.url;
        _invites = <YapinServerInvite>[
          inv,
          ..._invites.where((i) => i.code != inv.code),
        ];
      }
    });
    if (inv != null) {
      await Clipboard.setData(ClipboardData(text: inv.url));
      if (mounted) setState(() => _copiedPrimary = true);
    }
  }

  Future<void> _saveVanity() async {
    final code = _vanityController.text.trim();
    if (code.isEmpty) return;
    setState(() {
      _vanityError = null;
      _vanitySaved = null;
    });
    final err = await ref
        .read(workspaceControllerProvider.notifier)
        .setVanityInvite(widget.server.id, code);
    if (!mounted) return;
    if (err != null) {
      setState(() => _vanityError = err);
      return;
    }
    setState(() => _vanitySaved = 'Vanity URL updated.');
    await _loadInvites();
  }

  Future<void> _revoke(String code) async {
    final err = await ref
        .read(workspaceControllerProvider.notifier)
        .deleteServerInvite(code);
    if (!mounted || err != null) return;
    setState(() {
      _invites = _invites.where((i) => i.code != code).toList();
      if (_primaryUrl != null && _primaryUrl!.endsWith('/$code')) {
        _primaryUrl = _invites.isNotEmpty ? _invites.first.url : null;
      }
    });
  }

  Future<void> _inviteUser(String userId) async {
    final url = await _ensureInviteUrl();
    if (!mounted || url == null) return;
    await ref
        .read(workspaceControllerProvider.notifier)
        .sendDirectMessage(userId, url);
    if (!mounted) return;
    setState(() => _sentUserIds.add(userId));
  }

  List<String> _contactIds(WorkspaceState state) {
    final ids = <String>{};
    for (final dm in state.dmChannels) {
      for (final uid in dm.memberIds) {
        if (uid != state.currentUserId) ids.add(uid);
      }
    }
    return ids.where((id) {
      if (_query.isEmpty) return true;
      final p = state.profiles[id];
      return (p?.effectiveName.toLowerCase().contains(_query) ?? false) ||
          (p?.username.toLowerCase().contains(_query) ?? false);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final state = ref.watch(workspaceControllerProvider);
    final server = state.servers
            .where((s) => s.id == widget.server.id)
            .firstOrNull ??
        widget.server;
    final canManageServer = state.hasPermission(server.id, 'manage_server');
    final canSkipApply = canManageServer || server.joinApply;
    final contacts = _contactIds(state);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: PikoPopoverSurface(
        width: 520,
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 620),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Invite friends to ${server.name}',
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Send a link directly or configure server invites.',
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PikoIconButton(
                      icon: Icons.close_rounded,
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                PikoInput(
                  controller: _searchController,
                  isDense: true,
                  hintText: 'Search contacts',
                  prefixIcon: Icons.search_rounded,
                  onChanged: (v) =>
                      setState(() => _query = v.trim().toLowerCase()),
                ),
                const SizedBox(height: 10),
                if (contacts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      _query.isEmpty
                          ? 'No DM contacts yet. Share the invite link below.'
                          : 'No contacts matching "$_query".',
                      style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 160),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: contacts.length,
                      itemBuilder: (context, idx) {
                        final uid = contacts[idx];
                        final profile = state.profiles[uid];
                        final sent = _sentUserIds.contains(uid);
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: <Widget>[
                              PikoAvatar(
                                initials: profile?.initials ?? '?',
                                imageUrl: YapinMediaUrlBuilder.resolve(
                                  'avatars',
                                  profile?.avatarPath,
                                ),
                                radius: 15,
                                tint: parseHexColor(profile?.accentColor),
                                decoration: profile?.avatarDeco,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  profile?.effectiveName ?? uid,
                                  style: TextStyle(
                                    color: colors.textPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              PikoButton(
                                label: sent ? 'Sent' : 'Invite',
                                size: PikoButtonSize.sm,
                                variant: sent
                                    ? PikoButtonVariant.secondary
                                    : PikoButtonVariant.primary,
                                onPressed: sent ? null : () => _inviteUser(uid),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 14),
                Divider(height: 1, color: colors.border),
                const SizedBox(height: 14),
                Text(
                  'INVITE LINK',
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: colors.composerBg,
                          borderRadius: BorderRadius.circular(PikoRadii.sm),
                          border: Border.all(color: colors.border),
                        ),
                        child: Text(
                          _primaryUrl ?? 'Click Generate to create a link',
                          style: TextStyle(
                            color: _primaryUrl != null
                                ? colors.textPrimary
                                : colors.textMuted,
                            fontSize: 12.5,
                            fontFamily: 'monospace',
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    PikoButton(
                      label: _copiedPrimary ? 'Copied!' : 'Copy',
                      size: PikoButtonSize.sm,
                      onPressed: () async {
                        final url = await _ensureInviteUrl();
                        if (url == null) return;
                        await Clipboard.setData(ClipboardData(text: url));
                        if (mounted) setState(() => _copiedPrimary = true);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: <Widget>[
                    PikoButton(
                      label: 'Generate new link',
                      icon: Icons.add_link_rounded,
                      variant: PikoButtonVariant.secondary,
                      size: PikoButtonSize.sm,
                      loading: _busy,
                      onPressed: _busy ? null : _generateNewLink,
                    ),
                    if (canSkipApply)
                      PikoButton(
                        label: 'Skip-apply invite',
                        icon: Icons.verified_user_outlined,
                        variant: PikoButtonVariant.ghost,
                        size: PikoButtonSize.sm,
                        onPressed: _busy ? null : _createSkipApply,
                      ),
                  ],
                ),
                if (canManageServer) ...<Widget>[
                  const SizedBox(height: 16),
                  Text(
                    'VANITY URL',
                    style: TextStyle(
                      color: colors.textMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: <Widget>[
                      Text(
                        'yapin.gg/invite/',
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: PikoInput(
                          controller: _vanityController,
                          isDense: true,
                          hintText: 'custom-code',
                        ),
                      ),
                      const SizedBox(width: 8),
                      PikoButton(
                        label: 'Save',
                        variant: PikoButtonVariant.secondary,
                        size: PikoButtonSize.sm,
                        onPressed: _saveVanity,
                      ),
                    ],
                  ),
                  if (_vanityError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(
                        _vanityError!,
                        style: TextStyle(color: colors.danger, fontSize: 11.5),
                      ),
                    ),
                  if (_vanitySaved != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(
                        _vanitySaved!,
                        style: TextStyle(color: colors.online, fontSize: 11.5),
                      ),
                    ),
                ],
                const SizedBox(height: 16),
                Text(
                  'ACTIVE INVITES',
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 6),
                if (_loadingInvites)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  )
                else if (_invites.isEmpty)
                  Text(
                    'No active invites yet.',
                    style: TextStyle(color: colors.textMuted, fontSize: 12),
                  )
                else
                  for (final inv in _invites.take(8))
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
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
                                Flexible(
                                  child: Text(
                                    inv.code,
                                    style: TextStyle(
                                      color: colors.textPrimary,
                                      fontSize: 12.5,
                                      fontFamily: 'monospace',
                                      fontWeight: FontWeight.w600,
                                    ),
                                    overflow: TextOverflow.ellipsis,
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
                                    backgroundColor:
                                        colors.online.withValues(alpha: 0.16),
                                    foregroundColor: colors.online,
                                    compact: true,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Text(
                            '${inv.uses} uses',
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(width: 6),
                          PikoIconButton(
                            icon: Icons.copy_rounded,
                            tooltip: 'Copy invite URL',
                            size: 26,
                            iconSize: 14,
                            onPressed: () =>
                                Clipboard.setData(ClipboardData(text: inv.url)),
                          ),
                          if (canManageServer ||
                              inv.createdBy == state.currentUserId)
                            PikoIconButton(
                              icon: Icons.delete_outline_rounded,
                              tooltip: 'Revoke invite',
                              danger: true,
                              size: 26,
                              iconSize: 14,
                              onPressed: () => _revoke(inv.code),
                            ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
