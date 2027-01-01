import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/profile.dart';
import '../../../core/models/server.dart';
import '../../../core/models/server_member_profile.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../core/platform/native_media_bridge.dart';
import '../../../ui/piko_ui.dart';
import '../workspace_controller.dart';
import '../../settings/settings_modal.dart';

/// Edits the current member's profile overrides for a single server.
class ServerMemberProfileDialog extends ConsumerStatefulWidget {
  const ServerMemberProfileDialog({super.key, required this.server});

  final YapinServer server;

  static Future<void> show(BuildContext context, YapinServer server) =>
      showPikoDialog<void>(
        context: context,
        barrierLabel: 'Edit server profile',
        builder: (_) => ServerMemberProfileDialog(server: server),
      );

  @override
  ConsumerState<ServerMemberProfileDialog> createState() =>
      _ServerMemberProfileDialogState();
}

class _ServerMemberProfileDialogState
    extends ConsumerState<ServerMemberProfileDialog> {
  static const String _globalProfile = '__global_profile__';
  late String _selectedServerId = widget.server.id;
  late final TextEditingController _bio;
  late final TextEditingController _deco;
  late final TextEditingController _effect;
  YapinServerMemberProfile _profile = const YapinServerMemberProfile();
  bool _loading = true;
  bool _saving = false;
  bool _uploading = false;
  String? _error;

  YapinProfile? get _mainProfile =>
      ref.read(workspaceControllerProvider).currentProfile;

  YapinServer get _selectedServer {
    final workspace = ref.read(workspaceControllerProvider);
    return workspace.servers.firstWhere(
      (server) => server.id == _selectedServerId,
      orElse: () => widget.server,
    );
  }

  @override
  void initState() {
    super.initState();
    _bio = TextEditingController();
    _deco = TextEditingController();
    _effect = TextEditingController();
    _load();
  }

  @override
  void dispose() {
    _bio.dispose();
    _deco.dispose();
    _effect.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final profile = await ref
          .read(workspaceControllerProvider.notifier)
          .fetchMyServerProfile(_selectedServerId);
      if (!mounted) return;
      final next = profile ?? const YapinServerMemberProfile();
      setState(() {
        _profile = next;
        _bio.text = next.bio ?? '';
        _deco.text = next.avatarDeco ?? '';
        _effect.text = next.profileEffect ?? '';
        _loading = false;
      });
    } on Object catch (err) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = err.toString();
      });
    }
  }

  Future<void> _selectProfileType(String value) async {
    if (value == _globalProfile) {
      final navigatorContext = Navigator.of(
        context,
        rootNavigator: true,
      ).context;
      Navigator.of(context).pop();
      await SettingsModal.show(
        navigatorContext,
        initialTab: SettingsTab.profile,
      );
      return;
    }
    if (value == _selectedServerId || _saving || _uploading) return;
    setState(() {
      _selectedServerId = value;
      _loading = true;
      _error = null;
      _profile = const YapinServerMemberProfile();
      _bio.clear();
      _deco.clear();
      _effect.clear();
    });
    await _load();
  }

  Future<void> _pickImage({required bool avatar}) async {
    final files = await ref.read(nativeMediaBridgeProvider).pickFiles();
    if (!mounted || files.isEmpty) return;
    final file = files.first;
    if (!file.isImage) {
      setState(() => _error = 'Please choose an image file.');
      return;
    }
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final path = await ref
          .read(workspaceControllerProvider.notifier)
          .uploadMyServerProfileImage(file, avatar: avatar);
      if (!mounted) return;
      setState(() {
        _profile = avatar
            ? YapinServerMemberProfile(
                avatarPath: path,
                avatarX: 50,
                avatarY: 50,
                avatarZoom: 1,
                avatarRot: 0,
                bannerPath: _profile.bannerPath,
                bannerX: _profile.bannerX,
                bannerY: _profile.bannerY,
                bannerZoom: _profile.bannerZoom,
                bio: _profile.bio,
                avatarDeco: _profile.avatarDeco,
                profileEffect: _profile.profileEffect,
              )
            : YapinServerMemberProfile(
                avatarPath: _profile.avatarPath,
                avatarX: _profile.avatarX,
                avatarY: _profile.avatarY,
                avatarZoom: _profile.avatarZoom,
                avatarRot: _profile.avatarRot,
                bannerPath: path,
                bannerX: 50,
                bannerY: 50,
                bannerZoom: 1,
                bio: _profile.bio,
                avatarDeco: _profile.avatarDeco,
                profileEffect: _profile.profileEffect,
              );
        _uploading = false;
      });
    } on Object catch (err) {
      if (!mounted) return;
      setState(() {
        _uploading = false;
        _error = err.toString();
      });
    }
  }

  Future<void> _save() async {
    if (_saving || _loading) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await ref
        .read(workspaceControllerProvider.notifier)
        .saveMyServerProfile(
          _selectedServerId,
          YapinServerMemberProfile(
            avatarPath: _profile.avatarPath,
            avatarX: _profile.avatarX,
            avatarY: _profile.avatarY,
            avatarZoom: _profile.avatarZoom,
            avatarRot: _profile.avatarRot,
            bannerPath: _profile.bannerPath,
            bannerX: _profile.bannerX,
            bannerY: _profile.bannerY,
            bannerZoom: _profile.bannerZoom,
            bio: _bio.text.trim().isEmpty ? null : _bio.text.trim(),
            avatarDeco: _deco.text.trim().isEmpty ? null : _deco.text.trim(),
            profileEffect: _effect.text.trim().isEmpty
                ? null
                : _effect.text.trim(),
          ),
        );
    if (!mounted) return;
    if (result == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _saving = false;
        _error = result;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(workspaceControllerProvider);
    final servers = workspace.servers;
    final selectedServer = _selectedServer;
    final main = _mainProfile;
    final bannerPath = _profile.bannerPath ?? main?.bannerPath;
    final avatarPath = _profile.avatarPath ?? main?.avatarPath;
    final bannerUrl = YapinMediaUrlBuilder.resolve('banners', bannerPath);
    final avatarUrl = YapinMediaUrlBuilder.resolve('avatars', avatarPath);
    return PikoDialog(
      title: 'Edit profile',
      subtitle:
          'Only shown in ${selectedServer.name}. Leave anything empty to use your main profile.',
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            PikoSettingsField(
              label: 'Profile type',
              description:
                  'Choose your global profile or an individual server profile.',
              child: PikoDropdown<String>(
                value: _selectedServerId,
                items: <String>[_globalProfile, ...servers.map((s) => s.id)],
                labelBuilder: (id) => id == _globalProfile
                    ? 'Global profile'
                    : servers
                              .where((server) => server.id == id)
                              .map((server) => server.name)
                              .firstOrNull ??
                          'Server',
                onChanged: _selectProfileType,
                searchable: servers.length > 8,
                searchLabel: 'Search profiles',
                searchHintText: 'Search servers...',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'You are editing your per-community profile. This profile will only be visible in this community and will override your global profile.',
              style: TextStyle(
                color: context.pikoColors.textSecondary,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 18),
            if (_loading)
              const Center(child: PikoSpinner())
            else ...<Widget>[
              _ProfileImageField(
                label: 'Banner',
                url: bannerUrl,
                aspectRatio: 3,
                chooseLabel: 'Change banner',
                canReset: _profile.bannerPath != null,
                busy: _uploading,
                onChoose: () => _pickImage(avatar: false),
                onReset: () => setState(
                  () => _profile = YapinServerMemberProfile(
                    avatarPath: _profile.avatarPath,
                    avatarX: _profile.avatarX,
                    avatarY: _profile.avatarY,
                    avatarZoom: _profile.avatarZoom,
                    avatarRot: _profile.avatarRot,
                    bio: _profile.bio,
                    avatarDeco: _profile.avatarDeco,
                    profileEffect: _profile.profileEffect,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              PikoSettingsField(
                label: 'Avatar',
                description: 'Leave empty to use your main avatar.',
                child: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    PikoAvatar(
                      radius: 26,
                      imageUrl: avatarUrl,
                      initials: main == null || main.effectiveName.isEmpty
                          ? '?'
                          : main.effectiveName.substring(0, 1).toUpperCase(),
                    ),
                    PikoButton(
                      label: 'Change avatar',
                      size: PikoButtonSize.sm,
                      variant: PikoButtonVariant.secondary,
                      icon: LucideIcons.upload,
                      loading: _uploading,
                      onPressed: _uploading
                          ? null
                          : () => _pickImage(avatar: true),
                    ),
                    if (_profile.avatarPath != null)
                      PikoButton(
                        label: 'Use main avatar',
                        size: PikoButtonSize.sm,
                        variant: PikoButtonVariant.ghost,
                        onPressed: () => setState(
                          () => _profile = YapinServerMemberProfile(
                            bannerPath: _profile.bannerPath,
                            bannerX: _profile.bannerX,
                            bannerY: _profile.bannerY,
                            bannerZoom: _profile.bannerZoom,
                            bio: _profile.bio,
                            avatarDeco: _profile.avatarDeco,
                            profileEffect: _profile.profileEffect,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              PikoSettingsSection(
                title: 'Decoration and effect',
                child: Column(
                  children: <Widget>[
                    PikoSettingsField(
                      label: 'Avatar decoration',
                      description: 'Empty uses your main decoration.',
                      child: PikoInput(
                        controller: _deco,
                        hintText: main?.avatarDeco ?? 'None',
                        maxLength: 160,
                      ),
                    ),
                    const SizedBox(height: 14),
                    PikoSettingsField(
                      label: 'Profile effect',
                      description: 'Empty uses your main profile effect.',
                      child: PikoInput(
                        controller: _effect,
                        hintText: main?.profileEffect ?? 'None',
                        maxLength: 160,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              PikoSettingsField(
                label: 'About me',
                description: 'Empty uses your main bio.',
                stackControl: true,
                child: PikoInput(
                  controller: _bio,
                  hintText: main?.bio.isNotEmpty == true
                      ? main!.bio
                      : 'Empty uses your main bio',
                  maxLength: 300,
                  maxLines: 4,
                ),
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 12),
                PikoBanner(message: _error!, variant: PikoBannerVariant.danger),
              ],
            ],
          ],
        ),
      ),
      actions: <Widget>[
        PikoButton(
          label: 'Cancel',
          variant: PikoButtonVariant.secondary,
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
        ),
        PikoButton(
          label: 'Save',
          loading: _saving,
          onPressed: _saving || _loading || _uploading ? null : _save,
        ),
      ],
    );
  }
}

class _ProfileImageField extends StatelessWidget {
  const _ProfileImageField({
    required this.label,
    required this.url,
    required this.aspectRatio,
    required this.chooseLabel,
    required this.canReset,
    required this.busy,
    required this.onChoose,
    required this.onReset,
  });

  final String label;
  final String? url;
  final double aspectRatio;
  final String chooseLabel;
  final bool canReset;
  final bool busy;
  final VoidCallback onChoose;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return PikoSettingsField(
      label: label,
      stackControl: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AspectRatio(
            aspectRatio: aspectRatio,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(PikoRadii.md),
              child: url == null
                  ? ColoredBox(color: colors.hoverBg)
                  : PikoMediaImage(
                      url: url!,
                      fit: BoxFit.cover,
                      cacheWidth: 900,
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: <Widget>[
              PikoButton(
                label: chooseLabel,
                size: PikoButtonSize.sm,
                variant: PikoButtonVariant.secondary,
                icon: LucideIcons.upload,
                loading: busy,
                onPressed: busy ? null : onChoose,
              ),
              if (canReset)
                PikoButton(
                  label: 'Use main banner',
                  size: PikoButtonSize.sm,
                  variant: PikoButtonVariant.ghost,
                  onPressed: busy ? null : onReset,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
