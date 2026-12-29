import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/profile.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../ui/piko_ui.dart';
import '../workspace_state.dart';
import 'message_formatters.dart';

enum _FriendsTab { online, all, pending, blocked, add }

/// Full Friends hub supporting Online, All, Pending requests, Blocked users,
/// and Add Friend inside the DM workspace view.
class FriendsPane extends StatefulWidget {
  const FriendsPane({
    super.key,
    required this.state,
    required this.onOpenDm,
    required this.onOpenProfile,
    required this.onSendFriendRequest,
    required this.onRespondFriendRequest,
    required this.onRemoveFriend,
    required this.onToggleBlock,
    required this.onCreateGroup,
  });

  final WorkspaceState state;
  final ValueChanged<String> onOpenDm;
  final void Function(String userId, Offset anchor) onOpenProfile;
  final Future<String?> Function(String username, {String? note})
  onSendFriendRequest;
  final void Function(String userId, {required bool accept})
  onRespondFriendRequest;
  final ValueChanged<String> onRemoveFriend;
  final ValueChanged<String> onToggleBlock;
  final VoidCallback onCreateGroup;

  @override
  State<FriendsPane> createState() => _FriendsPaneState();
}

class _FriendsPaneState extends State<FriendsPane> {
  _FriendsTab _tab = _FriendsTab.online;
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  bool _sending = false;
  String? _feedbackMessage;
  bool _feedbackIsError = false;

