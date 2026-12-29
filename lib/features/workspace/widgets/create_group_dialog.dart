import 'dart:io';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/profile.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../core/platform/native_media_bridge.dart';
import '../../../ui/piko_ui.dart';
import 'message_formatters.dart';

/// 2-step dialog to create a Group DM (or add friends to an existing group).
class CreateGroupDialog extends StatefulWidget {
  const CreateGroupDialog({
    super.key,
    required this.friendIds,
    required this.profiles,
    required this.presenceByUser,
    required this.maxMembers,
    required this.onCreate,
    this.mediaBridge,
    this.existingMemberIds = const <String>{},
    this.titleOverride,
    this.submitLabelOverride,
    this.skipStepTwo = false,
  });

  final List<String> friendIds;
  final Map<String, YapinProfile> profiles;
  final Map<String, String> presenceByUser;
  final int maxMembers;
  final Future<String?> Function({
    required List<String> memberIds,
    String? name,
    PickedLocalFile? iconFile,
  })
  onCreate;
  final NativeMediaBridge? mediaBridge;
  final Set<String> existingMemberIds;
  final String? titleOverride;
  final String? submitLabelOverride;
  final bool skipStepTwo;

  static Future<void> show({
    required BuildContext context,
    required List<String> friendIds,
    required Map<String, YapinProfile> profiles,
    required Map<String, String> presenceByUser,
    required int maxMembers,
    required Future<String?> Function({
      required List<String> memberIds,
      String? name,
      PickedLocalFile? iconFile,
    })
    onCreate,
    NativeMediaBridge? mediaBridge,
    Set<String> existingMemberIds = const <String>{},
    String? titleOverride,
    String? submitLabelOverride,
    bool skipStepTwo = false,
  }) {
    return showPikoDialog<void>(
      context: context,
      barrierLabel: titleOverride ?? 'Create a group',
      builder: (_) => CreateGroupDialog(
        friendIds: friendIds,
        profiles: profiles,
        presenceByUser: presenceByUser,
        maxMembers: maxMembers,
        onCreate: onCreate,
        mediaBridge: mediaBridge,
        existingMemberIds: existingMemberIds,
        titleOverride: titleOverride,
        submitLabelOverride: submitLabelOverride,
        skipStepTwo: skipStepTwo,
      ),
    );
  }

  @override
  State<CreateGroupDialog> createState() => _CreateGroupDialogState();
}

