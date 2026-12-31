import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/piko_ui.dart';
import '../workspace_controller.dart';

class ServerAutoModPanel extends ConsumerStatefulWidget {
  const ServerAutoModPanel({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<ServerAutoModPanel> createState() => _ServerAutoModPanelState();
}

class _ServerAutoModPanelState extends ConsumerState<ServerAutoModPanel> {
  final _words = TextEditingController();
  final _blockMessage = TextEditingController();
  final _testMessage = TextEditingController();
  Map<String, dynamic> _config = <String, dynamic>{};
  bool _loading = true;
  bool _saving = false;
  String? _testResult;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _words.dispose();
    _blockMessage.dispose();
    _testMessage.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final config = await ref
          .read(workspaceControllerProvider.notifier)
          .fetchServerAutoMod(widget.serverId);
      if (!mounted) return;
      setState(() {
        _config = _withDefaults(config);
        _words.text = (_config['words'] as List? ?? const <dynamic>[]).join(
          '\n',
        );
        _blockMessage.text = _config['block_message']?.toString() ?? '';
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

  Map<String, dynamic> _withDefaults(Map<String, dynamic> value) =>
      <String, dynamic>{
        'enabled': false,
        'words': <String>[],
        'swears': false,
        'links': 'off',
        'link_sites': <String>[],
        'allow_sites': <String>[],
        'invites': false,
        'max_mentions': null,
        'exempt_roles': <String>[],
        'exempt_channels': <String>[],
        'alert_channel': null,
        'timeout_minutes': 0,
        'block_message': null,
        'names': false,
        'evasion': false,
        ...value,
      };

  Future<void> _save({Map<String, dynamic>? changes}) async {
    if (_saving) return;
    final next = _withDefaults(<String, dynamic>{
      ..._config,
      ...?changes,
      'words': _words.text
          .split(RegExp(r'[\n,]+'))
          .map((word) => word.trim())
          .where((word) => word.isNotEmpty)
          .take(200)
          .toList(),
      'block_message': _blockMessage.text.trim().isEmpty
          ? null
          : _blockMessage.text.trim(),
    });
    setState(() {
      _config = next;
      _saving = true;
    });
    try {
      final saved = await ref
          .read(workspaceControllerProvider.notifier)
          .saveServerAutoMod(widget.serverId, next);
      if (!mounted) return;
      setState(() {
        _config = _withDefaults(saved);
        _saving = false;
      });
      showPikoToast(context: context, message: 'AutoMod settings saved');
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

  void _set(String key, dynamic value) {
    setState(() => _config = <String, dynamic>{..._config, key: value});
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    if (_loading) {
      return const Center(child: PikoSpinner());
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        PikoSettingTile(
          title: 'AutoMod',
          description:
              'Block messages that break your rules before anyone sees them.',
          trailing: PikoSwitch(
            value: _config['enabled'] == true,
            onChanged: (value) => _set('enabled', value),
          ),
        ),
        const SizedBox(height: 18),
        PikoSettingsField(
          label: 'Blocked words',
          description: 'One per line. Supports * wildcards. Up to 200 words.',
          child: PikoInput(
            controller: _words,
            minLines: 3,
            maxLines: 7,
            hintText: 'word or phrase',
          ),
        ),
        const SizedBox(height: 14),
        _toggle(
          'Block common swears',
          'swears',
          'Use Yapin’s built-in English and Spanish swear list.',
        ),
        _toggle(
          'Block invites to other servers',
          'invites',
          'Invites to this server continue to work.',
        ),
        _toggle(
          'Check display names',
          'names',
          'Hold members whose name matches a blocked rule.',
        ),
        _toggle(
          'Evasion guard',
          'evasion',
          'Apply bans and timeouts to linked accounts on this server.',
        ),
        const SizedBox(height: 8),
        PikoSettingsField(
          label: 'Link handling',
          description: 'GIF picker and Yapin links are always allowed.',
          child: PikoDropdown<String>(
            value: (_config['links']?.toString() ?? 'off'),
            items: const <String>['off', 'all', 'sites'],
            labelBuilder: (value) => switch (value) {
              'all' => 'Block all links',
              'sites' => 'Block selected sites',
              _ => 'Allow links',
            },
            onChanged: (value) => _set('links', value),
          ),
        ),
        const SizedBox(height: 12),
        PikoSettingsField(
          label: 'Timeout on block',
          description: 'Moderators and Yapin staff are never timed out.',
          child: PikoDropdown<int>(
            value: (_config['timeout_minutes'] as num?)?.toInt() ?? 0,
            items: const <int>[0, 10, 60, 1440],
            labelBuilder: (value) => switch (value) {
              10 => '10 minutes',
              60 => '1 hour',
              1440 => '1 day',
              _ => 'No timeout',
            },
            onChanged: (value) => _set('timeout_minutes', value),
          ),
        ),
        const SizedBox(height: 12),
        PikoSettingsField(
          label: 'Message shown to members',
          description: 'Leave blank to show which rule was matched.',
          child: PikoInput(
            controller: _blockMessage,
            maxLength: 300,
            hintText: 'This message was blocked by the server rules.',
          ),
        ),
        const SizedBox(height: 16),
        PikoSettingsSection(
          title: 'Try a message',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              PikoInput(
                controller: _testMessage,
                hintText: 'Enter a test message',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              PikoButton(
                label: 'Test message',
                onPressed: _testMessage.text.trim().isEmpty
                    ? null
                    : () async {
                        try {
                          final result = await ref
                              .read(workspaceControllerProvider.notifier)
                              .testServerAutoMod(
                                widget.serverId,
                                _testMessage.text.trim(),
                              );
                          if (!mounted) return;
                          setState(
                            () => _testResult =
                                result?.toString() ?? 'No rule matched',
                          );
                        } on Object catch (error) {
                          if (!context.mounted) return;
                          showPikoToast(
                            context: context,
                            message: error.toString(),
                            variant: PikoToastVariant.danger,
                          );
                        }
                      },
              ),
              if (_testResult != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  _testResult!,
                  style: TextStyle(color: colors.textSecondary),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        Align(
          alignment: Alignment.centerRight,
          child: PikoButton(
            label: _saving ? 'Saving…' : 'Save AutoMod',
            onPressed: _saving ? null : () => _save(),
          ),
        ),
      ],
    );
  }

  Widget _toggle(String title, String key, String description) =>
      PikoSettingTile(
        title: title,
        description: description,
        trailing: PikoSwitch(
          value: _config[key] == true,
          onChanged: (value) => _set(key, value),
        ),
      );
}
