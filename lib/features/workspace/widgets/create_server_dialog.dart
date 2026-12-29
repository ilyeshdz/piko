import 'dart:io';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/server_template.dart';
import '../../../core/platform/native_media_bridge.dart';
import '../../../ui/piko_ui.dart';

class CreateServerDialog extends StatefulWidget {
  const CreateServerDialog({
    super.key,
    required this.onCreate,
    required this.onJoin,
    this.mediaBridge,
  });

  final Future<bool> Function(
    String name,
    String description,
    YapinServerTemplate template,
    PickedLocalFile? iconFile,
  )
  onCreate;
  final Future<bool> Function(String invite) onJoin;
  final NativeMediaBridge? mediaBridge;

  static Future<void> show({
    required BuildContext context,
    required Future<bool> Function(
      String name,
      String description,
      YapinServerTemplate template,
      PickedLocalFile? iconFile,
    )
    onCreate,
    required Future<bool> Function(String invite) onJoin,
    NativeMediaBridge? mediaBridge,
  }) => showPikoDialog<void>(
    context: context,
    barrierLabel: 'Add a community',
    builder: (_) => CreateServerDialog(
      onCreate: onCreate,
      onJoin: onJoin,
      mediaBridge: mediaBridge,
    ),
  );

  @override
  State<CreateServerDialog> createState() => _CreateServerDialogState();
}

