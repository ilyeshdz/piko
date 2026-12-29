import 'dart:io';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/channel.dart';
import '../../../core/models/profile.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../core/platform/native_media_bridge.dart';
import '../../../ui/piko_ui.dart';
import 'message_formatters.dart';

/// Lightweight modal for managing an existing Group DM (rename, icon, members, leave).
class GroupSettingsDialog extends StatefulWidget {
  const GroupSettingsDialog({
    super.key,
    required this.channel,
    required this.currentUserId,
    required this.profiles,
    required this.onSave,
    required this.onRemoveMember,
    required this.onLeave,
    this.mediaBridge,
  });

  final YapinChannel channel;
  final String currentUserId;
  final Map<String, YapinProfile> profiles;
  final Future<String?> Function({
    required String channelId,
    String? name,
    PickedLocalFile? iconFile,
  })
  onSave;
  final Future<String?> Function(String channelId, String userId)
  onRemoveMember;
  final ValueChanged<String> onLeave;
  final NativeMediaBridge? mediaBridge;

  static Future<void> show({
    required BuildContext context,
    required YapinChannel channel,
    required String currentUserId,
    required Map<String, YapinProfile> profiles,
    required Future<String?> Function({
      required String channelId,
      String? name,
      PickedLocalFile? iconFile,
    })
    onSave,
    required Future<String?> Function(String channelId, String userId)
    onRemoveMember,
    required ValueChanged<String> onLeave,
    NativeMediaBridge? mediaBridge,
  }) {
    return showPikoDialog<void>(
      context: context,
      barrierLabel: 'Group settings',
      builder: (_) => GroupSettingsDialog(
        channel: channel,
        currentUserId: currentUserId,
        profiles: profiles,
        onSave: onSave,
        onRemoveMember: onRemoveMember,
        onLeave: onLeave,
        mediaBridge: mediaBridge,
      ),
    );
  }

  @override
  State<GroupSettingsDialog> createState() => _GroupSettingsDialogState();
}

class _GroupSettingsDialogState extends State<GroupSettingsDialog> {
  late final TextEditingController _nameController;
  PickedLocalFile? _iconFile;
  late List<String> _memberIds;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.channel.name ?? '');
    _memberIds = List<String>.from(widget.channel.memberIds);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickIcon() async {
    final bridge = widget.mediaBridge;
    if (bridge == null) return;
    final files = await bridge.pickFiles();
    if (!mounted || files.isEmpty) return;
    if (!files.first.isImage) {
      setState(() => _error = 'Please choose an image file.');
      return;
    }
    setState(() {
      _iconFile = files.first;
      _error = null;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final name = _nameController.text.trim();
    final err = await widget.onSave(
      channelId: widget.channel.id,
      name: name.isEmpty ? null : name,
      iconFile: _iconFile,
    );
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _saving = false;
        _error = err;
      });
      return;
    }
    Navigator.of(context).pop();
  }

  bool get _hasDraftChanges =>
      _nameController.text.trim() != (widget.channel.name ?? '').trim() ||
      _iconFile != null;

  void _resetDraft() {
    setState(() {
      _nameController.text = widget.channel.name ?? '';
      _iconFile = null;
      _error = null;
    });
  }

  Future<void> _remove(String uid) async {
    final err = await widget.onRemoveMember(widget.channel.id, uid);
    if (!mounted) return;
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() => _memberIds.remove(uid));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final existingIconUrl = YapinMediaUrlBuilder.resolve(
      'icons',
      widget.channel.iconPath,
    );

    return PikoDialog(
      title: 'Group settings',
      subtitle: '${_memberIds.length} members',
      maxWidth: 440,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              ClipOval(
                child: Container(
                  width: 56,
                  height: 56,
                  color: colors.composerBg,
                  alignment: Alignment.center,
                  child: _iconFile != null
                      ? Image.file(
                          File(_iconFile!.path),
                          width: 56,
                          height: 56,
                          cacheWidth: 168,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Icon(
                            LucideIcons.users,
                            size: 24,
                            color: colors.textMuted,
                          ),
                        )
                      : (existingIconUrl != null
                            ? PikoMediaImage(
                                url: existingIconUrl,
                                width: 56,
                                height: 56,
                                cacheWidth: 168,
                                fit: BoxFit.cover,
                                errorWidget: Icon(
                                  LucideIcons.users,
                                  size: 24,
                                  color: colors.textMuted,
                                ),
                              )
                            : Icon(
                                LucideIcons.users,
                                size: 24,
                                color: colors.textMuted,
                              )),
                ),
              ),
              const SizedBox(width: 12),
              PikoButton(
                label: 'Change icon',
                variant: PikoButtonVariant.secondary,
                size: PikoButtonSize.sm,
                icon: LucideIcons.image,
                onPressed: widget.mediaBridge == null ? null : _pickIcon,
              ),
            ],
          ),
          const SizedBox(height: 14),
          PikoSettingsField(
            label: 'Group name',
            child: PikoInput(
              controller: _nameController,
              hintText: 'Group name',
              maxLength: 60,
              onChanged: (_) => setState(() => _error = null),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'MEMBERS',
            style: TextStyle(
              color: colors.textMuted,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 6),
          for (final uid in _memberIds) ...<Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: <Widget>[
                  PikoAvatar(
                    initials: widget.profiles[uid]?.initials ?? '?',
                    imageUrl: YapinMediaUrlBuilder.resolve(
                      'avatars',
                      widget.profiles[uid]?.avatarPath,
                    ),
                    radius: 14,
                    tint: parseHexColor(widget.profiles[uid]?.accentColor),
                    cutoutColor: colors.surfaceElevated,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      widget.profiles[uid]?.effectiveName ?? uid,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (uid != widget.currentUserId)
                    PikoIconButton(
                      icon: LucideIcons.userMinus,
                      tooltip: 'Remove member',
                      danger: true,
                      size: 26,
                      iconSize: 14,
                      onPressed: () => _remove(uid),
                    ),
                ],
              ),
            ),
          ],
          if (_error != null) ...<Widget>[
            const SizedBox(height: 10),
            PikoBanner(message: _error!, variant: PikoBannerVariant.danger),
          ],
          if (_hasDraftChanges) ...<Widget>[
            const SizedBox(height: 12),
            PikoUnsavedChangesBar(
              onReset: _resetDraft,
              onSave: _save,
              loading: _saving,
              message: 'Group changes are not saved',
              saveLabel: 'Save',
            ),
          ],
        ],
      ),
      actions: <Widget>[
        PikoButton(
          label: 'Leave group',
          variant: PikoButtonVariant.danger,
          size: PikoButtonSize.sm,
          onPressed: () {
            Navigator.of(context).pop();
            widget.onLeave(widget.channel.id);
          },
        ),
      ],
    );
  }
}
