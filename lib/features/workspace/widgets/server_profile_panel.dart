import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../core/platform/native_media_bridge.dart';
import '../../../ui/piko_ui.dart';
import '../../auth/auth_controller.dart';
import '../../settings/settings_controller.dart';
import '../workspace_controller.dart';

/// Overview page of the server settings: icon, banner, name, verification
/// level and join-application mode, with a live preview of the server card.
class ServerProfilePanel extends ConsumerStatefulWidget {
  const ServerProfilePanel({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<ServerProfilePanel> createState() => _ServerProfilePanelState();
}

class _ServerProfilePanelState extends ConsumerState<ServerProfilePanel> {
  late final TextEditingController _nameController;

  Future<void> _openExternalLink(String url) async {
    final settings = ref.read(settingsControllerProvider);
    final approved = await confirmPikoExternalLink(
      context: context,
      url: url,
      trustedDomains: settings.trustedLinkDomains,
      onTrustDomain: ref
          .read(settingsControllerProvider.notifier)
          .trustLinkDomain,
    );
    if (!approved || !mounted) return;
    await ref.read(nativeBrowserBridgeProvider).openExternalUrl(url);
  }

  late int _verificationLevel;
  late bool _joinApply;
  bool _saving = false;
  bool _uploadingIcon = false;
  bool _uploadingBanner = false;
  String? _error;
  bool _saved = false;

  YapinServer? get _server => ref
      .read(workspaceControllerProvider)
      .servers
      .where((s) => s.id == widget.serverId)
      .firstOrNull;

  @override
  void initState() {
    super.initState();
    final server = _server;
    _nameController = TextEditingController(text: server?.name ?? '');
    _verificationLevel = server?.verificationLevel ?? 0;
    _joinApply = server?.joinApply ?? false;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  bool _dirty(YapinServer server) =>
      _nameController.text.trim() != server.name ||
      _verificationLevel != server.verificationLevel ||
      _joinApply != server.joinApply;

  Future<void> _pickAndApply({
    required bool icon,
    required YapinServer server,
  }) async {
    final bridge = ref.read(nativeMediaBridgeProvider);
    final files = await bridge.pickFiles();
    if (!mounted || files.isEmpty) return;
    final file = files.first;
    if (!file.isImage) {
      setState(() => _error = 'Please choose an image file.');
      return;
    }
    await _applyImage(icon: icon, file: file);
  }

  Future<void> _applyImage({
    required bool icon,
    required PickedLocalFile? file,
  }) async {
    setState(() {
      _error = null;
      _saved = false;
      if (icon) {
        _uploadingIcon = true;
      } else {
        _uploadingBanner = true;
      }
    });
    final controller = ref.read(workspaceControllerProvider.notifier);
    final err = icon
        ? await controller.setServerIcon(widget.serverId, file)
        : await controller.setServerBanner(widget.serverId, file);
    if (!mounted) return;
    setState(() {
      _uploadingIcon = false;
      _uploadingBanner = false;
      _error = err;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
      _saved = false;
    });
    final err = await ref
        .read(workspaceControllerProvider.notifier)
        .updateServerProfile(
          widget.serverId,
          name: _nameController.text,
          verificationLevel: _verificationLevel,
          joinApply: _joinApply,
        );
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = err;
      _saved = err == null;
    });
  }

  void _reset(YapinServer server) {
    setState(() {
      _nameController.text = server.name;
      _verificationLevel = server.verificationLevel;
      _joinApply = server.joinApply;
      _error = null;
      _saved = false;
    });
  }

  @override
  Widget build(BuildContext context) {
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
    final dirty = _dirty(server);
    final nameEmpty = _nameController.text.trim().isEmpty;
    final iconUrl = YapinMediaUrlBuilder.resolve('icons', server.iconPath);
    final bannerUrl = YapinMediaUrlBuilder.resolve(
      'banners',
      server.bannerPath,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _ServerPreviewCard(
          name: _nameController.text.trim().isEmpty
              ? server.name
              : _nameController.text.trim(),
          initials: server.initials,
          iconUrl: iconUrl,
          bannerUrl: bannerUrl,
          memberCount: server.memberCount,
          onIconTap: iconUrl != null ? () => _openExternalLink(iconUrl) : null,
          onBannerTap: bannerUrl != null
              ? () => _openExternalLink(bannerUrl)
              : null,
        ),
        const SizedBox(height: 20),
        PikoSettingsSection(
          title: 'Branding',
          description: 'How your server appears in invites and the sidebar.',
          child: Column(
            children: <Widget>[
              PikoSettingsField(
                label: 'Icon',
                stackControl: true,
                alignControlStart: true,
                description: 'Square image, shown in the server list.',
                child: _ImageActions(
                  hasImage: server.iconPath != null,
                  busy: _uploadingIcon,
                  chooseLabel: server.iconPath == null
                      ? 'Upload icon'
                      : 'Change icon',
                  removeLabel: 'Remove',
                  onChoose: () => _pickAndApply(icon: true, server: server),
                  onRemove: () => _applyImage(icon: true, file: null),
                ),
              ),
              const SizedBox(height: 20),
              PikoSettingsField(
                label: 'Banner',
                stackControl: true,
                alignControlStart: true,
                description: 'Wide image above the channel list.',
                child: _ImageActions(
                  hasImage: server.bannerPath != null,
                  busy: _uploadingBanner,
                  chooseLabel: server.bannerPath == null
                      ? 'Upload banner'
                      : 'Change banner',
                  removeLabel: 'Remove',
                  onChoose: () => _pickAndApply(icon: false, server: server),
                  onRemove: () => _applyImage(icon: false, file: null),
                ),
              ),
              const SizedBox(height: 20),
              PikoSettingsField(
                label: 'Server name',
                stackControl: true,
                child: PikoInput(
                  controller: _nameController,
                  maxLength: 60,
                  hintText: 'My server',
                  onChanged: (_) => setState(() => _saved = false),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        PikoSettingsSection(
          title: 'Joining',
          child: Column(
            children: <Widget>[
              PikoSettingsField(
                label: 'Verification level',
                stackControl: true,
                description:
                    'What new members must satisfy before they can talk.',
                child: PikoDropdown<int>(
                  value: _verificationLevel,
                  items: const <int>[0, 1, 2, 3],
                  labelBuilder: (v) => switch (v) {
                    1 => 'Verified email',
                    2 => 'Wait 5 minutes',
                    3 => 'Wait 10 minutes',
                    _ => 'None',
                  },
                  onChanged: (v) => setState(() {
                    _verificationLevel = v;
                    _saved = false;
                  }),
                ),
              ),
              PikoSettingTile(
                title: 'Require join applications',
                description:
                    'People must be approved by a moderator before joining.',
                trailing: PikoSwitch(
                  value: _joinApply,
                  onChanged: (v) => setState(() {
                    _joinApply = v;
                    _saved = false;
                  }),
                ),
              ),
            ],
          ),
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 12),
          PikoBanner(message: _error!, variant: PikoBannerVariant.danger),
        ],
        if (_saved && !dirty) ...<Widget>[
          const SizedBox(height: 12),
          const PikoBanner(
            message: 'Changes saved.',
            variant: PikoBannerVariant.success,
          ),
        ],
        const SizedBox(height: 16),
        if (dirty)
          PikoUnsavedChangesBar(
            onReset: () => _reset(server),
            onSave: _save,
            loading: _saving,
            canSave: !nameEmpty,
          ),
      ],
    );
  }
}

class _ImageActions extends StatelessWidget {
  const _ImageActions({
    required this.hasImage,
    required this.busy,
    required this.chooseLabel,
    required this.removeLabel,
    required this.onChoose,
    required this.onRemove,
  });

  final bool hasImage;
  final bool busy;
  final String chooseLabel;
  final String removeLabel;
  final VoidCallback onChoose;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        PikoButton(
          label: chooseLabel,
          size: PikoButtonSize.sm,
          variant: PikoButtonVariant.secondary,
          icon: LucideIcons.upload,
          loading: busy,
          onPressed: busy ? null : onChoose,
        ),
        if (hasImage)
          PikoButton(
            label: removeLabel,
            size: PikoButtonSize.sm,
            variant: PikoButtonVariant.ghost,
            onPressed: busy ? null : onRemove,
          ),
      ],
    );
  }
}

class _ServerPreviewCard extends StatelessWidget {
  const _ServerPreviewCard({
    required this.name,
    required this.initials,
    required this.iconUrl,
    required this.bannerUrl,
    required this.memberCount,
    this.onIconTap,
    this.onBannerTap,
  });

