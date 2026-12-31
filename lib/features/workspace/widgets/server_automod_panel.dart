import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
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
  final _linkSites = TextEditingController();
  Map<String, dynamic> _config = <String, dynamic>{};
  bool _loading = true;
  bool _saving = false;
  String? _testResult;
  Timer? _autosave;
  String? _saveError;
  bool _saveQueued = false;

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
    _linkSites.dispose();
    _autosave?.cancel();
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
        _linkSites.text = (_config['link_sites'] as List? ?? const <dynamic>[])
            .join(', ');
        _loading = false;
        _saveError = null;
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
    if (_saving) {
      _saveQueued = true;
      return;
    }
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
      final queued = _saveQueued;
      _saveQueued = false;
      setState(() {
        if (!queued) _config = _withDefaults(saved);
        _saving = false;
        _saveError = null;
      });
      if (queued) {
        _scheduleSave();
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = error.toString();
      });
      _saveQueued = false;
      showPikoToast(
        context: context,
        message: error.toString(),
        variant: PikoToastVariant.danger,
      );
    }
  }

  void _scheduleSave() {
    _autosave?.cancel();
    _autosave = Timer(const Duration(milliseconds: 650), () => _save());
  }

  void _set(String key, dynamic value) {
    setState(() => _config = <String, dynamic>{..._config, key: value});
    _scheduleSave();
  }

  Widget _ruleCard({
    required IconData icon,
    required String title,
    required String description,
    required List<String> actions,
    Widget? trailing,
    Widget? details,
  }) {
    final colors = context.pikoColors;
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(PikoRadii.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: colors.chatBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 18, color: colors.textSecondary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    if (actions.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 5,
                        runSpacing: 4,
                        children: actions
                            .map((action) => PikoBadgePill(label: action))
                            .toList(),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...<Widget>[
                const SizedBox(width: 12),
                trailing,
              ],
            ],
          ),
          if (details != null) ...<Widget>[const SizedBox(height: 14), details],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final workspace = ref.watch(workspaceControllerProvider);
    final channels = workspace
        .channelsForServer(widget.serverId)
        .where(
          (channel) => channel.kind != 'category' && channel.kind != 'thread',
        )
        .toList();
    final roles = workspace.rolesByServer[widget.serverId] ?? const [];
    if (_loading) {
      return const Center(child: PikoSpinner());
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          'AutoMod',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 21,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          'Set up filters to catch unwanted content and choose what happens when a rule matches.',
          style: TextStyle(color: colors.textSecondary, fontSize: 12.5),
        ),
        const SizedBox(height: 14),
        PikoSettingTile(
          title: 'Enable AutoMod',
          description: 'Apply the rules below across this server.',
          trailing: PikoSwitch(
            value: _config['enabled'] == true,
            onChanged: (value) => _set('enabled', value),
          ),
        ),
        const SizedBox(height: 22),
        _heading('Members'),
        _ruleCard(
          icon: LucideIcons.userRoundX,
          title: 'Block words in member names',
          description: 'Check display names against your custom word list.',
          actions: const ['block interaction', 'send alert'],
          trailing: PikoSwitch(
            value: _config['names'] == true,
            onChanged: (v) => _set('names', v),
          ),
        ),
        const SizedBox(height: 12),
        _heading('Content'),
        _ruleCard(
          icon: LucideIcons.atSign,
          title: 'Block mention spam',
          description: 'Stop messages that mention too many members.',
          actions: const ['block message'],
          trailing: PikoDropdown<int?>(
            value: (_config['max_mentions'] as num?)?.toInt(),
            items: const <int?>[null, 5, 10, 20],
            labelBuilder: (v) => v == null ? 'Off' : '$v mentions',
            onChanged: (v) => _set('max_mentions', v),
          ),
        ),
        _ruleCard(
          icon: LucideIcons.shieldAlert,
          title: 'Block suspected spam content',
          description: 'Use the evasion guard for linked accounts.',
          actions: const ['block message'],
          trailing: PikoSwitch(
            value: _config['evasion'] == true,
            onChanged: (v) => _set('evasion', v),
          ),
        ),
        _ruleCard(
          icon: LucideIcons.alignLeft,
          title: 'Block commonly flagged words',
          description: 'Use Yapin’s built-in English and Spanish filters.',
          actions: const ['block message', 'send alert'],
          trailing: PikoSwitch(
            value: _config['swears'] == true,
            onChanged: (v) => _set('swears', v),
          ),
        ),
        _ruleCard(
          icon: LucideIcons.listPlus,
          title: 'Block custom words',
          description: 'Create a server word filter. Supports * wildcards, up to 200 entries.',
          actions: const ['block message', 'send alert', 'timeout member'],
          details: PikoInput(
            controller: _words,
            minLines: 4,
            maxLines: 8,
            hintText: 'Add words or phrases, one per line',
            onChanged: (_) => _scheduleSave(),
          ),
        ),
        _ruleCard(
          icon: LucideIcons.link2Off,
          title: 'Block links and server invites',
          description: 'Choose link policy and block invites to other servers.',
          actions: const ['block message'],
          trailing: PikoDropdown<String>(
            value: _config['links']?.toString() ?? 'off',
            items: const <String>['off', 'all', 'sites'],
            labelBuilder: (v) => switch (v) {
              'all' => 'All links',
              'sites' => 'Selected sites',
              _ => 'Off',
            },
            onChanged: (v) => _set('links', v),
          ),
          details: PikoSettingTile(
            title: 'Block invites to other servers',
            compact: true,
            trailing: PikoSwitch(
              value: _config['invites'] == true,
              onChanged: (v) => _set('invites', v),
            ),
          ),
        ),
        _ruleCard(
          icon: LucideIcons.messageSquareWarning,
          title: 'Response when a message is blocked',
          description: 'Set an optional explanation shown to the member.',
          actions: const [],
          details: PikoInput(
            controller: _blockMessage,
            maxLength: 300,
            hintText: 'Leave blank to show the matched rule',
            onChanged: (_) => _scheduleSave(),
          ),
        ),
        const SizedBox(height: 12),
        PikoSettingsSection(
          title: 'Actions and exemptions',
          description: 'Configure timeout behavior and choose roles or channels that bypass AutoMod.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              PikoSettingsField(
                label: 'Timeout on block',
                child: PikoDropdown<int>(
                  value: (_config['timeout_minutes'] as num?)?.toInt() ?? 0,
                  items: const <int>[0, 10, 60, 1440],
                  labelBuilder: (v) => switch (v) {
                    10 => '10 minutes',
                    60 => '1 hour',
                    1440 => '1 day',
                    _ => 'No timeout',
                  },
                  onChanged: (v) => _set('timeout_minutes', v),
                ),
              ),
              const SizedBox(height: 10),
              PikoSettingsField(
                label: 'Send alerts to',
                child: PikoDropdown<String?>(
                  value: _config['alert_channel'] as String?,
                  items: <String?>[
                    null,
                    ...channels.map((channel) => channel.id),
                  ],
                  labelBuilder: (value) => value == null
                      ? 'No alert channel'
                      : '# ${channels.where((channel) => channel.id == value).firstOrNull?.name ?? 'channel'}',
                  onChanged: (value) => _set('alert_channel', value),
                ),
              ),
              if (roles.isNotEmpty) ...<Widget>[
                const SizedBox(height: 14),
                Text(
                  'Exempt roles',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                for (final role in roles)
                  PikoSettingTile(
                    title: role.name,
                    compact: true,
                    trailing: PikoSwitch(
                      value:
                          (_config['exempt_roles'] as List? ??
                                  const <dynamic>[])
                              .contains(role.id),
                      onChanged: (enabled) {
                        final values =
                            (_config['exempt_roles'] as List? ??
                                    const <dynamic>[])
                                .map((value) => value.toString())
                                .toSet();
                        if (enabled) {
                          values.add(role.id);
                        } else {
                          values.remove(role.id);
                        }
                        _set('exempt_roles', values.toList());
                      },
                    ),
                  ),
              ],
              if (channels.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  'Exempt channels',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                for (final channel in channels)
                  PikoSettingTile(
                    title: '# ${channel.name ?? 'channel'}',
                    compact: true,
                    trailing: PikoSwitch(
                      value:
                          (_config['exempt_channels'] as List? ??
                                  const <dynamic>[])
                              .contains(channel.id),
                      onChanged: (enabled) {
                        final values =
                            (_config['exempt_channels'] as List? ??
                                    const <dynamic>[])
                                .map((value) => value.toString())
                                .toSet();
                        if (enabled) {
                          values.add(channel.id);
                        } else {
                          values.remove(channel.id);
                        }
                        _set('exempt_channels', values.toList());
                      },
                    ),
                  ),
              ],
              if (_config['links'] == 'sites') ...<Widget>[
                const SizedBox(height: 12),
                PikoSettingsField(
                  label: 'Blocked sites',
                  description: 'Separate hostnames with commas.',
                  child: PikoInput(
                    controller: _linkSites,
                    hintText: 'example.com, spam.test',
                    onChanged: (text) => _set(
                      'link_sites',
                      text
                          .split(',')
                          .map((site) => site.trim())
                          .where((site) => site.isNotEmpty)
                          .toList(),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (_saveError != null)
          PikoBanner(
            variant: PikoBannerVariant.danger,
            message: 'Could not save AutoMod: $_saveError',
          ),
        const SizedBox(height: 12),
        PikoSettingsSection(
          title: 'Test your rules',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              PikoInput(
                controller: _testMessage,
                hintText: 'Enter a test message',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 9),
              Align(
                alignment: Alignment.centerLeft,
                child: PikoButton(
                  label: 'Test message',
                  icon: LucideIcons.scanSearch,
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
      ],
    );
  }

  Widget _heading(String label) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Text(
      label,
      style: TextStyle(
        color: context.pikoColors.textPrimary,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