class _CreateGroupDialogState extends State<CreateGroupDialog> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final List<String> _selectedIds = <String>[];
  PickedLocalFile? _iconFile;
  int _step = 0;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _searchController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  void _toggle(String uid) {
    setState(() {
      _error = null;
      if (_selectedIds.contains(uid)) {
        _selectedIds.remove(uid);
      } else if (_selectedIds.length < widget.maxMembers) {
        _selectedIds.add(uid);
      } else {
        _error = 'You can pick up to ${widget.maxMembers} friends.';
      }
    });
  }

  Future<void> _pickIcon() async {
    final bridge = widget.mediaBridge;
    if (bridge == null) return;
    final files = await bridge.pickFiles();
    if (!mounted || files.isEmpty) return;
    final first = files.first;
    if (!first.isImage) {
      setState(() => _error = 'Please choose an image file.');
      return;
    }
    setState(() {
      _iconFile = first;
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_selectedIds.isEmpty || _submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final name = _nameController.text.trim();
    final err = await widget.onCreate(
      memberIds: List<String>.unmodifiable(_selectedIds),
      name: name.isEmpty ? null : name,
      iconFile: _iconFile,
    );
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _submitting = false;
        _error = err;
      });
      return;
    }
    Navigator.of(context).pop();
  }

  List<String> _visibleFriends() {
    final q = _searchController.text.trim().toLowerCase();
    final eligible = widget.friendIds
        .where((id) => !widget.existingMemberIds.contains(id))
        .toList();
    if (q.isEmpty) return eligible;
    return eligible.where((id) {
      final p = widget.profiles[id];
      if (p == null) return id.toLowerCase().contains(q);
      return p.effectiveName.toLowerCase().contains(q) ||
          p.username.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final isStepOne = _step == 0 || widget.skipStepTwo;
    final title = isStepOne
        ? (widget.titleOverride ?? 'Create a group')
        : 'Customize your group';
    final subtitle = isStepOne
        ? "Pick who's in it (up to ${widget.maxMembers} friends)."
        : 'Give your group a name and icon, or create it right away.';

    return PikoDialog(
      title: title,
      subtitle: subtitle,
      maxWidth: 460,
      scrollable: false,
      content: isStepOne ? _buildStepOne(colors) : _buildStepTwo(colors),
      actions: isStepOne
          ? <Widget>[
              PikoButton(
                label: 'Cancel',
                variant: PikoButtonVariant.ghost,
                size: PikoButtonSize.sm,
                onPressed: () => Navigator.of(context).pop(),
              ),
              PikoButton(
                label: widget.skipStepTwo
                    ? (widget.submitLabelOverride ?? 'Add members')
                    : 'Next',
                size: PikoButtonSize.sm,
                loading: _submitting,
                onPressed: _selectedIds.isEmpty
                    ? null
                    : (widget.skipStepTwo
                          ? _submit
                          : () => setState(() => _step = 1)),
              ),
            ]
          : <Widget>[
              PikoButton(
                label: 'Back',
                variant: PikoButtonVariant.ghost,
                size: PikoButtonSize.sm,
                onPressed: _submitting ? null : () => setState(() => _step = 0),
              ),
              PikoButton(
                label: widget.submitLabelOverride ?? 'Create group',
                size: PikoButtonSize.sm,
                loading: _submitting,
                onPressed: _submit,
              ),
            ],
    );
  }

  Widget _buildStepOne(PikoColors colors) {
    final friends = _visibleFriends();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        PikoInput(
          controller: _searchController,
          hintText: 'Search friends',
          prefixIcon: LucideIcons.search,
          onChanged: (_) => setState(() {}),
        ),
        if (_selectedIds.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final uid in _selectedIds)
                _SelectedFriendChip(
                  profile: widget.profiles[uid],
                  fallbackLabel: uid,
                  onRemove: () => _toggle(uid),
                ),
            ],
          ),
        ],
        if (_error != null) ...<Widget>[
          const SizedBox(height: 10),
          PikoBanner(message: _error!, variant: PikoBannerVariant.danger),
        ],
        const SizedBox(height: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280),
          child: friends.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No matching friends found.',
                      style: TextStyle(color: colors.textMuted, fontSize: 13),
                    ),
                  ),
                )
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: friends.length,
                  itemBuilder: (context, index) {
                    final uid = friends[index];
                    final profile = widget.profiles[uid];
                    final checked = _selectedIds.contains(uid);
                    return _SelectableFriendRow(
                      userId: uid,
                      profile: profile,
                      presence: widget.presenceByUser[uid] ?? 'off',
                      checked: checked,
                      onTap: () => _toggle(uid),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildStepTwo(PikoColors colors) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            ClipOval(
              child: Container(
                width: 64,
                height: 64,
                color: colors.composerBg,
                alignment: Alignment.center,
                child: _iconFile != null
                    ? Image.file(
                        File(_iconFile!.path),
                        width: 64,
                        height: 64,
                        cacheWidth: 192,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Icon(
                          LucideIcons.users,
                          size: 26,
                          color: colors.textMuted,
                        ),
                      )
                    : Icon(
                        LucideIcons.users,
                        size: 26,
                        color: colors.textMuted,
                      ),
              ),
            ),
            const SizedBox(width: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                PikoButton(
                  label: _iconFile == null ? 'Choose icon' : 'Change icon',
                  variant: PikoButtonVariant.secondary,
                  size: PikoButtonSize.sm,
                  icon: LucideIcons.image,
                  onPressed: widget.mediaBridge == null ? null : _pickIcon,
                ),
                if (_iconFile != null) ...<Widget>[
                  const SizedBox(height: 6),
                  PikoButton(
                    label: 'Remove',
                    variant: PikoButtonVariant.ghost,
                    size: PikoButtonSize.sm,
                    onPressed: () => setState(() => _iconFile = null),
                  ),
                ],
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        PikoSettingsField(
          label: 'Group name',
          child: PikoInput(
            controller: _nameController,
            hintText: 'Group name (optional)',
            maxLength: 60,
            onSubmitted: (_) => _submit(),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '${_selectedIds.length} friend${_selectedIds.length == 1 ? '' : 's'} selected',
          style: TextStyle(color: colors.textMuted, fontSize: 12),
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 10),
          PikoBanner(message: _error!, variant: PikoBannerVariant.danger),
        ],
      ],
    );
  }
}

class _SelectedFriendChip extends StatelessWidget {
  const _SelectedFriendChip({
    required this.profile,
    required this.fallbackLabel,
    required this.onRemove,
  });

  final YapinProfile? profile;
  final String fallbackLabel;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final label = profile?.effectiveName ?? fallbackLabel;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onRemove,
        child: Container(
          padding: const EdgeInsets.fromLTRB(4, 3, 8, 3),
          decoration: BoxDecoration(
            color: colors.activeItemBg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: colors.borderStrong),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              PikoAvatar(
                initials: profile?.initials ?? '?',
                imageUrl: YapinMediaUrlBuilder.resolve(
                  'avatars',
                  profile?.avatarPath,
                ),
                radius: 9,
                tint: parseHexColor(profile?.accentColor),
                cutoutColor: colors.activeItemBg,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 5),
              Icon(LucideIcons.x, size: 12, color: colors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectableFriendRow extends StatefulWidget {
  const _SelectableFriendRow({
    required this.userId,
    required this.profile,
    required this.presence,
    required this.checked,
    required this.onTap,
  });

  final String userId;
  final YapinProfile? profile;
  final String presence;
  final bool checked;
  final VoidCallback onTap;

  @override
  State<_SelectableFriendRow> createState() => _SelectableFriendRowState();
}

class _SelectableFriendRowState extends State<_SelectableFriendRow> {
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
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: _hovered || widget.checked
                ? colors.hoverBg
                : Colors.transparent,
            borderRadius: BorderRadius.circular(PikoRadii.sm),
          ),
          child: Row(
            children: <Widget>[
              PikoAvatar(
                initials: p?.initials ?? '?',
                imageUrl: YapinMediaUrlBuilder.resolve(
                  'avatars',
                  p?.avatarPath,
                ),
                radius: 16,
                tint: parseHexColor(p?.accentColor),
                decoration: p?.avatarDeco,
                presenceStatus: widget.presence,
                cutoutColor: _hovered || widget.checked
                    ? colors.hoverBg
                    : colors.surfaceElevated,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Row(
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
              ),
              const SizedBox(width: 8),
              PikoCheckbox(
                value: widget.checked,
                onChanged: (_) => widget.onTap(),
                semanticLabel: 'Select $name',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
