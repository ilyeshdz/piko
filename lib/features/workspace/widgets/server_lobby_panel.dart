import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/piko_ui.dart';
import '../workspace_controller.dart';

class ServerLobbyPanel extends ConsumerStatefulWidget {
  const ServerLobbyPanel({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<ServerLobbyPanel> createState() => _ServerLobbyPanelState();
}

class _ServerLobbyPanelState extends ConsumerState<ServerLobbyPanel> {
  final _about = TextEditingController();
  final _faq = TextEditingController();
  Map<String, dynamic> _config = <String, dynamic>{};
  Set<String> _featured = <String>{};
  bool _enabled = false;
  bool _showStaff = true;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _about.dispose();
    _faq.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final config = await ref
          .read(workspaceControllerProvider.notifier)
          .fetchServerLobby(widget.serverId);
      if (!mounted) return;
      final faq = (config['faq'] as List? ?? const <dynamic>[])
          .whereType<Map>()
          .map((item) => '${item['q'] ?? ''} | ${item['a'] ?? ''}')
          .join('\n');
      setState(() {
        _config = config;
        _enabled = config['enabled'] == true;
        _showStaff = config['show_staff'] != false;
        _about.text = config['about']?.toString() ?? '';
        _faq.text = faq;
        _featured = (config['featured'] as List? ?? const <dynamic>[])
            .map((id) => id.toString())
            .toSet();
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showPikoToast(
        context: context,
        message: error.toString(),
        variant: PikoToastVariant.danger,
      );
    }
  }

  Future<void> _toggle(bool enabled) async {
    final previous = _enabled;
    setState(() => _enabled = enabled);
    try {
      await ref
          .read(workspaceControllerProvider.notifier)
          .setServerLobbyEnabled(widget.serverId, enabled);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _enabled = previous);
      showPikoToast(
        context: context,
        message: error.toString(),
        variant: PikoToastVariant.danger,
      );
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final faq = _faq.text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.contains('|'))
        .take(10)
        .map((line) {
          final split = line.indexOf('|');
          return <String, String>{
            'q': line.substring(0, split).trim(),
            'a': line.substring(split + 1).trim(),
          };
        })
        .where((item) => item['q']!.isNotEmpty && item['a']!.isNotEmpty)
        .toList();
    final config = <String, dynamic>{
      ..._config,
      'about': _about.text.trim(),
      'faq': faq,
      'featured': _featured.toList(),
      'show_staff': _showStaff,
    };
    setState(() => _saving = true);
    try {
      final saved = await ref
          .read(workspaceControllerProvider.notifier)
          .saveServerLobby(widget.serverId, config);
      if (!mounted) return;
      setState(() {
        _config = saved;
        _saving = false;
      });
      showPikoToast(
        context: context,
        message: 'Lobby settings saved',
        variant: PikoToastVariant.success,
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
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
    final channels = ref
        .watch(workspaceControllerProvider)
        .channelsForServer(widget.serverId)
        .where(
          (channel) => channel.kind != 'category' && channel.kind != 'thread',
        )
        .toList();
    if (_loading) return const Center(child: PikoSpinner());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        PikoSettingTile(
          title: 'Show the lobby to members',
          description:
              'Let people see this welcome page before they join the server.',
          trailing: PikoSwitch(value: _enabled, onChanged: _toggle),
        ),
        const SizedBox(height: 18),
        PikoSettingsField(
          label: 'About',
          description: '${_about.text.length}/2000 characters',
          child: PikoInput(
            controller: _about,
            minLines: 3,
            maxLines: 8,
            maxLength: 2000,
            hintText: 'Welcome people to your community…',
            onChanged: (_) => setState(() {}),
          ),
        ),
        const SizedBox(height: 16),
        PikoSettingsField(
          label: 'FAQ',
          description: 'Up to 10 entries. Put each question and answer on one line as Question | Answer.',
          child: PikoInput(
            controller: _faq,
            minLines: 3,
            maxLines: 8,
            hintText: 'Where do I start? | Read the welcome channel.',
          ),
        ),
        const SizedBox(height: 14),
        PikoSettingsSection(
          title: 'Featured channels',
          description: 'Choose up to 6 channels to show on the lobby.',
          child: Column(
            children: <Widget>[
              for (final channel in channels.take(50))
                PikoSettingTile(
                  title: '# ${channel.name ?? 'channel'}',
                  compact: true,
                  trailing: PikoSwitch(
                    value: _featured.contains(channel.id),
                    onChanged: (value) {
                      setState(() {
                        if (value && _featured.length < 6) {
                          _featured.add(channel.id);
                        } else {
                          _featured.remove(channel.id);
                        }
                      });
                    },
                  ),
                ),
              if (channels.isEmpty)
                Text(
                  'Create a channel before adding it to the lobby.',
                  style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        PikoSettingTile(
          title: 'Show who runs it',
          description: 'Display server owner and staff on the lobby.',
          trailing: PikoSwitch(
            value: _showStaff,
            onChanged: (value) => setState(() => _showStaff = value),
          ),
        ),
        const SizedBox(height: 18),
        Align(
          alignment: Alignment.centerRight,
          child: PikoButton(
            label: 'Save lobby',
            icon: LucideIcons.save,
            loading: _saving,
            onPressed: _saving ? null : _save,
          ),
        ),
      ],
    );
  }
}