class _CreateServerDialogState extends State<CreateServerDialog> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _templateLinkController = TextEditingController();
  final TextEditingController _inviteController = TextEditingController();
  PickedLocalFile? _iconFile;
  YapinServerTemplate _template = YapinServerTemplate.blank;
  _CreateServerStep _step = _CreateServerStep.choose;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _templateLinkController.dispose();
    _inviteController.dispose();
    super.dispose();
  }

  Future<void> _pickIcon() async {
    final bridge = widget.mediaBridge;
    if (bridge == null) return;
    final files = await bridge.pickFiles();
    if (!mounted || files.isEmpty) return;
    if (!files.first.isImage) {
      setState(() => _error = 'Choose an image file for the server icon.');
      return;
    }
    setState(() {
      _iconFile = files.first;
      _error = null;
    });
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (name.isEmpty || name.length > 80 || _submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final created = await widget.onCreate(
        name,
        _descriptionController.text.trim(),
        _template,
        _iconFile,
      );
      if (!mounted) return;
      if (created) {
        Navigator.of(context).pop();
      } else {
        setState(() => _error = 'The server could not be created. Try again.');
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _error = 'Could not create the server: $error');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _join() async {
    final invite = _inviteController.text.trim();
    if (invite.isEmpty || _submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final joined = await widget.onJoin(invite);
      if (!mounted) return;
      if (joined) {
        Navigator.of(context).pop();
      } else {
        setState(
          () => _error =
              'Could not join with that invite. Check the link and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCreate = _step == _CreateServerStep.create;
    final isJoin = _step == _CreateServerStep.join;
    final title = switch (_step) {
      _CreateServerStep.choose => 'Add a community',
      _CreateServerStep.create => 'Create a community',
      _CreateServerStep.join => 'Join a community',
      _CreateServerStep.import => 'Import a Discord template',
    };
    final subtitle = switch (_step) {
      _CreateServerStep.choose =>
        'Create a new community or join an existing one.',
      _CreateServerStep.create =>
        'Create a community for you and your friends to chat.',
      _CreateServerStep.join => 'Enter an invite link to join a community.',
      _CreateServerStep.import => 'Bring a Discord server layout into Yapin.',
    };

    return PikoDialog(
      title: title,
      subtitle: subtitle,
      maxWidth: isCreate ? 620 : 500,
      maxHeight: 680,
      onClose: _submitting ? null : () => Navigator.of(context).maybePop(),
      content: switch (_step) {
        _CreateServerStep.choose => _buildChoices(context),
        _CreateServerStep.create => _buildCreateForm(context),
        _CreateServerStep.join => _buildJoinForm(context),
        _CreateServerStep.import => _buildImportForm(context),
      },
      actions: <Widget>[
        if (_step != _CreateServerStep.choose)
          PikoButton(
            label: 'Back',
            size: PikoButtonSize.sm,
            variant: PikoButtonVariant.secondary,
            onPressed: _submitting
                ? null
                : () => setState(() => _step = _CreateServerStep.choose),
          ),
        if (isCreate)
          PikoButton(
            label: 'Create community',
            size: PikoButtonSize.sm,
            loading: _submitting,
            onPressed: _nameController.text.trim().isEmpty ? null : _submit,
          ),
        if (isJoin)
          PikoButton(
            label: 'Join community',
            size: PikoButtonSize.sm,
            loading: _submitting,
            onPressed: _inviteController.text.trim().isEmpty ? null : _join,
          ),
        if (_step == _CreateServerStep.import)
          PikoButton(
            label: 'Preview template',
            size: PikoButtonSize.sm,
            onPressed: null,
          ),
      ],
    );
  }

  Widget _buildChoices(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Row(
        children: <Widget>[
          Expanded(
            child: _ChoiceTile(
              icon: LucideIcons.house,
              label: 'Create community',
              onTap: () => setState(() => _step = _CreateServerStep.create),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _ChoiceTile(
              icon: LucideIcons.link,
              label: 'Join community',
              onTap: () => setState(() => _step = _CreateServerStep.join),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      _ChoiceTile(
        icon: LucideIcons.download,
        label: 'Import Discord template',
        horizontal: true,
        onTap: () => setState(() => _step = _CreateServerStep.import),
      ),
    ],
  );

  Widget _buildCreateForm(BuildContext context) {
    final colors = context.pikoColors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Community icon',
          style: TextStyle(
            color: colors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Container(
              width: 64,
              height: 64,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: colors.surfaceElevated,
                border: Border.all(color: colors.borderStrong),
                borderRadius: BorderRadius.circular(32),
              ),
              child: _iconFile == null
                  ? Icon(LucideIcons.users, color: colors.textMuted)
                  : Image.file(
                      File(_iconFile!.path),
                      fit: BoxFit.cover,
                      cacheWidth: 128,
                      cacheHeight: 128,
                    ),
            ),
            const SizedBox(width: 12),
            PikoButton(
              label: _iconFile == null ? 'Upload icon' : 'Change icon',
              icon: LucideIcons.upload,
              size: PikoButtonSize.sm,
              variant: PikoButtonVariant.secondary,
              onPressed: widget.mediaBridge == null || _submitting
                  ? null
                  : _pickIcon,
            ),
          ],
        ),
        const SizedBox(height: 14),
        PikoInput(
          controller: _nameController,
          label: 'Community name',
          hintText: 'e.g. Weekend Co-op',
          prefixIcon: LucideIcons.users,
          maxLength: 80,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 12),
        PikoInput(
          controller: _descriptionController,
          label: 'Description (optional)',
          hintText: 'What is this community about?',
          maxLength: 180,
          maxLines: 2,
          minLines: 2,
        ),
        const SizedBox(height: 16),
        Text(
          'Pick a layout',
          style: TextStyle(
            color: colors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: YapinServerTemplate.values.map((template) {
            final selected = template == _template;
            return _TemplateChoice(
              template: template,
              selected: selected,
              onTap: () => setState(() => _template = template),
            );
          }).toList(),
        ),
        const SizedBox(height: 6),
        Text(
          _template.description,
          style: TextStyle(color: colors.textMuted, fontSize: 12),
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 12),
          PikoBanner(message: _error!, variant: PikoBannerVariant.danger),
        ],
      ],
    );
  }

  Widget _buildJoinForm(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      PikoInput(
        controller: _inviteController,
        label: 'Invite link',
        hintText: 'https://www.yapin.gg/invite/…',
        prefixIcon: LucideIcons.link,
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _join(),
      ),
      const SizedBox(height: 12),
      if (_error != null)
        PikoBanner(message: _error!, variant: PikoBannerVariant.danger),
    ],
  );

  Widget _buildImportForm(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      PikoInput(
        controller: _templateLinkController,
        label: 'Template link',
        hintText: 'discord.new/abc123',
        prefixIcon: LucideIcons.link,
      ),
      const SizedBox(height: 10),
      const PikoBanner(
        message: 'Discord template import needs a Discord connection and template import service. Neither is configured in this client yet.',
      ),
      const SizedBox(height: 8),
      Text(
        'In Discord, open Server Settings → Server Template and copy its link. Templates contain the server structure; they do not include messages or members.',
        style: TextStyle(
          color: context.pikoColors.textMuted,
          fontSize: 12,
          height: 1.4,
        ),
      ),
    ],
  );
}

enum _CreateServerStep { choose, create, join, import }

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.horizontal = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Semantics(
      button: true,
      label: label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: horizontal ? 88 : 154,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surfaceElevated,
              border: Border.all(color: colors.borderStrong),
              borderRadius: BorderRadius.circular(PikoRadii.lg),
            ),
            child: horizontal
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      _ChoiceIcon(icon: icon),
                      const SizedBox(width: 12),
                      Text(
                        label,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      _ChoiceIcon(icon: icon),
                      const SizedBox(height: 12),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w600,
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

class _ChoiceIcon extends StatelessWidget {
  const _ChoiceIcon({required this.icon});
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: 48,
    height: 48,
    decoration: BoxDecoration(
      color: context.pikoColors.accent,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Icon(icon, size: 23, color: Colors.white),
  );
}

class _TemplateChoice extends StatelessWidget {
  const _TemplateChoice({
    required this.template,
    required this.selected,
    required this.onTap,
  });

  final YapinServerTemplate template;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Semantics(
      button: true,
      selected: selected,
      label: '${template.label} layout: ${template.description}',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 132,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: selected ? colors.accentSoft : colors.surfaceElevated,
              border: Border.all(
                color: selected ? colors.accent : colors.border,
              ),
              borderRadius: BorderRadius.circular(PikoRadii.md),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  selected ? LucideIcons.circleCheck : LucideIcons.layoutGrid,
                  size: 15,
                  color: selected ? colors.accent : colors.textMuted,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    template.label,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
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
