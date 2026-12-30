import 'package:material_ui/material_ui.dart';

import '../../../core/models/server.dart';
import '../../../ui/piko_ui.dart';

class ServerFolderDialog extends StatefulWidget {
  const ServerFolderDialog({
    super.key,
    required this.folder,
    required this.onSave,
  });

  final YapinServerFolder folder;
  final ValueChanged<YapinServerFolder> onSave;

  static Future<void> show({
    required BuildContext context,
    required YapinServerFolder folder,
    required ValueChanged<YapinServerFolder> onSave,
  }) => showPikoDialog<void>(
    context: context,
    barrierLabel: 'Edit group',
    builder: (_) => ServerFolderDialog(folder: folder, onSave: onSave),
  );

  @override
  State<ServerFolderDialog> createState() => _ServerFolderDialogState();
}

class _ServerFolderDialogState extends State<ServerFolderDialog> {
  late final TextEditingController _name;
  late String _color;

  static const _colors = <String>[
    '#5865F2',
    '#ED4245',
    '#F47B67',
    '#FAA61A',
    '#57F287',
    '#3BA55C',
    '#00AFF4',
    '#EB459E',
    '#9B59B6',
    '#747F8D',
  ];

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.folder.name ?? 'Folder');
    _color = widget.folder.color ?? _colors.first;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    widget.onSave(widget.folder.copyWith(name: name, color: _color));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => PikoDialog(
    title: 'Edit group',
    subtitle: 'Choose a name and color for this server group.',
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PikoInput(
          label: 'Group name',
          controller: _name,
          autofocus: true,
          maxLength: 32,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: 16),
        PikoColorField(
          label: 'Group color',
          value: _color,
          swatches: _colors,
          onChanged: (value) => setState(() => _color = value),
        ),
      ],
    ),
    actions: [
      PikoButton(
        label: 'Cancel',
        variant: PikoButtonVariant.secondary,
        onPressed: () => Navigator.of(context).pop(),
      ),
      PikoButton(
        label: 'Save changes',
        onPressed: _name.text.trim().isEmpty ? null : _save,
      ),
    ],
  );
}