  @override
  void dispose() {
    _searchController.dispose();
    _usernameController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submitAddFriend() async {
    final target = _usernameController.text.trim();
    if (target.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _feedbackMessage = null;
      _feedbackIsError = false;
    });
    final note = _noteController.text.trim();
    final err = await widget.onSendFriendRequest(
      target,
      note: note.isEmpty ? null : note,
    );
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (err == null) {
        _feedbackMessage = 'Friend request sent to @$target.';
        _feedbackIsError = false;
        _usernameController.clear();
        _noteController.clear();
      } else {
        _feedbackMessage = err;
        _feedbackIsError = true;
      }
    });
  }

  List<String> _filteredIds(List<String> ids) {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return ids;
    return ids.where((id) {
      final p = widget.state.profiles[id];
      if (p == null) return id.toLowerCase().contains(query);
      return p.effectiveName.toLowerCase().contains(query) ||
          p.username.toLowerCase().contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final incomingCount = widget.state.pendingFriendRequestCount;

    return ColoredBox(
      color: colors.chatBg,
      child: Column(
        children: <Widget>[
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.border)),
            ),
            child: Row(
              children: <Widget>[
                Icon(LucideIcons.users, size: 18, color: colors.textMuted),
                const SizedBox(width: 8),
                Text(
                  'Friends',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  width: 1,
                  height: 18,
                  color: colors.border,
                ),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        _FriendTabChip(
                          label: 'Online',
                          selected: _tab == _FriendsTab.online,
                          onTap: () =>
                              setState(() => _tab = _FriendsTab.online),
                        ),
                        const SizedBox(width: 6),
                        _FriendTabChip(
                          label: 'All',
                          selected: _tab == _FriendsTab.all,
                          onTap: () => setState(() => _tab = _FriendsTab.all),
                        ),
                        const SizedBox(width: 6),
                        _FriendTabChip(
                          label: 'Pending',
                          badgeCount: incomingCount,
                          selected: _tab == _FriendsTab.pending,
                          onTap: () =>
                              setState(() => _tab = _FriendsTab.pending),
                        ),
                        const SizedBox(width: 6),
                        _FriendTabChip(
                          label: 'Blocked',
                          selected: _tab == _FriendsTab.blocked,
                          onTap: () =>
                              setState(() => _tab = _FriendsTab.blocked),
                        ),
                        const SizedBox(width: 10),
                        PikoButton(
                          label: 'Add Friend',
                          size: PikoButtonSize.sm,
                          pill: true,
                          variant: _tab == _FriendsTab.add
                              ? PikoButtonVariant.secondary
                              : PikoButtonVariant.primary,
                          onPressed: () =>
                              setState(() => _tab = _FriendsTab.add),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                PikoIconButton(
                  icon: LucideIcons.userPlus,
                  tooltip: 'Create a group',
                  tooltipDirection: PikoTooltipDirection.bottom,
                  size: 30,
                  iconSize: 17,
                  onPressed: widget.onCreateGroup,
                ),
              ],
            ),
          ),
          Expanded(
            child: _tab == _FriendsTab.add
                ? _buildAddFriendView(colors)
                : _buildListView(colors),
          ),
        ],
      ),
    );
  }

  Widget _buildAddFriendView(PikoColors colors) {
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'ADD FRIEND',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                "You can add friends with their Yapin' username.",
                style: TextStyle(color: colors.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 16),
              PikoInput(
                controller: _usernameController,
                hintText: 'Enter a username (e.g. alex)',
                prefixIcon: LucideIcons.atSign,
                onSubmitted: (_) => _submitAddFriend(),
              ),
              const SizedBox(height: 10),
              PikoInput(
                controller: _noteController,
                hintText: 'Optional note',
                maxLength: 140,
                onSubmitted: (_) => _submitAddFriend(),
              ),
              const SizedBox(height: 14),
              if (_feedbackMessage != null) ...<Widget>[
                PikoBanner(
                  message: _feedbackMessage!,
                  variant: _feedbackIsError
                      ? PikoBannerVariant.danger
                      : PikoBannerVariant.success,
                  onDismiss: () => setState(() => _feedbackMessage = null),
                ),
                const SizedBox(height: 12),
              ],
              PikoButton(
                label: 'Send Friend Request',
                loading: _sending,
                onPressed: _submitAddFriend,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildListView(PikoColors colors) {
    final state = widget.state;
    final List<String> primaryIds;
    final String heading;
    final String emptyMessage;
    List<String> secondaryIds = const <String>[];

    switch (_tab) {
      case _FriendsTab.online:
        primaryIds = _filteredIds(
          state.acceptedFriendIds.where((id) {
            final st = state.presenceByUser[id] ?? 'off';
            return st == 'online' || st == 'idle' || st == 'dnd';
          }).toList(),
        );
        heading = 'ONLINE — ${primaryIds.length}';
        emptyMessage = 'No friends are online right now.';
      case _FriendsTab.all:
        primaryIds = _filteredIds(state.acceptedFriendIds);
        heading = 'ALL FRIENDS — ${primaryIds.length}';
        emptyMessage = 'No friends yet. Try sending a friend request!';
      case _FriendsTab.pending:
        primaryIds = _filteredIds(state.incomingFriendRequestIds);
        secondaryIds = _filteredIds(state.outgoingFriendRequestIds);
        heading = 'INCOMING — ${primaryIds.length}';
        emptyMessage = 'No pending friend requests.';
      case _FriendsTab.blocked:
        primaryIds = _filteredIds(state.blockedUserIds.toList());
        heading = 'BLOCKED — ${primaryIds.length}';
        emptyMessage = 'You have not blocked anyone.';
      case _FriendsTab.add:
        return const SizedBox.shrink();
    }

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: PikoInput(
            controller: _searchController,
            hintText: 'Search',
            prefixIcon: LucideIcons.search,
            onChanged: (_) => setState(() {}),
          ),
        ),
        Expanded(
          child: (primaryIds.isEmpty && secondaryIds.isEmpty)
              ? Center(
                  child: Text(
                    emptyMessage,
                    style: TextStyle(color: colors.textMuted, fontSize: 13.5),
                  ),
                )
              : () {
                  final items = <Widget Function(BuildContext)>[
                    if (primaryIds.isNotEmpty || _tab != _FriendsTab.pending)
                      (_) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          heading,
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    for (final uid in primaryIds)
                      (_) => _FriendRow(
                        userId: uid,
                        profile: state.profiles[uid],
                        presence: state.presenceByUser[uid] ?? 'off',
                        subtitle: switch (_tab) {
                          _FriendsTab.pending => 'Incoming friend request',
                          _FriendsTab.blocked => 'Blocked',
                          _ => colors.presenceLabel(
                            state.presenceByUser[uid] ?? 'off',
                          ),
                        },
                        onTap: (pos) => widget.onOpenProfile(uid, pos),
                        trailing: _buildTrailingActions(uid),
                      ),
                    if (_tab == _FriendsTab.pending &&
                        secondaryIds.isNotEmpty) ...[
                      (_) => Padding(
                        padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
                        child: Text(
                          'OUTGOING — ${secondaryIds.length}',
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      for (final uid in secondaryIds)
                        (_) => _FriendRow(
                          userId: uid,
                          profile: state.profiles[uid],
                          presence: state.presenceByUser[uid] ?? 'off',
                          subtitle: 'Outgoing friend request',
                          onTap: (pos) => widget.onOpenProfile(uid, pos),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              PikoIconButton(
                                icon: LucideIcons.x,
                                tooltip: 'Cancel request',
                                danger: true,
                                size: 32,
                                iconSize: 16,
                                onPressed: () => widget.onRespondFriendRequest(
                                  uid,
                                  accept: false,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ];
                  return ListView.builder(
                    addAutomaticKeepAlives: false,
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                    itemCount: items.length,
                    itemBuilder: (context, index) => items[index](context),
                  );
                }(),
        ),
      ],
    );
  }

  Widget _buildTrailingActions(String uid) {
    switch (_tab) {
      case _FriendsTab.online:
      case _FriendsTab.all:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            PikoIconButton(
              icon: LucideIcons.messageCircle,
              tooltip: 'Message',
              size: 32,
              iconSize: 16,
              onPressed: () => widget.onOpenDm(uid),
            ),
            const SizedBox(width: 4),
            Builder(
              builder: (btnCtx) => PikoIconButton(
                icon: LucideIcons.ellipsisVertical,
                tooltip: 'More',
                size: 32,
                iconSize: 16,
                onPressed: () {
                  final box = btnCtx.findRenderObject() as RenderBox?;
                  final pos = box != null
                      ? box.localToGlobal(Offset(0, box.size.height))
                      : Offset.zero;
                  showPikoPopoverMenu(
                    context: context,
                    position: pos,
                    width: 190,
                    entries: <PikoMenuEntry>[
                      PikoMenuEntry(
                        label: 'Message',
                        icon: LucideIcons.messageCircle,
                        onTap: () => widget.onOpenDm(uid),
                      ),
                      const PikoMenuEntry.divider(),
                      PikoMenuEntry(
                        label: 'Remove friend',
                        icon: LucideIcons.userMinus,
                        isDanger: true,
                        onTap: () => widget.onRemoveFriend(uid),
                      ),
                      PikoMenuEntry(
                        label: 'Block user',
                        icon: LucideIcons.ban,
                        isDanger: true,
                        onTap: () => widget.onToggleBlock(uid),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        );
      case _FriendsTab.pending:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            PikoIconButton(
              icon: LucideIcons.check,
              tooltip: 'Accept',
              size: 32,
              iconSize: 16,
              onPressed: () => widget.onRespondFriendRequest(uid, accept: true),
            ),
            const SizedBox(width: 4),
            PikoIconButton(
              icon: LucideIcons.x,
              tooltip: 'Ignore',
              danger: true,
              size: 32,
              iconSize: 16,
              onPressed: () =>
                  widget.onRespondFriendRequest(uid, accept: false),
            ),
          ],
        );
      case _FriendsTab.blocked:
        return PikoButton(
          label: 'Unblock',
          variant: PikoButtonVariant.secondary,
          size: PikoButtonSize.sm,
          onPressed: () => widget.onToggleBlock(uid),
        );
      case _FriendsTab.add:
        return const SizedBox.shrink();
    }
  }
}

class _FriendTabChip extends StatelessWidget {
  const _FriendTabChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: PikoMotion.fast,
          curve: PikoMotion.curve,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? colors.activeItemBg : Colors.transparent,
            borderRadius: BorderRadius.circular(PikoRadii.sm),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                label,
                style: TextStyle(
                  color: selected ? colors.textPrimary : colors.textSecondary,
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              if (badgeCount > 0) ...<Widget>[
                const SizedBox(width: 6),
                PikoUnreadBadge(count: badgeCount),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _FriendRow extends StatefulWidget {
  const _FriendRow({
    required this.userId,
    required this.profile,
    required this.presence,
    required this.subtitle,
    required this.onTap,
    required this.trailing,
  });

  final String userId;
  final YapinProfile? profile;
  final String presence;
  final String subtitle;
  final ValueChanged<Offset> onTap;
  final Widget trailing;

  @override
  State<_FriendRow> createState() => _FriendRowState();
}

class _FriendRowState extends State<_FriendRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final p = widget.profile;
    final name = p?.effectiveName ?? widget.userId;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => widget.onTap(d.globalPosition),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: _hovered ? colors.hoverBg : Colors.transparent,
            borderRadius: BorderRadius.circular(PikoRadii.md),
            border: Border(top: BorderSide(color: colors.border)),
          ),
          child: Row(
            children: <Widget>[
              PikoAvatar(
                initials: p?.initials ?? '?',
                imageUrl: YapinMediaUrlBuilder.resolve(
                  'avatars',
                  p?.avatarPath,
                ),
                radius: 17,
                tint: parseHexColor(p?.accentColor),
                decoration: p?.avatarDeco,
                presenceStatus: widget.presence,
                cutoutColor: _hovered ? colors.hoverBg : colors.chatBg,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: PikoStyledName(
                            text: name,
                            nameStyle: p?.nameStyle,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (p != null &&
                            p.username.isNotEmpty &&
                            p.effectiveName.toLowerCase() !=
                                p.username.toLowerCase()) ...<Widget>[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              '@${p.username}',
                              style: TextStyle(
                                color: colors.textMuted,
                                fontSize: 12,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      widget.subtitle,
                      style: TextStyle(color: colors.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              widget.trailing,
            ],
          ),
        ),
      ),
    );
  }
}
