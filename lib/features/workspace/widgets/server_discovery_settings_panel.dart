import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/server.dart';
import '../../../ui/piko_ui.dart';
import '../workspace_controller.dart';

/// Discovery settings: public visibility, description, tags and links.
class ServerDiscoverySettingsPanel extends ConsumerStatefulWidget {
  const ServerDiscoverySettingsPanel({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<ServerDiscoverySettingsPanel> createState() =>
      _ServerDiscoverySettingsPanelState();
}

class _LinkDraft {
  _LinkDraft(ServerLink? link)
    : label = TextEditingController(text: link?.label ?? ''),
      url = TextEditingController(text: link?.url ?? '');

  final TextEditingController label;
  final TextEditingController url;

  ServerLink toLink() => ServerLink(label: label.text, url: url.text);

  void dispose() {
    label.dispose();
    url.dispose();
  }
}

class _ServerDiscoverySettingsPanelState
    extends ConsumerState<ServerDiscoverySettingsPanel> {
  late final TextEditingController _descriptionController;
  final TextEditingController _tagController = TextEditingController();
  late bool _discoverable;
  late List<String> _tags;
  final List<_LinkDraft> _links = <_LinkDraft>[];
  bool _savingDiscovery = false;
  bool _savingLinks = false;
  String? _discoveryError;
  String? _linksError;
  bool _discoverySaved = false;
  bool _linksSaved = false;

  @override
  void initState() {
    super.initState();
    final server = ref
        .read(workspaceControllerProvider)
        .servers
        .where((s) => s.id == widget.serverId)
        .firstOrNull;
    _descriptionController = TextEditingController(
      text: server?.description ?? '',
    );
    _discoverable = server?.discoverable ?? true;
    _tags = List<String>.of(server?.tags ?? const <String>[]);
    for (final link in server?.links ?? const <ServerLink>[]) {
      _links.add(_LinkDraft(link));
    }
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    _tagController.dispose();
    for (final draft in _links) {
      draft.dispose();
    }
    super.dispose();
  }

  bool _discoveryDirty(YapinServer s) =>
      _discoverable != s.discoverable ||
      _descriptionController.text.trim() != s.description.trim() ||
      !_sameList(_tags, s.tags);

  bool _linksDirty(YapinServer s) {
    final current = <ServerLink>[
      for (final d in _links)
        ServerLink(label: d.label.text.trim(), url: d.url.text.trim()),
    ];
    return !_sameList(current, s.links);
  }

  static bool _sameList<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _addTag() {
    final raw = _tagController.text;
    final parts = raw
        .split(',')
        .map((t) => t.trim().toLowerCase())
        .where((t) => t.isNotEmpty);
    setState(() {
      for (final tag in parts) {
        if (_tags.length >= YapinServer.maxDiscoveryTags) break;
        if (!_tags.contains(tag)) _tags.add(tag);
      }
      _tagController.clear();
      _discoverySaved = false;
    });
  }

  Future<void> _saveDiscovery() async {
    if (_savingDiscovery) return;
    if (_tagController.text.trim().isNotEmpty) _addTag();
    setState(() {
      _savingDiscovery = true;
      _discoveryError = null;
      _discoverySaved = false;
    });
    final err = await ref
        .read(workspaceControllerProvider.notifier)
        .saveServerDiscovery(
          widget.serverId,
          discoverable: _discoverable,
          description: _descriptionController.text,
          tags: _tags,
        );
    if (!mounted) return;
    setState(() {
      _savingDiscovery = false;
      _discoveryError = err;
      _discoverySaved = err == null;
    });
  }

  Future<void> _saveLinks() async {
    if (_savingLinks) return;
    setState(() {
      _savingLinks = true;
      _linksError = null;
      _linksSaved = false;
    });
    final err = await ref
        .read(workspaceControllerProvider.notifier)
        .saveServerLinks(widget.serverId, <ServerLink>[
          for (final d in _links) d.toLink(),
        ]);
    if (!mounted) return;
    if (err == null) {
      // Reflect the normalised URLs the server now stores.
      final saved = ref
          .read(workspaceControllerProvider)
          .servers
          .where((s) => s.id == widget.serverId)
          .firstOrNull;
      if (saved != null) {
        for (final d in _links) {
          d.dispose();
        }
        _links
          ..clear()
          ..addAll(saved.links.map(_LinkDraft.new));
      }
    }
    setState(() {
      _savingLinks = false;
      _linksError = err;
      _linksSaved = err == null;
    });
  }

  void _moveLink(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _links.length) return;
    setState(() {
      final item = _links.removeAt(index);
      _links.insert(target, item);
      _linksSaved = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final server = ref
        .watch(workspaceControllerProvider)
        .servers
        .where((s) => s.id == widget.serverId)
        .firstOrNull;
    if (server == null) {
      return const PikoBanner(
        message: 'This server is no longer available.',
        variant: PikoBannerVariant.warning,
      );
    }
    final discoveryDirty = _discoveryDirty(server);
    final linksDirty = _linksDirty(server);
    final belowThreshold =
        _discoverable &&
        server.memberCount < YapinServer.minMembersForDiscovery;
    final descLength = _descriptionController.text.trim().length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        PikoSettingsSection(
          title: 'Discovery',
          description:
              'Public servers can be found and joined from the Discover page.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              PikoSettingTile(
                title: 'Show in Discovery',
                description: _discoverable
                    ? 'Anyone can find and join this server.'
                    : 'Invite only: the server is hidden from Discovery.',
                trailing: PikoSwitch(
                  value: _discoverable,
                  onChanged: (v) => setState(() {
                    _discoverable = v;
                    _discoverySaved = false;
                  }),
                ),
              ),
              if (belowThreshold) ...<Widget>[
                const SizedBox(height: 8),
                PikoBanner(
                  message:
                      'Listed once the server has '
                      '${YapinServer.minMembersForDiscovery} members '
                      '(currently ${server.memberCount}).',
                  variant: PikoBannerVariant.info,
                ),
              ],
              const SizedBox(height: 16),
              PikoSettingsField(
                label: 'Description',
                stackControl: true,
                description:
                    'Shown on your Discovery card and invite page. '
                    '$descLength/${YapinServer.maxDescriptionLength}',
                child: PikoInput(
                  controller: _descriptionController,
                  minLines: 3,
                  maxLines: 5,
                  maxLength: YapinServer.maxDescriptionLength,
                  hintText: 'What is this server about?',
                  onChanged: (_) => setState(() => _discoverySaved = false),
                ),
              ),
              const SizedBox(height: 12),
              PikoSettingsField(
                label: 'Tags',
                stackControl: true,
                description:
                    'Up to ${YapinServer.maxDiscoveryTags}. Press Enter or '
                    'comma to add.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (_tags.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: <Widget>[
                            for (final tag in _tags)
                              _TagChip(
                                label: tag,
                                onRemove: () => setState(() {
                                  _tags.remove(tag);
                                  _discoverySaved = false;
                                }),
                              ),
                          ],
                        ),
                      ),
                    PikoInput(
                      controller: _tagController,
                      enabled: _tags.length < YapinServer.maxDiscoveryTags,
                      hintText: _tags.length < YapinServer.maxDiscoveryTags
                          ? 'gaming, music, art'
                          : 'Tag limit reached',
                      isDense: true,
                      maxLength: 24,
                      onChanged: (value) {
                        if (value.contains(',')) _addTag();
                      },
                      onSubmitted: (_) => _addTag(),
                    ),
                  ],
                ),
              ),
              if (_discoveryError != null) ...<Widget>[
                const SizedBox(height: 12),
                PikoBanner(
                  message: _discoveryError!,
                  variant: PikoBannerVariant.danger,
                ),
              ],
              if (_discoverySaved && !discoveryDirty) ...<Widget>[
                const SizedBox(height: 12),
                PikoBanner(
                  message: _discoverable
                      ? 'Discovery settings saved.'
                      : 'Saved. The server is hidden from Discovery.',
                  variant: PikoBannerVariant.success,
                ),
              ],
              if (discoveryDirty)
                PikoUnsavedChangesBar(
                  message: 'Discovery settings are not saved',
                  saveLabel: 'Save',
                  loading: _savingDiscovery,
                  onReset: () {
                    setState(() {
                      _discoverable = server.discoverable;
                      _descriptionController.text = server.description;
                      _tags = List<String>.of(server.tags);
                      _discoveryError = null;
                    });
                  },
                  onSave: _saveDiscovery,
                ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        PikoSettingsSection(
          title: 'Links',
          description:
              'Up to ${YapinServer.maxLinks} links, shown at the top of the '
              'channel list.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (_links.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'No links yet.',
                    style: TextStyle(color: colors.textMuted, fontSize: 13),
                  ),
                ),
              for (var i = 0; i < _links.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              'Link ${i + 1}',
                              style: TextStyle(
                                color: colors.textSecondary,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          PikoIconButton(
                            icon: LucideIcons.chevronUp,
                            tooltip: 'Move link up',
                            onPressed: i == 0 ? null : () => _moveLink(i, -1),
                          ),
                          PikoIconButton(
                            icon: LucideIcons.chevronDown,
                            tooltip: 'Move link down',
                            onPressed: i == _links.length - 1
                                ? null
                                : () => _moveLink(i, 1),
                          ),
                          PikoIconButton(
                            icon: LucideIcons.trash2,
                            tooltip: 'Remove link',
                            onPressed: () => setState(() {
                              _links.removeAt(i).dispose();
                              _linksSaved = false;
                            }),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      PikoInput(
                        controller: _links[i].label,
                        hintText: 'Label (e.g. YouTube)',
                        maxLength: ServerLink.maxLabelLength,
                        onChanged: (_) => setState(() => _linksSaved = false),
                      ),
                      const SizedBox(height: 10),
                      PikoInput(
                        controller: _links[i].url,
                        hintText: 'https://…',
                        maxLength: ServerLink.maxUrlLength,
                        onChanged: (_) => setState(() => _linksSaved = false),
                      ),
                    ],
                  ),
                ),
              if (_links.length < YapinServer.maxLinks)
                PikoButton(
                  label: 'Add link',
                  size: PikoButtonSize.sm,
                  variant: PikoButtonVariant.secondary,
                  icon: LucideIcons.plus,
                  onPressed: () => setState(() {
                    _links.add(_LinkDraft(null));
                    _linksSaved = false;
                  }),
                ),
              if (_linksError != null) ...<Widget>[
                const SizedBox(height: 12),
                PikoBanner(
                  message: _linksError!,
                  variant: PikoBannerVariant.danger,
                ),
              ],
              if (_linksSaved && !linksDirty) ...<Widget>[
                const SizedBox(height: 12),
                const PikoBanner(
                  message: 'Links saved.',
                  variant: PikoBannerVariant.success,
                ),
              ],
              if (linksDirty)
                PikoUnsavedChangesBar(
                  message: 'Link changes are not saved',
                  saveLabel: 'Save',
                  loading: _savingLinks,
                  onReset: () {
                    setState(() {
                      for (final link in _links) {
                        link.dispose();
                      }
                      _links
                        ..clear()
                        ..addAll(server.links.map((link) => _LinkDraft(link)));
                      _linksError = null;
                    });
                  },
                  onSave: _saveLinks,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({required this.label, required this.onRemove});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.hoverBg,
        borderRadius: BorderRadius.circular(PikoRadii.sm),
        border: Border.all(color: colors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.only(left: 8, top: 3, bottom: 3, right: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              label,
              style: TextStyle(color: colors.textPrimary, fontSize: 12.5),
            ),
            PikoIconButton(
              icon: LucideIcons.x,
              tooltip: 'Remove tag $label',
              size: 22,
              onPressed: onRemove,
            ),
          ],
        ),
      ),
    );
  }
}
