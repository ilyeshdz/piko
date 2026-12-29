import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/server.dart';
import '../../../ui/piko_ui.dart';

/// Server settings dialog available to server owners and administrators.
class ServerSettingsDialog extends StatefulWidget {
  const ServerSettingsDialog({
    super.key,
    required this.server,
    required this.onSave,
    required this.onGenerateInvite,
  });

  final YapinServer server;
  final Future<String?> Function(String name, String description) onSave;
  final Future<String?> Function() onGenerateInvite;

  static Future<void> show({
    required BuildContext context,
    required YapinServer server,
    required Future<String?> Function(String name, String description) onSave,
    required Future<String?> Function() onGenerateInvite,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (_) => ServerSettingsDialog(
        server: server,
        onSave: onSave,
        onGenerateInvite: onGenerateInvite,
      ),
    );
  }

  @override
  State<ServerSettingsDialog> createState() => _ServerSettingsDialogState();
}

class _ServerSettingsDialogState extends State<ServerSettingsDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _descController;
  bool _saving = false;
  bool _saved = false;
  String? _error;
  String? _inviteUrl;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.server.name);
    _descController = TextEditingController(text: widget.server.description);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
      _saved = false;
    });
    final err = await widget.onSave(
      _nameController.text.trim(),
      _descController.text.trim(),
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = err;
      _saved = err == null;
    });
  }

  Future<void> _invite() async {
    final url = await widget.onGenerateInvite();
    if (!mounted || url == null) return;
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) {
      setState(() => _inviteUrl = url);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: PikoPopoverSurface(
        width: 480,
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Server Settings — ${widget.server.name}',
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                PikoIconButton(
                  icon: Icons.close_rounded,
                  tooltip: 'Close',
                  tooltipDirection: PikoTooltipDirection.bottom,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 16),
            PikoInput(
              label: 'Server name',
              controller: _nameController,
            ),
            const SizedBox(height: 12),
            PikoInput(
              label: 'Description',
              controller: _descController,
              maxLines: 3,
              minLines: 2,
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: colors.danger, fontSize: 12),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                PikoButton(
                  label: _saved ? 'Saved!' : 'Save changes',
                  icon: _saved ? Icons.check_rounded : Icons.save_outlined,
                  loading: _saving,
                  onPressed: _saving ? null : _save,
                ),
                const SizedBox(width: 10),
                PikoButton(
                  label: _inviteUrl != null ? 'Invite copied!' : 'Copy invite',
                  variant: PikoButtonVariant.secondary,
                  icon: Icons.link_rounded,
                  onPressed: _invite,
                ),
              ],
            ),
            if (_inviteUrl != null) ...<Widget>[
              const SizedBox(height: 10),
              SelectableText(
                _inviteUrl!,
                style: TextStyle(
                  color: colors.textSecondary,
                  fontSize: 12,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
