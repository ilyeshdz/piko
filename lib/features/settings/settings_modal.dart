import 'dart:async';
import 'dart:io';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/cache/piko_cache_store.dart';
import '../../core/models/profile.dart';
import '../../core/network/yapin_media_url.dart';
import '../../core/platform/native_media_bridge.dart';
import '../../ui/piko_ui.dart';
import '../auth/auth_controller.dart';
import '../workspace/widgets/message_formatters.dart';
import '../workspace/workspace_controller.dart';
import 'settings_controller.dart';

enum SettingsTab {
  profile('Profile', LucideIcons.userRound),
  account('Account', LucideIcons.shield),
  privacy('Privacy', LucideIcons.eye),
  appearance('Appearance', LucideIcons.brush),
  chat('Chat', LucideIcons.messageCircle),
  keybinds('Keybinds', LucideIcons.keyboard),
  advanced('Advanced', LucideIcons.slidersHorizontal);

  const SettingsTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

const List<String> _accentSwatches = <String>[
  '#4E5CF6',
  '#10B981',
  '#F59E0B',
  '#EC4899',
  '#3B82F6',
  '#8B5CF6',
  '#14B8A6',
  '#EF4444',
];

String _titleCase(String value) {
  return value
      .split(RegExp(r'[-_ ]+'))
      .where((part) => part.isNotEmpty)
      .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
      .join(' ');
}

/// Two-pane Settings dialog with searchable navigation and a live
/// Profile preview card (Screenshot 2).
class SettingsModal extends ConsumerStatefulWidget {
  const SettingsModal({super.key, this.initialTab = SettingsTab.profile});

  final SettingsTab initialTab;

  static Future<void> show(
    BuildContext context, {
    SettingsTab initialTab = SettingsTab.profile,
  }) {
    return showPikoDialog<void>(
      context: context,
      barrierLabel: 'Settings',
      builder: (_) => SettingsModal(initialTab: initialTab),
    );
  }

  @override
  ConsumerState<SettingsModal> createState() => _SettingsModalState();
}

class _SettingsModalState extends ConsumerState<SettingsModal> {
  late SettingsTab _activeTab = widget.initialTab;
  final _searchController = TextEditingController();
  late final TextEditingController _displayNameController;
  late final TextEditingController _pronounsController;
  late final TextEditingController _statusController;
  late final TextEditingController _bioController;
  late final TextEditingController _accentHexController;
  late final TextEditingController _accentHex2Controller;
  late final TextEditingController _avatarDecoController;
  late final TextEditingController _profileEffectController;
  late final TextEditingController _nameBannerController;
  late final TextEditingController _primaryColorController;
  final FocusNode _keybindCaptureFocus = FocusNode();
  bool _saving = false;
  String? _capturingKeybind;
  String? _saveError;
  PikoCacheStats? _cacheStats;
  late String _avatarDecoDraft;
  late String _profileEffectDraft;
  late String _nameBannerDraft;
  late YapinNameStyle _nameStyleDraft;
  PickedLocalFile? _avatarFile;
  PickedLocalFile? _bannerFile;
  bool _avatarRemoved = false;
  bool _bannerRemoved = false;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(workspaceControllerProvider).currentProfile;
    _displayNameController = TextEditingController(
      text: profile?.effectiveName ?? '',
    );
    _pronounsController = TextEditingController(text: profile?.pronouns ?? '');
    _statusController = TextEditingController(
      text: profile?.customStatus ?? '',
    );
    _bioController = TextEditingController(text: profile?.bio ?? '');
    _accentHexController = TextEditingController(
      text: profile?.accentColor ?? '#4E5CF6',
    );
    _accentHex2Controller = TextEditingController(
      text: profile?.accentColor2 ?? '#29305F',
    );
    _avatarDecoDraft = profile?.avatarDeco ?? '';
    _profileEffectDraft = profile?.profileEffect ?? '';
    _nameBannerDraft = profile?.nameBanner ?? '';
    _avatarDecoController = TextEditingController(text: _avatarDecoDraft);
    _profileEffectController = TextEditingController(text: _profileEffectDraft);
    _nameBannerController = TextEditingController(text: _nameBannerDraft);
    _nameStyleDraft = profile?.nameStyle ?? const YapinNameStyle();
    _primaryColorController = TextEditingController(
      text: ref.read(settingsControllerProvider).primaryColorHex,
    );
    _refreshCacheStats();
  }

  Future<void> _refreshCacheStats() async {
    final stats = await ref.read(pikoCacheStoreProvider).getStats();
    if (mounted) setState(() => _cacheStats = stats);
  }