  final String name;
  final String initials;
  final String? iconUrl;
  final String? bannerUrl;
  final int memberCount;
  final VoidCallback? onIconTap;
  final VoidCallback? onBannerTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Semantics(
      label: 'Server preview: $name',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(PikoRadii.lg),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceElevated,
            border: Border.all(color: colors.border),
            borderRadius: BorderRadius.circular(PikoRadii.lg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              GestureDetector(
                onTap: onBannerTap,
                child: MouseRegion(
                  cursor: onBannerTap != null
                      ? SystemMouseCursors.click
                      : SystemMouseCursors.basic,
                  child: SizedBox(
                    height: 96,
                    width: double.infinity,
                    child: bannerUrl == null
                        ? ColoredBox(color: colors.hoverBg)
                        : RepaintBoundary(
                            child: PikoMediaImage(
                              url: bannerUrl!,
                              fit: BoxFit.cover,
                              cacheWidth: 512,
                              cacheHeight: 256,
                            ),
                          ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: <Widget>[
                    GestureDetector(
                      onTap: onIconTap,
                      child: MouseRegion(
                        cursor: onIconTap != null
                            ? SystemMouseCursors.click
                            : SystemMouseCursors.basic,
                        child: PikoServerIcon(
                          initials: initials,
                          imageUrl: iconUrl,
                          size: 48,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$memberCount ${memberCount == 1 ? 'member' : 'members'}',
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
