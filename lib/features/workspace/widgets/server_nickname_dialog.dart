import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/server.dart';
import '../../../ui/piko_ui.dart';
import '../workspace_controller.dart';

class ServerNicknameDialog extends ConsumerStatefulWidget {
  const ServerNicknameDialog({super.key, required this.server});
  final YapinServer server;

  static Future<void> show(BuildContext context, YapinServer server) =>
      showPikoDialog<void>(
        context: context,
        barrierLabel: 'Change nickname',
        builder: (_) => ServerNicknameDialog(server: server),
      );

  @override
  ConsumerState<ServerNicknameDialog> createState() =>
      _ServerNicknameDialogState();
}

class _ServerNicknameDialogState extends ConsumerState<ServerNicknameDialog> {
  late final TextEditingController nickname;
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    final state = ref.read(workspaceControllerProvider);
    nickname = TextEditingController(
      text: state.memberNicknames[widget.server.id]?[state.currentUserId] ?? '',
    );
  }

  @override
  void dispose() {
    nickname.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    final state = ref.read(workspaceControllerProvider);
    if (!state.hasPermission(widget.server.id, 'change_nickname')) {
      setState(
        () => error = 'You do not have permission to change your nickname.',
      );
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    final result = await ref
        .read(workspaceControllerProvider.notifier)
        .setMemberNickname(
          widget.server.id,
          state.currentUserId,
          nickname.text.trim(),
        );
    if (!mounted) return;
    if (result == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        saving = false;
        error = result;
      });
    }
  }

  @override
  Widget build(BuildContext context) => PikoDialog(
    title: 'Change nickname',
    subtitle: 'Only shown in this server. Leave empty to use your usual name.',
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PikoInput(
          label: 'Nickname',
          controller: nickname,
          maxLength: 32,
          autofocus: true,
          onSubmitted: (_) => save(),
        ),
        if (error != null) ...[
          const SizedBox(height: 12),
          PikoBanner(message: error!, variant: PikoBannerVariant.danger),
        ],
      ],
    ),
    actions: [
      PikoButton(
        label: 'Cancel',
        variant: PikoButtonVariant.secondary,
        onPressed: saving ? null : () => Navigator.of(context).pop(),
      ),
      PikoButton(
        label: 'Save',
        loading: saving,
        onPressed: saving ? null : save,
      ),
    ],
  );
}
