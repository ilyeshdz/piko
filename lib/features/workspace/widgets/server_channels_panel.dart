import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/channel.dart';
import '../../../ui/piko_ui.dart';
import '../workspace_controller.dart';

class ServerChannelsPanel extends ConsumerStatefulWidget {
  const ServerChannelsPanel({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<ServerChannelsPanel> createState() =>
      _ServerChannelsPanelState();
}

class _ServerChannelsPanelState extends ConsumerState<ServerChannelsPanel> {
  final _name = TextEditingController();
  final _categoryName = TextEditingController();
  String _kind = 'text';
  String? _editingCategoryId;
  bool _creating = false;

  @override
  void dispose() {
    _name.dispose();
    _categoryName.dispose();
    super.dispose();
  }

  Future<void> _create({required bool category}) async {
    final name = _name.text.trim();
    if (name.isEmpty || _creating) return;
    setState(() => _creating = true);
    try {
      final controller = ref.read(workspaceControllerProvider.notifier);
      if (category) {
        await controller.createServerCategory(widget.serverId, name);
      } else {
        await controller.createServerChannel(
          widget.serverId,
          name: name,
          kind: _kind,
        );
      }
      await controller.refreshServerChannels(widget.serverId);
      if (!mounted) return;
      _name.clear();
      showPikoToast(
        context: context,
        message: category ? 'Category created' : 'Channel created',
        variant: PikoToastVariant.success,
      );
    } on Object catch (error) {
      if (!mounted) return;
      showPikoToast(
        context: context,
        message: error.toString(),
        variant: PikoToastVariant.danger,
      );
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _renameCategory(String id) async {
    final name = _categoryName.text.trim();
    if (name.isEmpty) return;
    try {
      final controller = ref.read(workspaceControllerProvider.notifier);
      await controller.renameServerCategory(id, name);
      await controller.refreshServerChannels(widget.serverId);
      if (!mounted) return;
      setState(() => _editingCategoryId = null);
      showPikoToast(
        context: context,
        message: 'Category renamed',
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
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final state = ref.watch(workspaceControllerProvider);
    final categories = state.categoriesForServer(widget.serverId);
    final channels = state.channelsForServer(widget.serverId)
      ..sort((a, b) => a.position.compareTo(b.position));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        PikoSettingsSection(
          title: 'Create a channel or category',
          description: 'New items are created on Yapin and appear in your server sidebar.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              PikoInput(
                controller: _name,
                label: 'Name',
                hintText: 'channel-name',
                maxLength: 100,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              PikoDropdown<String>(
                value: _kind,
                items: const <String>['text', 'voice', 'forum'],
                labelBuilder: (value) => switch (value) {
                  'voice' => 'Voice channel',
                  'forum' => 'Forum channel',
                  _ => 'Text channel',
                },
                onChanged: (value) => setState(() => _kind = value),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: <Widget>[
                  PikoButton(
                    label: 'Create channel',
                    icon: LucideIcons.plus,
                    loading: _creating,
                    onPressed: _name.text.trim().isEmpty
                        ? null
                        : () => _create(category: false),
                  ),
                  PikoButton(
                    label: 'Create category',
                    icon: LucideIcons.folderPlus,
                    variant: PikoButtonVariant.secondary,
                    loading: _creating,
                    onPressed: _name.text.trim().isEmpty
                        ? null
                        : () => _create(category: true),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        PikoSettingsSection(
          title: 'Current layout',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final category in categories)
                Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: _editingCategoryId == category.id
                            ? PikoInput(
                                controller: _categoryName,
                                hintText: category.name,
                                onChanged: (_) => setState(() {}),
                              )
                            : Text(
                                category.name,
                                style: TextStyle(
                                  color: colors.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                      if (_editingCategoryId == category.id) ...<Widget>[
                        PikoIconButton(
                          icon: LucideIcons.check,
                          tooltip: 'Save category name',
                          size: 28,
                          iconSize: 15,
                          onPressed: _categoryName.text.trim().isEmpty
                              ? null
                              : () => _renameCategory(category.id),
                        ),
                        PikoIconButton(
                          icon: LucideIcons.x,
                          tooltip: 'Cancel rename',
                          size: 28,
                          iconSize: 15,
                          onPressed: () =>
                              setState(() => _editingCategoryId = null),
                        ),
                      ] else
                        PikoIconButton(
                          icon: LucideIcons.pencil,
                          tooltip: 'Rename category',
                          size: 28,
                          iconSize: 15,
                          onPressed: () {
                            _categoryName.text = category.name;
                            setState(() => _editingCategoryId = category.id);
                          },
                        ),
                    ],
                  ),
                ),
              for (final channel in channels)
                _ChannelLine(channel: channel, colors: colors),
              if (categories.isEmpty && channels.isEmpty)
                Text(
                  'No channels or categories are available.',
                  style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ChannelLine extends StatelessWidget {
  const _ChannelLine({required this.channel, required this.colors});

  final YapinChannel channel;
  final PikoColors colors;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: <Widget>[
        Icon(
          channel.kind == 'voice' ? LucideIcons.volume2 : LucideIcons.hash,
          size: 14,
          color: colors.textMuted,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            channel.name ?? 'Unnamed channel',
            style: TextStyle(color: colors.textSecondary, fontSize: 12.5),
          ),
        ),
        if (channel.categoryId != null)
          Text(
            'In category',
            style: TextStyle(color: colors.textMuted, fontSize: 11),
          ),
      ],
    ),
  );
}
