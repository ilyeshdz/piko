import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/piko_ui.dart';

class CreateServerDialog extends StatefulWidget {
  const CreateServerDialog({super.key, required this.onCreate});

  final Future<bool> Function(String name, String description) onCreate;

  static Future<void> show({
    required BuildContext context,
    required Future<bool> Function(String name, String description) onCreate,
  }) => showPikoDialog<void>(
    context: context,
    barrierLabel: 'Create a server',
    builder: (_) => CreateServerDialog(onCreate: onCreate),
  );

  @override
  State<CreateServerDialog> createState() => _CreateServerDialogState();
}

class _CreateServerDialogState extends State<CreateServerDialog> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (name.isEmpty || name.length > 80 || _submitting) return;
    setState(() => _submitting = true);
    try {
      final created = await widget.onCreate(
        name,
        _descriptionController.text.trim(),
      );
      if (!mounted) return;
      if (created) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => PikoDialog(
    title: 'Create a server',
    subtitle: 'Give your community a name and a short introduction.',
    maxWidth: 480,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        PikoInput(
          controller: _nameController,
          label: 'Server name',
          hintText: 'e.g. Weekend Co-op',
          prefixIcon: LucideIcons.users,
          maxLength: 80,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 14),
        PikoInput(
          controller: _descriptionController,
          label: 'Description',
          hintText: 'What is this community about?',
          maxLength: 180,
          maxLines: 3,
          minLines: 2,
        ),
      ],
    ),
    actions: <Widget>[
      PikoButton(
        label: 'Cancel',
        size: PikoButtonSize.sm,
        variant: PikoButtonVariant.ghost,
        onPressed: _submitting ? null : () => Navigator.of(context).pop(),
      ),
      PikoButton(
        label: 'Create server',
        size: PikoButtonSize.sm,
        loading: _submitting,
        onPressed: _nameController.text.trim().isEmpty ? null : _submit,
      ),
    ],
  );
}