  Future<void> _clearCache() async {
    await ref.read(pikoCacheStoreProvider).clearAll();
    if (!mounted) return;
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    await _refreshCacheStats();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _displayNameController.dispose();
    _pronounsController.dispose();
    _statusController.dispose();
    _bioController.dispose();
    _accentHexController.dispose();
    _accentHex2Controller.dispose();
    _avatarDecoController.dispose();
    _profileEffectController.dispose();
    _nameBannerController.dispose();
    _primaryColorController.dispose();
    _keybindCaptureFocus.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    final error = await ref
        .read(workspaceControllerProvider.notifier)
        .updateMyProfile(
          displayName: _displayNameController.text.trim(),
          pronouns: _pronounsController.text.trim(),
          customStatus: _statusController.text.trim(),
          bio: _bioController.text.trim(),
          accentColor: _accentHexController.text.trim(),
          accentColor2: _accentHex2Controller.text.trim(),
          avatarPath: _avatarRemoved ? '' : null,
          bannerPath: _bannerRemoved ? '' : null,
          avatarFile: _avatarFile,
          bannerFile: _bannerFile,
          avatarDeco: _avatarDecoDraft,
          profileEffect: _profileEffectDraft,
          nameBanner: _nameBannerDraft,
          nameStyle: _nameStyleDraft,
        );
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _saveError = error;
      });
      return;
    }
    setState(() {
      _saving = false;
      _avatarFile = null;
      _bannerFile = null;
      _avatarRemoved = false;
      _bannerRemoved = false;
    });
  }

  bool _hasProfileChanges(YapinProfile? profile) {
    return _displayNameController.text.trim() !=
            (profile?.effectiveName ?? '') ||
        _pronounsController.text.trim() != (profile?.pronouns ?? '') ||
        _statusController.text.trim() != (profile?.customStatus ?? '') ||
        _bioController.text.trim() != (profile?.bio ?? '') ||
        _accentHexController.text.trim() !=
            (profile?.accentColor ?? '#4E5CF6') ||
        _accentHex2Controller.text.trim() !=
            (profile?.accentColor2 ?? '#29305F') ||
        _avatarDecoDraft != (profile?.avatarDeco ?? '') ||
        _profileEffectDraft != (profile?.profileEffect ?? '') ||
        _nameBannerDraft != (profile?.nameBanner ?? '') ||
        _nameStyleDraft != (profile?.nameStyle ?? const YapinNameStyle()) ||
        _avatarFile != null ||
        _bannerFile != null ||
        _avatarRemoved ||
        _bannerRemoved;
  }

  void _resetProfileDraft(YapinProfile? profile) {
    setState(() {
      _displayNameController.text = profile?.effectiveName ?? '';
      _pronounsController.text = profile?.pronouns ?? '';
      _statusController.text = profile?.customStatus ?? '';
      _bioController.text = profile?.bio ?? '';
      _accentHexController.text = profile?.accentColor ?? '#4E5CF6';
      _accentHex2Controller.text = profile?.accentColor2 ?? '#29305F';
      _avatarDecoDraft = profile?.avatarDeco ?? '';
      _profileEffectDraft = profile?.profileEffect ?? '';
      _nameBannerDraft = profile?.nameBanner ?? '';
      _avatarDecoController.text = _avatarDecoDraft;
      _profileEffectController.text = _profileEffectDraft;
      _nameBannerController.text = _nameBannerDraft;
      _nameStyleDraft = profile?.nameStyle ?? const YapinNameStyle();
      _avatarFile = null;
      _bannerFile = null;
      _avatarRemoved = false;
      _bannerRemoved = false;
      _saveError = null;
    });
  }

  Future<void> _pickProfileImage({required bool banner}) async {
    final files = await ref.read(nativeMediaBridgeProvider).pickFiles();
    if (!mounted || files.isEmpty) return;
    final file = files.first;
    if (!file.isImage) {
      setState(() => _saveError = 'Choose an image file for your profile.');
      return;
    }
    setState(() {
      if (banner) {
        _bannerFile = file;
        _bannerRemoved = false;
      } else {
        _avatarFile = file;
        _avatarRemoved = false;
      }
      _saveError = null;
    });
  }

  void _setNameStyle(YapinNameStyle next) {
    setState(() => _nameStyleDraft = next);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final workspace = ref.watch(workspaceControllerProvider);
    final profile = workspace.currentProfile;
    final query = _searchController.text.trim().toLowerCase();

    final accountTabs = <SettingsTab>[SettingsTab.account, SettingsTab.privacy]
        .where((t) => query.isEmpty || t.label.toLowerCase().contains(query))
        .toList();

    final appTabs =
        <SettingsTab>[
              SettingsTab.appearance,
              SettingsTab.chat,
              SettingsTab.keybinds,
              SettingsTab.advanced,
            ]
            .where(
              (t) => query.isEmpty || t.label.toLowerCase().contains(query),
            )
            .toList();

    return PikoModalFrame(
      maxWidth: 960,
      maxHeight: 670,
      backgroundColor: colors.chatBg,
      child: Row(
        children: <Widget>[
          // Left Navigation Rail
          Container(
            width: 236,
            color: colors.sidebarBg,
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                PikoInput(
                  controller: _searchController,
                  hintText: 'Search settings...',
                  prefixIcon: LucideIcons.search,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                InkWell(
                  borderRadius: BorderRadius.circular(PikoRadii.md),
                  onTap: () => setState(() => _activeTab = SettingsTab.profile),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _activeTab == SettingsTab.profile
                          ? colors.activeItemBg
                          : colors.composerBg,
                      borderRadius: BorderRadius.circular(PikoRadii.md),
                      border: Border.all(color: colors.border),
                    ),
                    child: Row(
                      children: <Widget>[
                        PikoAvatar(
                          initials: profile?.initials ?? 'P',
                          imageUrl: YapinMediaUrlBuilder.resolve(
                            'avatars',
                            profile?.avatarPath,
                          ),
                          radius: 17,
                          tint: parseHexColor(profile?.accentColor),
                          presenceStatus: ref
                              .watch(settingsControllerProvider)
                              .presenceStatus,
                          cutoutColor: _activeTab == SettingsTab.profile
                              ? colors.activeItemBg
                              : colors.composerBg,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                profile?.effectiveName ?? 'User',
                                style: TextStyle(
                                  color: colors.textPrimary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                'Edit your profile',
                                style: TextStyle(
                                  color: colors.textMuted,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView(
                    children: <Widget>[
                      if (accountTabs.isNotEmpty) ...<Widget>[
                        _SidebarGroupLabel('Your account'),
                        for (final tab in accountTabs) _navRow(tab),
                        const SizedBox(height: 12),
                      ],
                      if (appTabs.isNotEmpty) ...<Widget>[
                        _SidebarGroupLabel('App settings'),
                        for (final tab in appTabs) _navRow(tab),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(width: 1, color: colors.border),
          // Right Content Pane
          Expanded(
            child: Column(
              children: <Widget>[
                Container(
                  height: 54,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: colors.border)),
                  ),
                  child: Row(
                    children: <Widget>[
                      Text(
                        _activeTab.label,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      PikoIconButton(
                        icon: LucideIcons.x,
                        tooltip: 'Close',
                        shortcuts: const <String>['ESC'],
                        tooltipDirection: PikoTooltipDirection.bottom,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    children: <Widget>[
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(24),
                          child: _buildTabBody(context, profile),
                        ),
                      ),
                      if (_activeTab == SettingsTab.profile &&
                          _hasProfileChanges(profile))
                        PikoUnsavedChangesBar(
                          onReset: () => _resetProfileDraft(profile),
                          onSave: _saveProfile,
                          loading: _saving,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _navRow(SettingsTab tab) {
    return _SettingsNavRow(
      tab: tab,
      selected: _activeTab == tab,
      onTap: () => setState(() => _activeTab = tab),
    );
  }

  Widget _buildTabBody(BuildContext context, YapinProfile? profile) {
    return switch (_activeTab) {
      SettingsTab.profile => _buildProfileTab(context, profile),
      SettingsTab.account => _buildAccountTab(context, profile),
      SettingsTab.privacy => _buildPrivacyTab(context),
      SettingsTab.appearance => _buildAppearanceTab(context),
      SettingsTab.chat => _buildChatTab(context),
      SettingsTab.keybinds => _buildKeybindsTab(context),
      SettingsTab.advanced => _buildAdvancedTab(context),
    };
  }

  Widget _buildProfileTab(BuildContext context, YapinProfile? profile) {
    final colors = context.pikoColors;
    final settings = ref.watch(settingsControllerProvider);

    final previewProfile =
        (profile ?? const YapinProfile(id: 'preview', username: 'user'))
            .copyWith(
              displayName: _displayNameController.text.trim().isEmpty
                  ? profile?.username
                  : _displayNameController.text.trim(),
              pronouns: _pronounsController.text.trim(),
              customStatus: _statusController.text.trim(),
              bio: _bioController.text.trim(),
              accentColor: _accentHexController.text.trim(),
              accentColor2: _accentHex2Controller.text.trim(),
              avatarPath: _avatarRemoved ? null : profile?.avatarPath,
              bannerPath: _bannerRemoved ? null : profile?.bannerPath,
              avatarDeco: _avatarDecoDraft.isEmpty ? null : _avatarDecoDraft,
              profileEffect: _profileEffectDraft.isEmpty
                  ? null
                  : _profileEffectDraft,
              nameBanner: _nameBannerDraft.isEmpty ? null : _nameBannerDraft,
              nameStyle: _nameStyleDraft.isEmpty ? null : _nameStyleDraft,
            );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // Left customization form
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Profile customization',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Edit your profile appearance and see a live preview.',
                style: TextStyle(color: colors.textMuted, fontSize: 12.5),
              ),
              const SizedBox(height: 14),
              PikoInput(
                label: 'Display name',
                controller: _displayNameController,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              PikoInput(
                label: 'Pronouns',
                hintText: 'they/them, he/him, she/her...',
                controller: _pronounsController,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              PikoInput(
                label: 'Custom status',
                hintText: 'What are you up to?',
                controller: _statusController,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              PikoInput(
                label: 'Bio',
                hintText: 'Tell people a bit about yourself',
                controller: _bioController,
                maxLines: 3,
                minLines: 2,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              Text(
                'Accent color',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              PikoColorSwatchPicker(
                swatches: _accentSwatches,
                selectedHex: _accentHexController.text,
                swatchSize: 26,
                onSelected: (hex) =>
                    setState(() => _accentHexController.text = hex),
              ),
              const SizedBox(height: 10),
              PikoInput(
                controller: _accentHexController,
                monospace: true,
                hintText: '#4E5CF6',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              PikoSettingsField(
                label: 'Second profile color',
                child: PikoColorSwatchPicker(
                  swatches: _accentSwatches,
                  selectedHex: _accentHex2Controller.text,
                  swatchSize: 24,
                  onSelected: (hex) => setState(() {
                    _accentHex2Controller.text = hex;
                  }),
                ),
              ),
              const SizedBox(height: 8),
              PikoSettingsField(
                label: 'Avatar decoration',
                child: PikoDropdown<String>(
                  value: _avatarDecoDraft,
                  items: <String>[
                    '',
                    'halo',
                    'crown',
                    'flames',
                    'cat',
                    'hearts',
                    'horns',
                    'laurel',
                    'snow',
                    'stars',
                    'lightning',
                    'wings',
                    'headphones',
                    'fx:glow',
                    'fx:rainbow',
                    'fx:fire',
                    'fx:ice',
                    'fx:gold',
                    'fx:sparkle',
                    'fx:galaxy',
                    'fx:neon',
                    'fx:hearts',
                    'fx:toxic',
                    if (_avatarDecoDraft.isNotEmpty &&
                        !<String>{
                          'halo',
                          'crown',
                          'flames',
                          'cat',
                          'hearts',
                          'horns',
                          'laurel',
                          'snow',
                          'stars',
                          'lightning',
                          'wings',
                          'headphones',
                          'fx:glow',
                          'fx:rainbow',
                          'fx:fire',
                          'fx:ice',
                          'fx:gold',
                          'fx:sparkle',
                          'fx:galaxy',
                          'fx:neon',
                          'fx:hearts',
                          'fx:toxic',
                        }.contains(_avatarDecoDraft))
                      _avatarDecoDraft,
                  ],
                  labelBuilder: (value) => value.isEmpty
                      ? 'None'
                      : value.startsWith('fx:')
                      ? 'Animated ${value.substring(3)} ring'
                      : value.startsWith('c:')
                      ? 'Community decoration'
                      : _titleCase(value),
                  onChanged: (value) => setState(() {
                    _avatarDecoDraft = value;
                    _avatarDecoController.text = value;
                  }),
                ),
              ),
              const SizedBox(height: 8),
              PikoInput(
                label: 'Community decoration path',
                hintText: 'c:community/decoration.svg',
                controller: _avatarDecoController,
                onChanged: (value) => setState(() => _avatarDecoDraft = value),
              ),
              const SizedBox(height: 12),
              PikoSettingsField(
                label: 'Profile background effect',
                child: PikoDropdown<String>(
                  value: _profileEffectDraft,
                  items: <String>[
                    '',
                    'staff',
                    'advent',
                    'starry-night',
                    'embers',
                    if (_profileEffectDraft.isNotEmpty &&
                        !const <String>{
                          'staff',
                          'advent',
                          'starry-night',
                          'embers',
                        }.contains(_profileEffectDraft))
                      _profileEffectDraft,
                  ],
                  labelBuilder: (value) => value.isEmpty
                      ? 'None'
                      : value.startsWith('p:')
                      ? 'Community effect'
                      : _titleCase(value),
                  onChanged: (value) => setState(() {
                    _profileEffectDraft = value;
                    _profileEffectController.text = value;
                  }),
                ),
              ),
              const SizedBox(height: 8),
              PikoInput(
                label: 'Community effect path',
                hintText: 'p:community/effect.svg',
                controller: _profileEffectController,
                onChanged: (value) =>
                    setState(() => _profileEffectDraft = value),
              ),
              const SizedBox(height: 12),
              PikoSettingsField(
                label: 'Nameplate',
                child: PikoDropdown<String>(
                  value: _nameBannerDraft,
                  items: <String>[
                    '',
                    'advent',
                    'advent_lights',
                    'ember',
                    'candy',
                    'ocean',
                    'neon',
                    'sakura',
                    'storm',
                    'frost',
                    'void',
                    'toxic',
                    'synth',
                    'matrix',
                    'lava',
                    'cosmos',
                    'royal',
                    'midnight',
                    if (_nameBannerDraft.isNotEmpty &&
                        !const <String>{
                          'advent',
                          'advent_lights',
                          'ember',
                          'candy',
                          'ocean',
                          'neon',
                          'sakura',
                          'storm',
                          'frost',
                          'void',
                          'toxic',
                          'synth',
                          'matrix',
                          'lava',
                          'cosmos',
                          'royal',
                          'midnight',
                        }.contains(_nameBannerDraft))
                      _nameBannerDraft,
                  ],
                  labelBuilder: (value) => value.isEmpty
                      ? 'None'
                      : value.startsWith('c:')
                      ? 'Community nameplate'
                      : _titleCase(value),
                  onChanged: (value) => setState(() {
                    _nameBannerDraft = value;
                    _nameBannerController.text = value;
                  }),
                ),
              ),
              const SizedBox(height: 8),
              PikoInput(
                label: 'Community nameplate path',
                hintText: 'c:community/nameplate.gif',
                controller: _nameBannerController,
                onChanged: (value) => setState(() => _nameBannerDraft = value),
              ),
              const SizedBox(height: 12),
              PikoSettingsField(
                label: 'Name font',
                child: PikoDropdown<String>(
                  value: _nameStyleDraft.font ?? 'rounded',
                  items: YapinNameStyle.validFonts.toList(),
                  labelBuilder: _titleCase,
                  onChanged: (value) =>
                      _setNameStyle(_nameStyleDraft.copyWith(font: value)),
                ),
              ),
              const SizedBox(height: 8),
              PikoSettingsField(
                label: 'Name animation',
                child: PikoDropdown<String>(
                  value: _nameStyleDraft.animation ?? '',
                  items: <String>['', ...YapinNameStyle.validAnimations],
                  labelBuilder: (value) =>
                      value.isEmpty ? 'None' : _titleCase(value),
                  onChanged: (value) => _setNameStyle(
                    _nameStyleDraft.copyWith(
                      animation: value.isEmpty ? null : value,
                      animationUntil: null,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              PikoSettingsField(
                label: 'Name color',
                child: PikoColorSwatchPicker(
                  swatches: _accentSwatches,
                  selectedHex: _nameStyleDraft.color ?? '#FFFFFF',
                  swatchSize: 24,
                  onSelected: (hex) =>
                      _setNameStyle(_nameStyleDraft.copyWith(color: hex)),
                ),
              ),
              const SizedBox(height: 8),
              PikoSettingsField(
                label: 'Second name color',
                child: PikoColorSwatchPicker(
                  swatches: _accentSwatches,
                  selectedHex: _nameStyleDraft.color2 ?? '#29305F',
                  swatchSize: 24,
                  onSelected: (hex) => _setNameStyle(
                    _nameStyleDraft.copyWith(
                      color: _nameStyleDraft.color ?? '#FFFFFF',
                      color2: hex,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              PikoButton(
                label: 'Reset name style',
                variant: PikoButtonVariant.ghost,
                size: PikoButtonSize.sm,
                onPressed: () => _setNameStyle(const YapinNameStyle()),
              ),
              if (_saveError != null) ...<Widget>[
                const SizedBox(height: 12),
                PikoBanner(
                  message: _saveError!,
                  variant: PikoBannerVariant.danger,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 28),
        // Right live Profile preview card
        SizedBox(
          width: 280,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Profile preview',
                style: TextStyle(
                  color: colors.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              PikoProfilePreview(
                profile: previewProfile,
                presenceStatus: settings.presenceStatus,
                avatarImageProvider: _avatarRemoved
                    ? null
                    : (_avatarFile == null
                          ? null
                          : FileImage(File(_avatarFile!.path))),
                bannerImageProvider: _bannerRemoved
                    ? null
                    : (_bannerFile == null
                          ? null
                          : FileImage(File(_bannerFile!.path))),
                onPickAvatar: () => _pickProfileImage(banner: false),
                onPickBanner: () => _pickProfileImage(banner: true),
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: PikoButton(
                      label: 'Remove picture',
                      variant: PikoButtonVariant.ghost,
                      size: PikoButtonSize.sm,
                      onPressed: () => setState(() {
                        _avatarFile = null;
                        _avatarRemoved = true;
                      }),
                    ),
                  ),
                  Expanded(
                    child: PikoButton(
                      label: 'Remove banner',
                      variant: PikoButtonVariant.ghost,
                      size: PikoButtonSize.sm,
                      onPressed: () => setState(() {
                        _bannerFile = null;
                        _bannerRemoved = true;
                      }),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAccountTab(BuildContext context, YapinProfile? profile) {
    final auth = ref.watch(authControllerProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _InfoCard(
          rows: <Widget>[
            _InfoRow(
              label: 'Mode',
              value: auth.status == AuthStatus.demo
                  ? 'Demo Workspace (local)'
                  : "Live Yapin' Account",
            ),
            _InfoRow(
              label: 'User ID',
              value: profile?.id ?? auth.session?.user.id ?? '—',
              monospace: true,
              trailing: PikoButton(
                label: 'Copy',
                variant: PikoButtonVariant.secondary,
                size: PikoButtonSize.sm,
                onPressed: () =>
                    Clipboard.setData(ClipboardData(text: profile?.id ?? '')),
              ),
            ),
            _InfoRow(
              label: 'Device ID',
              value: auth.deviceId ?? '—',
              monospace: true,
            ),
          ],
        ),
        const SizedBox(height: 18),
        PikoButton(
          label: 'Sign out',
          variant: PikoButtonVariant.danger,
          icon: LucideIcons.logOut,
          onPressed: () async {
            Navigator.of(context).pop();
            await ref.read(authControllerProvider.notifier).signOut();
          },
        ),
      ],
    );
  }

  Widget _buildPrivacyTab(BuildContext context) {
    final colors = context.pikoColors;
    final workspace = ref.watch(workspaceControllerProvider);
    final blockedIds = workspace.blockedUserIds.toList();

    return PikoSettingsSection(
      title: 'Blocked users',
      description: 'Blocked users cannot message you directly.',
      child: blockedIds.isEmpty
          ? Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colors.composerBg,
                borderRadius: BorderRadius.circular(PikoRadii.md),
                border: Border.all(color: colors.border),
              ),
              child: Text(
                'You have not blocked anyone.',
                style: TextStyle(color: colors.textMuted, fontSize: 13),
              ),
            )
          : Column(
              children: <Widget>[
                for (final uid in blockedIds) ...<Widget>[
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: colors.composerBg,
                      borderRadius: BorderRadius.circular(PikoRadii.md),
                      border: Border.all(color: colors.border),
                    ),
                    child: Row(
                      children: <Widget>[
                        PikoAvatar(
                          initials: workspace.profiles[uid]?.initials ?? '?',
                          imageUrl: YapinMediaUrlBuilder.resolve(
                            'avatars',
                            workspace.profiles[uid]?.avatarPath,
                          ),
                          radius: 15,
                          tint: parseHexColor(
                            workspace.profiles[uid]?.accentColor,
                          ),
                          cutoutColor: colors.composerBg,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                workspace.profiles[uid]?.effectiveName ?? uid,
                                style: TextStyle(
                                  color: colors.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (workspace.profiles[uid]?.handle != null)
                                Text(
                                  workspace.profiles[uid]!.handle,
                                  style: TextStyle(
                                    color: colors.textMuted,
                                    fontSize: 11.5,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                          ),
                        ),
                        PikoButton(
                          label: 'Unblock',
                          variant: PikoButtonVariant.secondary,
                          size: PikoButtonSize.sm,
                          onPressed: () => ref
                              .read(workspaceControllerProvider.notifier)
                              .toggleBlockUser(uid),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  Widget _buildAppearanceTab(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    final colors = context.pikoColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        PikoSettingsSection(
          title: 'Theme',
          child: Row(
            children: <Widget>[
              for (final preset in PikoThemePreset.values) ...<Widget>[
                Expanded(
                  child: _ThemeCard(
                    preset: preset,
                    selected: settings.themePreset == preset,
                    onTap: () => ref
                        .read(settingsControllerProvider.notifier)
                        .setThemePreset(preset),
                  ),
                ),
                if (preset != PikoThemePreset.values.last)
                  const SizedBox(width: 12),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Primary color',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        PikoColorSwatchPicker(
          swatches: _accentSwatches,
          selectedHex: settings.primaryColorHex,
          swatchSize: 30,
          spacing: 9,
          onSelected: (hex) {
            _primaryColorController.text = hex;
            ref.read(settingsControllerProvider.notifier).setPrimaryColor(hex);
          },
        ),
        const SizedBox(height: 12),
        PikoSettingsField(
          label: 'Custom primary color',
          description: 'Enter a hex color such as #4E5CF6.',
          child: PikoInput(
            controller: _primaryColorController,
            hintText: '#4E5CF6',
            monospace: true,
            prefix: Padding(
              padding: const EdgeInsets.all(10),
              child: Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color:
                      parseHexColor(_primaryColorController.text) ??
                      colors.accent,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.borderStrong),
                ),
              ),
            ),
            suffix: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: parseHexColor(_primaryColorController.text) == null
                  ? Icon(
                      LucideIcons.circleAlert,
                      size: 16,
                      color: colors.danger,
                    )
                  : Icon(LucideIcons.check, size: 16, color: colors.online),
            ),
            onChanged: (value) {
              setState(() {});
              if (parseHexColor(value) != null) {
                ref
                    .read(settingsControllerProvider.notifier)
                    .setPrimaryColor(value);
              }
            },
          ),
        ),
        const SizedBox(height: 12),
        PikoSettingsField(
          label: 'Interface font',
          child: PikoDropdown<String>(
            value: settings.fontFamily,
            items: const <String>['Default', 'Arial', 'Georgia', 'Courier New'],
            labelBuilder: (font) => font,
            onChanged: ref
                .read(settingsControllerProvider.notifier)
                .setFontFamily,
          ),
        ),
        const SizedBox(height: 22),
        Divider(color: colors.border),
        const SizedBox(height: 10),
        PikoSettingTile(
          title: 'Compact message mode',
          description: 'Reduce vertical spacing between messages to fit more history on screen.',
          trailing: PikoSwitch(
            value: settings.compactMode,
            onChanged: (_) => ref
                .read(settingsControllerProvider.notifier)
                .toggleCompactMode(),
          ),
        ),
        PikoSettingTile(
          title: 'Higher text contrast',
          description:
              'Use stronger text colors across the app for easier reading.',
          trailing: PikoSwitch(
            value: settings.highContrast,
            onChanged: (_) => ref
                .read(settingsControllerProvider.notifier)
                .toggleHighContrast(),
          ),
        ),
        const SizedBox(height: 16),
        Divider(color: colors.border),
        const SizedBox(height: 14),
        PikoSettingsSection(
          title: 'Decorative features & motion',
          description: 'Hide cosmetic overlays or pause animated text effects across members, DMs, and profiles.',
          child: Column(
            children: <Widget>[
              PikoSettingTile(
                title: 'Disable all decorative features',
                description: 'Turns off nameplates, profile effects, avatar decorations, custom username styles, and text effects.',
                trailing: PikoSwitch(
                  value: settings.disableAllDecorations,
                  onChanged: (_) => ref
                      .read(settingsControllerProvider.notifier)
                      .toggleDisableAllDecorations(),
                ),
              ),
              PikoSettingTile(
                title: 'Nameplates',
                description: 'Show banner artwork behind member and DM rows.',
                trailing: PikoSwitch(
                  value:
                      !settings.disableAllDecorations &&
                      settings.showNameplates,
                  onChanged: settings.disableAllDecorations
                      ? null
                      : (_) => ref
                            .read(settingsControllerProvider.notifier)
                            .toggleShowNameplates(),
                ),
              ),
              PikoSettingTile(
                title: 'Profile effects',
                description:
                    'Show animated or seasonal profile card backdrops.',
                trailing: PikoSwitch(
                  value:
                      !settings.disableAllDecorations &&
                      settings.showProfileEffects,
                  onChanged: settings.disableAllDecorations
                      ? null
                      : (_) => ref
                            .read(settingsControllerProvider.notifier)
                            .toggleShowProfileEffects(),
                ),
              ),
              PikoSettingTile(
                title: 'Avatar decorations',
                description: 'Show frames, hats, and glowing rings on avatars.',
                trailing: PikoSwitch(
                  value:
                      !settings.disableAllDecorations &&
                      settings.showAvatarDecorations,
                  onChanged: settings.disableAllDecorations
                      ? null
                      : (_) => ref
                            .read(settingsControllerProvider.notifier)
                            .toggleShowAvatarDecorations(),
                ),
              ),
              PikoSettingTile(
                title: 'Custom username styles',
                description: 'Show custom fonts, solid colors, and gradients.',
                trailing: PikoSwitch(
                  value:
                      !settings.disableAllDecorations &&
                      settings.showCustomNameStyles,
                  onChanged: settings.disableAllDecorations
                      ? null
                      : (_) => ref
                            .read(settingsControllerProvider.notifier)
                            .toggleShowCustomNameStyles(),
                ),
              ),
              PikoSettingTile(
                title: 'Username text effects',
                description: 'Animate shine, flow, glow, rainbow, and seasonal text effects.',
                trailing: PikoSwitch(
                  value: settings.cosmeticsConfig.effectiveNameTextEffects,
                  onChanged:
                      (settings.disableAllDecorations ||
                          !settings.showCustomNameStyles ||
                          settings.reduceMotion)
                      ? null
                      : (_) => ref
                            .read(settingsControllerProvider.notifier)
                            .toggleShowNameTextEffects(),
                ),
              ),
              PikoSettingTile(
                title: 'Reduce motion',
                description: 'Pause animated text effects and keep GIF nameplates still on hover.',
                trailing: PikoSwitch(
                  value: settings.reduceMotion,
                  onChanged: (_) => ref
                      .read(settingsControllerProvider.notifier)
                      .toggleReduceMotion(),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildChatTab(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        PikoSettingTile(
          title: 'Press Enter to send',
          description: 'When enabled, Enter sends messages and Shift+Enter inserts a newline.',
          trailing: PikoSwitch(
            value: settings.sendOnEnter,
            onChanged: (_) => ref
                .read(settingsControllerProvider.notifier)
                .toggleSendOnEnter(),
          ),
        ),
        PikoSettingTile(
          title: 'Show typing indicators',
          description:
              'Show who is currently typing beneath the message timeline.',
          trailing: PikoSwitch(
            value: settings.showTypingIndicators,
            onChanged: (_) => ref
                .read(settingsControllerProvider.notifier)
                .toggleTypingIndicators(),
          ),
        ),
      ],
    );
  }

  Widget _buildKeybindsTab(BuildContext context) {
    final colors = context.pikoColors;
    final settings = ref.watch(settingsControllerProvider);
    final primary = !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS
        ? '⌘'
        : 'Ctrl';
    final binds =
        <
          ({
            String id,
            String label,
            String category,
            LogicalKeyboardKey fallback,
            bool shift,
            bool alt,
          })
        >[
          (
            id: 'quickSwitcher',
            label: 'Quick switcher',
            category: 'Navigation',
            fallback: LogicalKeyboardKey.keyK,
            shift: false,
            alt: false,
          ),
          (
            id: 'search',
            label: 'Search messages',
            category: 'Navigation',
            fallback: LogicalKeyboardKey.keyF,
            shift: false,
            alt: false,
          ),
          (
            id: 'settings',
            label: 'Open settings',
            category: 'Application',
            fallback: LogicalKeyboardKey.comma,
            shift: false,
            alt: false,
          ),
          (
            id: 'mute',
            label: 'Mute microphone',
            category: 'Voice',
            fallback: LogicalKeyboardKey.keyM,
            shift: true,
            alt: false,
          ),
          (
            id: 'deafen',
            label: 'Deafen audio',
            category: 'Voice',
            fallback: LogicalKeyboardKey.keyD,
            shift: true,
            alt: false,
          ),
          (
            id: 'voiceRecording',
            label: 'Toggle voice recording',
            category: 'Voice',
            fallback: LogicalKeyboardKey.keyV,
            shift: false,
            alt: true,
          ),
          (
            id: 'gifPicker',
            label: 'Open GIF picker',
            category: 'Composer',
            fallback: LogicalKeyboardKey.keyG,
            shift: false,
            alt: false,
          ),
          (
            id: 'emojiPicker',
            label: 'Open emoji picker',
            category: 'Composer',
            fallback: LogicalKeyboardKey.keyE,
            shift: false,
            alt: false,
          ),
          (
            id: 'stickerPicker',
            label: 'Open sticker picker',
            category: 'Composer',
            fallback: LogicalKeyboardKey.keyS,
            shift: false,
            alt: false,
          ),
          (
            id: 'favoritesPicker',
            label: 'Open favorites picker',
            category: 'Composer',
            fallback: LogicalKeyboardKey.keyF,
            shift: true,
            alt: false,
          ),
        ];
    return PikoSettingsSection(
      title: 'Keyboard shortcuts',
      description: 'Select a shortcut and press a key to change its final key.',
      child: Column(
        children: <Widget>[
          for (final category
              in binds.map((bind) => bind.category).toSet()) ...<Widget>[
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 14, bottom: 4),
                child: Text(
                  category.toUpperCase(),
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .7,
                  ),
                ),
              ),
            ),
            for (final bind in binds.where((item) => item.category == category))
              Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: colors.border)),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        bind.label,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    Focus(
                      focusNode: _capturingKeybind == bind.id
                          ? _keybindCaptureFocus
                          : null,
                      onKeyEvent: (node, event) {
                        if (_capturingKeybind != bind.id ||
                            event is! KeyDownEvent) {
                          return KeyEventResult.ignored;
                        }
                        if (event.logicalKey == LogicalKeyboardKey.escape) {
                          setState(() => _capturingKeybind = null);
                        } else if (event.logicalKey !=
                                LogicalKeyboardKey.shiftLeft &&
                            event.logicalKey != LogicalKeyboardKey.shiftRight &&
                            event.logicalKey !=
                                LogicalKeyboardKey.controlLeft &&
                            event.logicalKey !=
                                LogicalKeyboardKey.controlRight &&
                            event.logicalKey != LogicalKeyboardKey.metaLeft &&
                            event.logicalKey != LogicalKeyboardKey.metaRight &&
                            event.logicalKey != LogicalKeyboardKey.altLeft &&
                            event.logicalKey != LogicalKeyboardKey.altRight) {
                          ref
                              .read(settingsControllerProvider.notifier)
                              .setKeybindOverride(
                                bind.id,
                                event.logicalKey.keyId,
                              );
                          setState(() => _capturingKeybind = null);
                        }
                        return KeyEventResult.handled;
                      },
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () {
                            setState(() => _capturingKeybind = bind.id);
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted && _capturingKeybind == bind.id) {
                                _keybindCaptureFocus.requestFocus();
                              }
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: colors.composerBg,
                              borderRadius: BorderRadius.circular(PikoRadii.sm),
                              border: Border.all(
                                color: _capturingKeybind == bind.id
                                    ? colors.accent
                                    : colors.borderStrong,
                              ),
                            ),
                            child: _capturingKeybind == bind.id
                                ? Text(
                                    'Press a key…',
                                    style: TextStyle(
                                      color: colors.accent,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  )
                                : Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      PikoKeycap(primary),
                                      if (bind.shift) ...<Widget>[
                                        const SizedBox(width: 3),
                                        const PikoKeycap('⇧'),
                                      ],
                                      if (bind.alt) ...<Widget>[
                                        const SizedBox(width: 3),
                                        PikoKeycap(
                                          !kIsWeb &&
                                                  defaultTargetPlatform ==
                                                      TargetPlatform.macOS
                                              ? '⌥'
                                              : 'Alt',
                                        ),
                                      ],
                                      const SizedBox(width: 3),
                                      PikoKeycap(
                                        LogicalKeyboardKey.findKeyByKeyId(
                                              settings.keybindOverrides[bind
                                                      .id] ??
                                                  bind.fallback.keyId,
                                            )?.keyLabel ??
                                            bind.fallback.keyLabel,
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              'Server switching uses $primary + 1–9. Press Escape while recording to cancel.',
              style: TextStyle(color: colors.textMuted, fontSize: 11.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAdvancedTab(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    final colors = context.pikoColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        PikoSettingTile(
          title: 'Prefer Hetzner API mirror',
          description: 'Route PostgREST/RPC calls to api.yapper.website with automatic fallback to Supabase.',
          trailing: PikoSwitch(
            value: settings.useHetznerProxy,
            onChanged: (_) => ref
                .read(settingsControllerProvider.notifier)
                .toggleHetznerProxy(),
          ),
        ),
        PikoSettingTile(
          title: 'Realtime binary ?v=2 codec',
          description: 'Use Yapin\'s MessagePack + dictionary WebSocket wire format on next live connection.',
          trailing: PikoSwitch(
            value: settings.useBinaryRealtime,
            onChanged: (_) => ref
                .read(settingsControllerProvider.notifier)
                .toggleBinaryRealtime(),
          ),
        ),
        PikoSettingTile(
          title: 'Developer mode',
          description: 'Show internal IDs and protocol diagnostics.',
          trailing: PikoSwitch(
            value: settings.developerMode,
            onChanged: (_) => ref
                .read(settingsControllerProvider.notifier)
                .toggleDeveloperMode(),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Local cache',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                _cacheStats == null
                    ? 'Checking cached data…'
                    : '${_cacheStats!.profileCount} profiles · ${_cacheStats!.emojiCount} emoji · ${_cacheStats!.formattedSize}',
                style: TextStyle(color: colors.textSecondary, fontSize: 12),
              ),
            ),
            PikoButton(
              label: 'Clear cache',
              size: PikoButtonSize.sm,
              variant: PikoButtonVariant.secondary,
              onPressed: _clearCache,
            ),
          ],
        ),
      ],
    );
  }
}

class _SettingsNavRow extends StatefulWidget {
  const _SettingsNavRow({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final SettingsTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SettingsNavRow> createState() => _SettingsNavRowState();
}

class _SettingsNavRowState extends State<_SettingsNavRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final bg = widget.selected
        ? colors.activeItemBg
        : (_hovered ? colors.hoverBg : Colors.transparent);
    final fg = widget.selected || _hovered
        ? colors.textPrimary
        : colors.textSecondary;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(PikoRadii.sm),
            ),
            child: Row(
              children: <Widget>[
                Icon(widget.tab.icon, size: 16, color: fg),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    widget.tab.label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fg,
                      fontSize: 13.5,
                      fontWeight: widget.selected
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarGroupLabel extends StatelessWidget {
  const _SidebarGroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 5),
      child: Text(
        text,
        style: TextStyle(
          color: context.pikoColors.textMuted,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ThemeCard extends StatefulWidget {
  const _ThemeCard({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final PikoThemePreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_ThemeCard> createState() => _ThemeCardState();
}

class _ThemeCardState extends State<_ThemeCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final activeColors = context.pikoColors;
    final palette = PikoColors.forPreset(widget.preset);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _hovered
                ? activeColors.hoverBg
                : activeColors.surfaceElevated,
            borderRadius: BorderRadius.circular(PikoRadii.lg),
            border: Border.all(
              color: widget.selected
                  ? activeColors.accent
                  : (_hovered
                        ? activeColors.borderStrong
                        : activeColors.border),
              width: widget.selected ? 1.8 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                height: 48,
                decoration: BoxDecoration(
                  color: palette.chatBg,
                  borderRadius: BorderRadius.circular(PikoRadii.sm),
                  border: Border.all(color: palette.borderStrong),
                ),
                child: Row(
                  children: <Widget>[
                    Container(width: 14, color: palette.railBg),
                    Container(width: 28, color: palette.sidebarBg),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            Container(
                              height: 5,
                              width: 34,
                              decoration: BoxDecoration(
                                color: palette.accent,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                            const SizedBox(height: 5),
                            Container(
                              height: 4,
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: palette.textMuted.withValues(
                                  alpha: 0.45,
                                ),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                widget.preset.label,
                style: TextStyle(
                  color: activeColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                widget.preset.description,
                style: TextStyle(color: activeColors.textMuted, fontSize: 11),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(PikoRadii.lg),
        border: Border.all(color: colors.border),
      ),
      child: Column(children: rows),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    this.monospace = false,
    this.trailing,
  });

  final String label;
  final String value;
  final bool monospace;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                SelectableText(
                  value,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: monospace ? 12 : 13.5,
                    fontFamily: monospace ? 'monospace' : null,
                  ),
                ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
