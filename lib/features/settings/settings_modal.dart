import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts_lite.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/cache/piko_cache_store.dart';
import '../../core/keyboard/shortcut_labels.dart';
import '../../core/models/emoji.dart';
import '../../core/models/media_picker.dart';
import '../../core/models/profile.dart';
import '../../core/models/server_member_profile.dart';
import '../../core/models/yapin_privacy_settings.dart';
import '../../core/models/yapin_authorized_app.dart';
import '../../core/network/yapin_media_url.dart';
import '../../core/platform/native_media_bridge.dart';
import '../../core/platform/window_bridge.dart';
import '../../ui/piko_ui.dart';
import '../auth/auth_controller.dart';
import '../updates/update_controller.dart';
import '../voice/voice_settings.dart';
import '../workspace/widgets/message_formatters.dart';
import '../workspace/widgets/composer_media_picker.dart';
import '../workspace/workspace_controller.dart';
import 'settings_controller.dart';
import 'privacy_settings_controller.dart';
import 'notification_preferences_controller.dart';
import 'authorized_apps_controller.dart';
import 'custom_theme.dart';
import 'custom_theme_library.dart';
import 'custom_theme_editor.dart';

part 'profile_customization.dart';

enum SettingsTab {
  profile('Profile', LucideIcons.userRound),
  account('Account', LucideIcons.shield),
  privacy('Privacy', LucideIcons.eye),
  authorizedApps('Authorized Apps', LucideIcons.keyRound),
  appearance('Appearance', LucideIcons.brush),
  themes('Themes', LucideIcons.palette),
  chat('Chat', LucideIcons.messageCircle),
  voice('Voice', LucideIcons.headphones),
  accessibility('Accessibility', LucideIcons.accessibility),
  keybinds('Keybinds', LucideIcons.keyboard),
  updates('Updates', LucideIcons.refreshCw),
  advanced('Advanced', LucideIcons.slidersHorizontal);

  const SettingsTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

const List<String> _accentSwatches = <String>[
  '#A855FF',
  '#4E5CF6',
  '#10B981',
  '#F59E0B',
  '#EC4899',
  '#3B82F6',
  '#14B8A6',
  '#EF4444',
];

const List<String> _quietHourTimeZones = <String>[
  'Africa/Cairo',
  'Africa/Johannesburg',
  'Africa/Lagos',
  'America/Anchorage',
  'America/Chicago',
  'America/Denver',
  'America/Los_Angeles',
  'America/Mexico_City',
  'America/New_York',
  'America/Phoenix',
  'America/Sao_Paulo',
  'America/Toronto',
  'America/Vancouver',
  'Asia/Bangkok',
  'Asia/Dubai',
  'Asia/Hong_Kong',
  'Asia/Jakarta',
  'Asia/Kolkata',
  'Asia/Seoul',
  'Asia/Shanghai',
  'Asia/Singapore',
  'Asia/Tokyo',
  'Australia/Brisbane',
  'Australia/Melbourne',
  'Australia/Perth',
  'Australia/Sydney',
  'Europe/Amsterdam',
  'Europe/Berlin',
  'Europe/London',
  'Europe/Madrid',
  'Europe/Moscow',
  'Europe/Paris',
  'Europe/Rome',
  'Europe/Zurich',
  'Pacific/Auckland',
  'Pacific/Honolulu',
  'UTC',
];

String _authorizedAppInitials(String name) {
  final words = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty);
  final initials = words.take(2).map((word) => word[0]).join();
  return initials.isEmpty ? 'A' : initials.toUpperCase();
}

final List<String> _googleFontFamilies = GoogleFontsLite.fontsMap.keys.toList()
  ..sort(
    (first, second) => first.toLowerCase().compareTo(second.toLowerCase()),
  );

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
  const SettingsModal({
    super.key,
    this.initialTab = SettingsTab.profile,
    this.initialServerId,
  });

  final SettingsTab initialTab;
  final String? initialServerId;

  static Future<void> show(
    BuildContext context, {
    SettingsTab initialTab = SettingsTab.profile,
    String? initialServerId,
  }) {
    return showPikoDialog<void>(
      context: context,
      barrierLabel: 'Settings',
      builder: (_) => SettingsModal(
        initialTab: initialTab,
        initialServerId: initialServerId,
      ),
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
  final FocusNode _keybindCaptureFocus = FocusNode();
  bool _saving = false;
  String? _capturingKeybind;
  String? _saveError;
  bool _confirmThemeReset = false;
  final GlobalKey _themeEditorAnchor = GlobalKey();
  final PikoSettingsSectionRegistry _sectionRegistry =
      PikoSettingsSectionRegistry();
  String? _activeSectionId;
  PikoCacheStats? _cacheStats;
  late String _avatarDecoDraft;
  late String _profileEffectDraft;
  late String _nameBannerDraft;
  late YapinNameStyle _nameStyleDraft;
  PickedLocalFile? _avatarFile;
  PickedLocalFile? _bannerFile;
  bool _avatarRemoved = false;
  bool _bannerRemoved = false;
  String? _profileScopeServerId;
  YapinServerMemberProfile _serverProfile = const YapinServerMemberProfile();
  bool _serverAvatarRemoved = false;
  bool _serverBannerRemoved = false;
  bool _serverProfileLoading = false;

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
      text: profile?.accentColor ?? '',
    );
    _accentHex2Controller = TextEditingController(
      text: profile?.accentColor2 ?? '',
    );
    _avatarDecoDraft = profile?.avatarDeco ?? '';
    _profileEffectDraft = profile?.profileEffect ?? '';
    _nameBannerDraft = profile?.nameBanner ?? '';
    _nameStyleDraft = profile?.nameStyle ?? const YapinNameStyle();
    _profileScopeServerId = widget.initialServerId;
    if (_profileScopeServerId != null) {
      _loadServerProfile(_profileScopeServerId!);
    }
    _refreshCacheStats();
  }

  Future<void> _refreshCacheStats() async {
    final stats = await ref.read(pikoCacheStoreProvider).getStats();
    if (mounted) setState(() => _cacheStats = stats);
  }

  Future<void> _clearCache() async {
    await ref.read(pikoCacheStoreProvider).clearAll();
    if (!mounted) return;
    PikoImageCache.clearAll(includeLive: true);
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
    _keybindCaptureFocus.dispose();
    _sectionRegistry.dispose();
    super.dispose();
  }

  void _selectTab(SettingsTab tab) {
    if (_activeTab == tab) return;
    setState(() {
      _activeTab = tab;
      _activeSectionId = null;
    });
  }

  void _jumpToSettingsSection(PikoSettingsSectionTarget target) {
    setState(() => _activeSectionId = target.id);
    unawaited(
      Scrollable.ensureVisible(
        target.context,
        alignment: 0.02,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeInOutCubic,
      ),
    );
  }

  Future<void> _saveProfile() async {
    if (_saving) return;
    final serverId = _profileScopeServerId;
    if (serverId != null) {
      await _saveServerProfile(serverId);
      return;
    }
    final saved = ref.read(workspaceControllerProvider).currentProfile;
    String? changed(String draft, String? original) {
      final value = draft.trim();
      return value == (original ?? '') ? null : value;
    }

    setState(() {
      _saving = true;
      _saveError = null;
    });
    final error = await ref
        .read(workspaceControllerProvider.notifier)
        .updateMyProfile(
          displayName: changed(
            _displayNameController.text,
            saved?.effectiveName,
          ),
          pronouns: changed(_pronounsController.text, saved?.pronouns),
          customStatus: changed(_statusController.text, saved?.customStatus),
          bio: changed(_bioController.text, saved?.bio),
          accentColor: changed(_accentHexController.text, saved?.accentColor),
          accentColor2: changed(
            _accentHex2Controller.text,
            saved?.accentColor2,
          ),
          avatarPath: _avatarRemoved ? '' : null,
          bannerPath: _bannerRemoved ? '' : null,
          avatarFile: _avatarFile,
          bannerFile: _bannerFile,
          avatarDeco: changed(_avatarDecoDraft, saved?.avatarDeco),
          profileEffect: changed(_profileEffectDraft, saved?.profileEffect),
          nameBanner: changed(_nameBannerDraft, saved?.nameBanner),
          nameStyle:
              _nameStyleDraft == (saved?.nameStyle ?? const YapinNameStyle())
              ? null
              : _nameStyleDraft,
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

  Future<void> _loadServerProfile(String serverId) async {
    setState(() {
      _serverProfileLoading = true;
      _saveError = null;
    });
    try {
      final profile = await ref
          .read(workspaceControllerProvider.notifier)
          .fetchMyServerProfile(serverId);
      if (!mounted || _profileScopeServerId != serverId) return;
      final next = profile ?? const YapinServerMemberProfile();
      setState(() {
        _serverProfile = next;
        _displayNameController.clear();
        _pronounsController.clear();
        _statusController.clear();
        _bioController.text = next.bio ?? '';
        _accentHexController.clear();
        _accentHex2Controller.clear();
        _avatarDecoDraft = next.avatarDeco ?? '';
        _profileEffectDraft = next.profileEffect ?? '';
        _nameBannerDraft = '';
        _nameStyleDraft = const YapinNameStyle();
        _avatarFile = null;
        _bannerFile = null;
        _avatarRemoved = false;
        _bannerRemoved = false;
        _serverAvatarRemoved = false;
        _serverBannerRemoved = false;
        _serverProfileLoading = false;
      });
    } on Object catch (err) {
      if (!mounted || _profileScopeServerId != serverId) return;
      setState(() {
        _serverProfileLoading = false;
        _saveError = err.toString();
      });
    }
  }

  Future<void> _selectProfileScope(String? serverId) async {
    if (serverId == _profileScopeServerId || _saving) return;
    setState(() {
      _profileScopeServerId = serverId;
      _saveError = null;
    });
    if (serverId == null) {
      _resetProfileDraft(ref.read(workspaceControllerProvider).currentProfile);
    } else {
      await _loadServerProfile(serverId);
    }
  }

  Future<void> _saveServerProfile(String serverId) async {
    if (_saving || _serverProfileLoading) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      String? avatarPath = _serverAvatarRemoved
          ? null
          : _serverProfile.avatarPath;
      String? bannerPath = _serverBannerRemoved
          ? null
          : _serverProfile.bannerPath;
      final controller = ref.read(workspaceControllerProvider.notifier);
      if (_avatarFile != null) {
        avatarPath = await controller.uploadMyServerProfileImage(
          _avatarFile!,
          avatar: true,
        );
        if (!mounted) return;
      }
      if (_bannerFile != null) {
        bannerPath = await controller.uploadMyServerProfileImage(
          _bannerFile!,
          avatar: false,
        );
        if (!mounted) return;
      }
      final error = await controller.saveMyServerProfile(
        serverId,
        YapinServerMemberProfile(
          avatarPath: avatarPath,
          avatarX: _serverProfile.avatarX,
          avatarY: _serverProfile.avatarY,
          avatarZoom: _serverProfile.avatarZoom,
          avatarRot: _serverProfile.avatarRot,
          bannerPath: bannerPath,
          bannerX: _serverProfile.bannerX,
          bannerY: _serverProfile.bannerY,
          bannerZoom: _serverProfile.bannerZoom,
          bio: _bioController.text.trim().isEmpty
              ? null
              : _bioController.text.trim(),
          avatarDeco: _avatarDecoDraft.trim().isEmpty
              ? null
              : _avatarDecoDraft.trim(),
          profileEffect: _profileEffectDraft.trim().isEmpty
              ? null
              : _profileEffectDraft.trim(),
        ),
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
        _serverProfile = YapinServerMemberProfile(
          avatarPath: avatarPath,
          avatarX: _serverProfile.avatarX,
          avatarY: _serverProfile.avatarY,
          avatarZoom: _serverProfile.avatarZoom,
          avatarRot: _serverProfile.avatarRot,
          bannerPath: bannerPath,
          bannerX: _serverProfile.bannerX,
          bannerY: _serverProfile.bannerY,
          bannerZoom: _serverProfile.bannerZoom,
          bio: _bioController.text.trim().isEmpty
              ? null
              : _bioController.text.trim(),
          avatarDeco: _avatarDecoDraft.trim().isEmpty
              ? null
              : _avatarDecoDraft.trim(),
          profileEffect: _profileEffectDraft.trim().isEmpty
              ? null
              : _profileEffectDraft.trim(),
        );
        _avatarFile = null;
        _bannerFile = null;
        _serverAvatarRemoved = false;
        _serverBannerRemoved = false;
      });
    } on Object catch (err) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = err.toString();
      });
    }
  }

  bool _hasProfileChanges(YapinProfile? profile) {
    if (_profileScopeServerId != null) {
      return _bioController.text.trim() != (_serverProfile.bio ?? '') ||
          _avatarDecoDraft != (_serverProfile.avatarDeco ?? '') ||
          _profileEffectDraft != (_serverProfile.profileEffect ?? '') ||
          _avatarFile != null ||
          _bannerFile != null ||
          _serverAvatarRemoved ||
          _serverBannerRemoved;
    }
    return _displayNameController.text.trim() !=
            (profile?.effectiveName ?? '') ||
        _pronounsController.text.trim() != (profile?.pronouns ?? '') ||
        _statusController.text.trim() != (profile?.customStatus ?? '') ||
        _bioController.text.trim() != (profile?.bio ?? '') ||
        _accentHexController.text.trim() != (profile?.accentColor ?? '') ||
        _accentHex2Controller.text.trim() != (profile?.accentColor2 ?? '') ||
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
    if (_profileScopeServerId != null) {
      _loadServerProfile(_profileScopeServerId!);
      return;
    }
    setState(() {
      _displayNameController.text = profile?.effectiveName ?? '';
      _pronounsController.text = profile?.pronouns ?? '';
      _statusController.text = profile?.customStatus ?? '';
      _bioController.text = profile?.bio ?? '';
      _accentHexController.text = profile?.accentColor ?? '';
      _accentHex2Controller.text = profile?.accentColor2 ?? '';
      _avatarDecoDraft = profile?.avatarDeco ?? '';
      _profileEffectDraft = profile?.profileEffect ?? '';
      _nameBannerDraft = profile?.nameBanner ?? '';
      _nameStyleDraft = profile?.nameStyle ?? const YapinNameStyle();
      _avatarFile = null;
      _bannerFile = null;
      _avatarRemoved = false;
      _bannerRemoved = false;
      _saveError = null;
    });
  }

  void _updateProfileDraft(VoidCallback update) => setState(update);

  void _createCustomTheme() {
    final settings = ref.read(settingsControllerProvider);
    ref
        .read(settingsControllerProvider.notifier)
        .saveCustomTheme(
          PikoCustomTheme(
            id: DateTime.now().microsecondsSinceEpoch.toString(),
            name: 'My theme',
            basePreset: settings.themePreset,
            colors: <String, String>{'accent': settings.primaryColorHex},
            fontFamily: settings.fontFamily,
          ),
        );
  }

  Future<void> _importCustomTheme() async {
    final files = await ref.read(nativeMediaBridgeProvider).pickFiles();
    if (!mounted || files.isEmpty) return;
    final file = files.first;
    if (!file.name.toLowerCase().endsWith('.design') ||
        file.size > 1024 * 1024) {
      showPikoToast(
        context: context,
        message: 'Choose a .design file smaller than 1 MB.',
        variant: PikoToastVariant.danger,
      );
      return;
    }
    try {
      final theme = PikoCustomTheme.decode(
        await File(file.path).readAsString(),
      );
      if (!mounted) return;
      ref
          .read(settingsControllerProvider.notifier)
          .saveCustomTheme(theme, activate: false);
      showPikoToast(
        context: context,
        message: '“${theme.name}” imported.',
        variant: PikoToastVariant.success,
      );
    } on Object catch (error) {
      if (!mounted) return;
      showPikoToast(
        context: context,
        message: 'Could not import theme: $error',
        variant: PikoToastVariant.danger,
      );
    }
  }

  Future<void> _exportCustomTheme(PikoCustomTheme theme) async {
    final bytes = Uint8List.fromList(utf8.encode(theme.encode()));
    final path = await ref
        .read(nativeMediaBridgeProvider)
        .saveFile(
          suggestedName:
              '${theme.name.replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '-').toLowerCase()}.design',
          bytes: bytes,
        );
    if (!mounted) return;
    showPikoToast(
      context: context,
      message: path == null
          ? 'Theme export is unavailable on this platform.'
          : 'Theme exported to $path.',
      variant: path == null
          ? PikoToastVariant.danger
          : PikoToastVariant.success,
    );
  }

  Future<void> _importThemeLibrary() async {
    final files = await ref.read(nativeMediaBridgeProvider).pickFiles();
    if (!mounted || files.isEmpty) return;
    final picked = files.first;
    if (!picked.name.toLowerCase().endsWith('.zip') ||
        picked.size > 20 * 1024 * 1024) {
      showPikoToast(
        context: context,
        message: 'Choose a theme library ZIP smaller than 20 MB.',
        variant: PikoToastVariant.danger,
      );
      return;
    }
    try {
      final themes = PikoThemeLibrary.decode(
        await File(picked.path).readAsBytes(),
      );
      if (!mounted) return;
      ref.read(settingsControllerProvider.notifier).saveCustomThemes(themes);
      showPikoToast(
        context: context,
        message: '${themes.length} themes imported.',
        variant: PikoToastVariant.success,
      );
    } on Object catch (error) {
      if (!mounted) return;
      showPikoToast(
        context: context,
        message: 'Could not import library: $error',
        variant: PikoToastVariant.danger,
      );
    }
  }

  Future<void> _exportThemeLibrary() async {
    final themes = ref.read(settingsControllerProvider).customThemes;
    if (themes.isEmpty) {
      showPikoToast(
        context: context,
        message: 'Create or import a theme before exporting a library.',
      );
      return;
    }
    final encoded = PikoThemeLibrary.encode(themes);
    final path = await ref
        .read(nativeMediaBridgeProvider)
        .saveFile(suggestedName: 'piko-theme-library.zip', bytes: encoded);
    if (!mounted) return;
    showPikoToast(
      context: context,
      message: path == null
          ? 'Library export is unavailable on this platform.'
          : 'Theme library exported.',
      variant: path == null
          ? PikoToastVariant.danger
          : PikoToastVariant.success,
    );
  }

  void _editThemeInline() {
    final target = _themeEditorAnchor.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      alignment: 0.08,
      duration: PikoMotion.overlay,
      curve: PikoMotion.curve,
    );
  }

  void _resetThemeData() {
    ref.read(settingsControllerProvider.notifier).resetThemeData();
    setState(() => _confirmThemeReset = false);
    showPikoToast(
      context: context,
      message: 'Theme data reset to Piko defaults.',
      variant: PikoToastVariant.success,
    );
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

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final workspace = ref.watch(workspaceControllerProvider);
    final profile = workspace.currentProfile;
    final query = _searchController.text.trim().toLowerCase();

    final accountTabs =
        <SettingsTab>[
              SettingsTab.account,
              SettingsTab.privacy,
              SettingsTab.authorizedApps,
            ]
            .where(
              (t) => query.isEmpty || t.label.toLowerCase().contains(query),
            )
            .toList();

    final appTabs =
        <SettingsTab>[
              SettingsTab.appearance,
              SettingsTab.themes,
              SettingsTab.chat,
              SettingsTab.voice,
              SettingsTab.accessibility,
              SettingsTab.keybinds,
              SettingsTab.updates,
              SettingsTab.advanced,
            ]
            .where(
              (t) => query.isEmpty || t.label.toLowerCase().contains(query),
            )
            .toList();

    final compact = MediaQuery.sizeOf(context).width < 660;
    return PikoModalFrame(
      maxWidth: 960,
      maxHeight: 670,
      backgroundColor: colors.chatBg,
      child: Row(
        children: <Widget>[
          if (!compact)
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
                    onTap: () =>
                        setState(() => _activeTab = SettingsTab.profile),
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
                          AnimatedBuilder(
                            animation: _sectionRegistry,
                            builder: (context, _) {
                              final sections = _sectionRegistry.targets;
                              return Column(
                                children: [
                                  for (final tab in accountTabs)
                                    _tabNavigationWithSections(tab, sections),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (appTabs.isNotEmpty) ...<Widget>[
                          _SidebarGroupLabel('App settings'),
                          AnimatedBuilder(
                            animation: _sectionRegistry,
                            builder: (context, _) {
                              final sections = _sectionRegistry.targets;
                              return Column(
                                children: [
                                  for (final tab in appTabs)
                                    _tabNavigationWithSections(tab, sections),
                                ],
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                    child: Text(
                      ref
                          .watch(updateControllerProvider)
                          .currentBuild
                          .displayVersion,
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (!compact) Container(width: 1, color: colors.border),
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
                      if (compact)
                        Expanded(
                          child: PikoDropdown<SettingsTab>(
                            items: SettingsTab.values,
                            value: _activeTab,
                            labelBuilder: (tab) => tab.label,
                            onChanged: _selectTab,
                          ),
                        )
                      else
                        Text(
                          _activeTab.label,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      if (!compact)
                        const Spacer()
                      else
                        const SizedBox(width: 8),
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
                          padding: EdgeInsets.all(compact ? 12 : 24),
                          child: PikoSettingsSectionScope(
                            registry: _sectionRegistry,
                            child: _buildTabBody(context, profile),
                          ),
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

  Widget _navRow(SettingsTab tab, {bool expanded = false}) {
    return _SettingsNavRow(
      tab: tab,
      selected: _activeTab == tab,
      expanded: expanded,
      onTap: () => _selectTab(tab),
    );
  }

  Widget _tabNavigationWithSections(
    SettingsTab tab,
    List<PikoSettingsSectionTarget> sections,
  ) {
    final active = _activeTab == tab;
    return Column(
      children: [
        _navRow(tab, expanded: active && sections.isNotEmpty),
        if (active)
          AnimatedSize(
            duration: const Duration(milliseconds: 280),
            alignment: Alignment.topCenter,
            curve: Curves.easeInOutCubic,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) => SizeTransition(
                sizeFactor: animation,
                alignment: Alignment.topCenter,
                child: FadeTransition(opacity: animation, child: child),
              ),
              child: sections.isEmpty
                  ? const SizedBox.shrink(
                      key: ValueKey<String>('no-settings-sections'),
                    )
                  : _SettingsSectionTree(
                      key: ValueKey<String>(
                        sections
                            .map((target) => '${target.id}:${target.title}')
                            .join('|'),
                      ),
                      targets: sections,
                      selectedId: _activeSectionId,
                      onTap: _jumpToSettingsSection,
                    ),
            ),
          ),
      ],
    );
  }

  Widget _buildTabBody(BuildContext context, YapinProfile? profile) {
    return switch (_activeTab) {
      SettingsTab.profile => _buildProfileTab(context, profile),
      SettingsTab.account => _buildAccountTab(context, profile),
      SettingsTab.privacy => _buildPrivacyTab(context),
      SettingsTab.authorizedApps => _buildAuthorizedAppsTab(context),
      SettingsTab.themes => _buildThemesTab(context),
      SettingsTab.appearance => _buildAppearanceTab(context),
      SettingsTab.chat => _buildChatTab(context),
      SettingsTab.voice => const VoiceSettingsPane(),
      SettingsTab.accessibility => _buildAccessibilityTab(context),
      SettingsTab.keybinds => _buildKeybindsTab(context),
      SettingsTab.updates => _buildUpdatesTab(context),
      SettingsTab.advanced => _buildAdvancedTab(context),
    };
  }

  Widget _buildThemesTab(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    final controller = ref.read(settingsControllerProvider.notifier);
    final colors = context.pikoColors;
    final activeTheme = settings.customThemes
        .where((theme) => theme.id == settings.activeCustomThemeId)
        .firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PikoSettingsSection(
          title: 'Base theme',
          description: 'Choose the palette that custom themes build on.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 14,
                runSpacing: 12,
                children: [
                  for (final preset in PikoThemePreset.values)
                    _BaseThemeSwatch(
                      preset: preset,
                      selected:
                          activeTheme == null && settings.themePreset == preset,
                      onTap: () => controller.setThemePreset(preset),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                activeTheme == null
                    ? 'This palette is used across Piko.'
                    : 'Your themes can use this palette as their base.',
                style: TextStyle(color: colors.textSecondary, fontSize: 13),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        PikoSettingsSection(
          title: 'Your themes',
          description: 'Themes added here layer onto the selected base scheme.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    PikoButton(
                      label: 'Create theme',
                      icon: LucideIcons.plus,
                      size: PikoButtonSize.sm,
                      variant: PikoButtonVariant.secondary,
                      onPressed: _createCustomTheme,
                    ),
                    PikoButton(
                      label: 'Import theme',
                      icon: LucideIcons.fileInput,
                      size: PikoButtonSize.sm,
                      variant: PikoButtonVariant.secondary,
                      onPressed: _importCustomTheme,
                    ),
                    PikoButton(
                      label: 'Import library',
                      icon: LucideIcons.folderOpen,
                      size: PikoButtonSize.sm,
                      variant: PikoButtonVariant.secondary,
                      onPressed: _importThemeLibrary,
                    ),
                    PikoButton(
                      label: 'Edit next to the app',
                      icon: LucideIcons.panelTop,
                      size: PikoButtonSize.sm,
                      variant: PikoButtonVariant.secondary,
                      onPressed: _editThemeInline,
                    ),
                  ],
                ),
              ),
              if (settings.customThemes.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: Text(
                    'No themes saved yet. Create a theme or import a .design file to get started.',
                    style: TextStyle(color: colors.textSecondary, height: 1.4),
                  ),
                )
              else ...[
                const SizedBox(height: 14),
                for (final theme in settings.customThemes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => controller.activateCustomTheme(theme.id),
                        child: Semantics(
                          button: true,
                          selected: settings.activeCustomThemeId == theme.id,
                          label: 'Select theme ${theme.name}',
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: settings.activeCustomThemeId == theme.id
                                  ? colors.activeItemBg
                                  : colors.surfaceElevated,
                              border: Border.all(
                                color: settings.activeCustomThemeId == theme.id
                                    ? colors.accent
                                    : colors.border,
                              ),
                              borderRadius: BorderRadius.circular(PikoRadii.md),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 30,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: PikoColors.forPreset(
                                      theme.basePreset,
                                    ).withHexValues(theme.colors).accent,
                                    borderRadius: BorderRadius.circular(
                                      PikoRadii.sm,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        theme.name,
                                        style: TextStyle(
                                          color: colors.textPrimary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        theme.basePreset.label,
                                        style: TextStyle(
                                          color: colors.textMuted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (settings.activeCustomThemeId == theme.id)
                                  PikoBadgePill(
                                    label: 'Selected',
                                    backgroundColor: colors.accent,
                                    foregroundColor: colors.textPrimary,
                                  ),
                                const SizedBox(width: 5),
                                PikoIconButton(
                                  icon: LucideIcons.download,
                                  tooltip: 'Export .design',
                                  onPressed: () => _exportCustomTheme(theme),
                                ),
                                PikoIconButton(
                                  icon: LucideIcons.trash2,
                                  tooltip: 'Delete theme',
                                  danger: true,
                                  onPressed: () =>
                                      controller.removeCustomTheme(theme.id),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        Padding(
          key: _themeEditorAnchor,
          padding: const EdgeInsets.only(bottom: 12),
          child: CustomThemeEditorInline(
            key: ValueKey(
              activeTheme?.id ?? 'base-${settings.themePreset.name}',
            ),
            theme:
                activeTheme ??
                PikoCustomTheme(
                  id: 'base-${settings.themePreset.name}',
                  name: '${settings.themePreset.label} base theme',
                  basePreset: settings.themePreset,
                  colors: <String, String>{'accent': settings.primaryColorHex},
                  fontFamily: settings.fontFamily,
                ),
            onChanged: controller.saveCustomTheme,
          ),
        ),
        const SizedBox(height: 16),
        PikoSettingTile(
          title: 'Higher text contrast',
          description: 'Strengthen text colors across the selected theme.',
          trailing: PikoSwitch(
            value: settings.highContrast,
            onChanged: (_) => controller.toggleHighContrast(),
          ),
        ),
        const SizedBox(height: 20),
        PikoSettingsSection(
          title: 'Share and back up',
          description: 'Export your themes as individual .design files or keep a portable ZIP library.',
          child: Column(
            children: [
              _ThemeBackupRow(
                title: 'Export library',
                description: 'Save all custom themes in one ZIP file.',
                action: PikoButton(
                  label: 'Export library',
                  icon: LucideIcons.archive,
                  size: PikoButtonSize.sm,
                  variant: PikoButtonVariant.secondary,
                  onPressed: _exportThemeLibrary,
                ),
              ),
              _ThemeBackupRow(
                title: 'Import library',
                description: 'Add themes from a Piko library ZIP.',
                action: PikoButton(
                  label: 'Import library',
                  icon: LucideIcons.folderOpen,
                  size: PikoButtonSize.sm,
                  variant: PikoButtonVariant.secondary,
                  onPressed: _importThemeLibrary,
                ),
              ),
              _ThemeBackupRow(
                title: 'Reset theme data',
                description: 'Remove saved themes and restore Piko’s default theme settings on this device.',
                action: _confirmThemeReset
                    ? Wrap(
                        spacing: 6,
                        children: [
                          PikoButton(
                            label: 'Cancel',
                            variant: PikoButtonVariant.ghost,
                            size: PikoButtonSize.sm,
                            onPressed: () =>
                                setState(() => _confirmThemeReset = false),
                          ),
                          PikoButton(
                            label: 'Confirm reset',
                            variant: PikoButtonVariant.danger,
                            size: PikoButtonSize.sm,
                            onPressed: _resetThemeData,
                          ),
                        ],
                      )
                    : PikoButton(
                        label: 'Reset data',
                        icon: LucideIcons.rotateCcw,
                        size: PikoButtonSize.sm,
                        variant: PikoButtonVariant.danger,
                        onPressed: () =>
                            setState(() => _confirmThemeReset = true),
                      ),
                isLast: true,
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
        _buildNotificationsTab(context),
        const SizedBox(height: 20),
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

  Widget _privacyRadio<T>({
    required String title,
    required T value,
    required List<PikoRadioOption<T>> options,
    required ValueChanged<T>? onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PikoRadioGroup<T>(
        heading: title,
        label: title,
        value: value,
        options: options,
        onChanged: onChanged,
      ),
    );
  }

  Widget _buildPrivacyTab(BuildContext context) {
    final colors = context.pikoColors;
    final settings = ref.watch(settingsControllerProvider);
    final privacyState = ref.watch(privacySettingsControllerProvider);
    final privacyController = ref.read(
      privacySettingsControllerProvider.notifier,
    );
    final privacy = privacyState.settings;
    final workspace = ref.watch(workspaceControllerProvider);
    final blockedIds = workspace.blockedUserIds.toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (privacyState.error != null) ...<Widget>[
          PikoBanner(
            message: privacyState.error!,
            variant: PikoBannerVariant.danger,
          ),
          const SizedBox(height: 12),
        ],
        PikoSettingsSection(
          title: 'Who can reach you',
          description: 'These preferences are saved to your Yapin account.',
          child: privacyState.loading
              ? const Center(child: PikoSpinner(size: 20))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _privacyRadio<YapinWhoCanMessage>(
                      title: 'Who can message you',
                      value: privacy.whoCanMessage,
                      options: const <PikoRadioOption<YapinWhoCanMessage>>[
                        PikoRadioOption(
                          value: YapinWhoCanMessage.everyone,
                          title: 'Everyone',
                          description:
                              'Anyone can start a direct message with you.',
                        ),
                        PikoRadioOption(
                          value: YapinWhoCanMessage.servers,
                          title: 'Server members',
                          description:
                              'People in your communities can message you.',
                        ),
                        PikoRadioOption(
                          value: YapinWhoCanMessage.friends,
                          title: 'Friends only',
                          description:
                              'Only your friends can start a direct message.',
                        ),
                      ],
                      onChanged: (value) => privacyController.update(
                        privacy.copyWith(whoCanMessage: value),
                      ),
                    ),
                    _privacyRadio<YapinWhoCanFriendRequest>(
                      title: 'Who can send you friend requests',
                      value: privacy.whoCanFriendRequest,
                      options:
                          const <PikoRadioOption<YapinWhoCanFriendRequest>>[
                            PikoRadioOption(
                              value: YapinWhoCanFriendRequest.everyone,
                              title: 'Everyone',
                              description:
                                  'Anyone on Yapin can send you a request.',
                            ),
                            PikoRadioOption(
                              value: YapinWhoCanFriendRequest.mutual,
                              title: 'Friends of friends and server members',
                              description: 'Requests are allowed from mutual friends and your community members.',
                            ),
                            PikoRadioOption(
                              value: YapinWhoCanFriendRequest.friendsOfFriends,
                              title: 'Friends of friends',
                              description: 'Only people connected through a mutual friend can request you.',
                            ),
                            PikoRadioOption(
                              value: YapinWhoCanFriendRequest.nobody,
                              title: 'Nobody',
                              description:
                                  'You will not receive friend requests.',
                            ),
                          ],
                      onChanged: (value) => privacyController.update(
                        privacy.copyWith(whoCanFriendRequest: value),
                      ),
                    ),
                    _privacyRadio<YapinWhoCanAddToGroups>(
                      title: 'Who can add you to group chats',
                      value: privacy.whoCanAddToGroups,
                      options: const <PikoRadioOption<YapinWhoCanAddToGroups>>[
                        PikoRadioOption(
                          value: YapinWhoCanAddToGroups.friends,
                          title: 'Friends',
                          description:
                              'Friends can invite you to group conversations.',
                        ),
                        PikoRadioOption(
                          value: YapinWhoCanAddToGroups.nobody,
                          title: 'Nobody',
                          description:
                              'No one can add you to a group conversation.',
                        ),
                      ],
                      onChanged: (value) => privacyController.update(
                        privacy.copyWith(whoCanAddToGroups: value),
                      ),
                    ),
                    _privacyRadio<YapinWhoCanComment>(
                      title: 'Who can comment on your profile',
                      value: privacy.whoCanComment,
                      options: const <PikoRadioOption<YapinWhoCanComment>>[
                        PikoRadioOption(
                          value: YapinWhoCanComment.nobody,
                          title: 'Nobody',
                          description: 'Profile comments are turned off.',
                        ),
                        PikoRadioOption(
                          value: YapinWhoCanComment.friends,
                          title: 'Friends',
                          description:
                              'Only your friends can comment on your profile.',
                        ),
                        PikoRadioOption(
                          value: YapinWhoCanComment.everyone,
                          title: 'Everyone',
                          description:
                              'Anyone who can view your profile can comment.',
                        ),
                      ],
                      onChanged: (value) => privacyController.update(
                        privacy.copyWith(whoCanComment: value),
                      ),
                    ),
                    const SizedBox(height: 8),
                    PikoSettingTile(
                      title: 'Profile comment notifications',
                      description:
                          'Notify you when someone comments on your profile.',
                      trailing: PikoSwitch(
                        value: privacy.commentNotifications,
                        onChanged: (value) => privacyController.update(
                          privacy.copyWith(commentNotifications: value),
                        ),
                      ),
                    ),
                    PikoSettingTile(
                      title: 'Read receipts',
                      description:
                          'Let people see when you have read their messages.',
                      trailing: PikoSwitch(
                        value: privacy.readReceiptsEnabled,
                        onChanged: (value) => privacyController.update(
                          privacy.copyWith(readReceiptsEnabled: value),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    PikoSettingsSection(
                      title: 'Profile visibility',
                      description: 'Control how your profile and activity appear across Yapin.',
                      child: Column(
                        children: <Widget>[
                          PikoSettingTile(
                            title:
                                'Suggest me to people with similar interests',
                            description: 'Show your profile to people who share your games, anime, music, movies, or communities.',
                            trailing: PikoSwitch(
                              value: privacy.showInSuggestions,
                              onChanged: (value) => privacyController.update(
                                privacy.copyWith(showInSuggestions: value),
                              ),
                            ),
                          ),
                          PikoSettingTile(
                            title: 'Hide me from leaderboards',
                            description: 'You will not appear on leaderboards.',
                            trailing: PikoSwitch(
                              value: privacy.hideFromLeaderboards,
                              onChanged: (value) => privacyController.update(
                                privacy.copyWith(hideFromLeaderboards: value),
                              ),
                            ),
                          ),
                          PikoSettingTile(
                            title: 'Show servers I own on my profile',
                            description: 'Your public communities appear on your profile card.',
                            trailing: PikoSwitch(
                              value: privacy.showOwnedServers,
                              onChanged: (value) => privacyController.update(
                                privacy.copyWith(showOwnedServers: value),
                              ),
                            ),
                          ),
                          PikoSettingTile(
                            title: 'Show my streak on my profile',
                            trailing: PikoSwitch(
                              value: privacy.showStreak,
                              onChanged: (value) => privacyController.update(
                                privacy.copyWith(showStreak: value),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 18),
        PikoSettingsSection(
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
                              initials:
                                  workspace.profiles[uid]?.initials ?? '?',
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
                                    workspace.profiles[uid]?.effectiveName ??
                                        uid,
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
        ),
        const SizedBox(height: 18),
        PikoSettingsSection(
          title: 'Trusted link domains',
          description: 'Trusted domains open directly in your browser. Other sites ask before opening.',
          child: settings.trustedLinkDomains.isEmpty
              ? Text(
                  'No domains are trusted yet.',
                  style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                )
              : Column(
                  children: <Widget>[
                    for (final domain
                        in (settings.trustedLinkDomains.toList()..sort()))
                      PikoSettingTile(
                        title: domain,
                        compact: true,
                        trailing: PikoButton(
                          label: 'Remove',
                          size: PikoButtonSize.sm,
                          variant: PikoButtonVariant.ghost,
                          onPressed: () => ref
                              .read(settingsControllerProvider.notifier)
                              .untrustLinkDomain(domain),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildNotificationsTab(BuildContext context) {
    final state = ref.watch(notificationPreferencesControllerProvider);
    final controller = ref.read(
      notificationPreferencesControllerProvider.notifier,
    );
    final preferences = state.preferences;
    final timeZones = <String>{
      ..._quietHourTimeZones,
      preferences.timeZone,
    }.toList()..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (state.error != null) ...<Widget>[
          PikoBanner(message: state.error!, variant: PikoBannerVariant.danger),
          const SizedBox(height: 12),
        ],
        PikoSettingsSection(
          title: 'Quiet hours',
          description: 'Pause Yapin pushes and notification sounds on your account during these hours.',
          child: state.loading
              ? const Center(child: PikoSpinner(size: 20))
              : Column(
                  children: <Widget>[
                    PikoSettingTile(
                      title: 'Enable quiet hours',
                      trailing: PikoSwitch(
                        value: preferences.quietHoursEnabled,
                        onChanged: (value) => controller.update(
                          preferences.copyWith(quietHoursEnabled: value),
                        ),
                      ),
                    ),
                    PikoSettingTile(
                      title: 'From',
                      trailing: PikoTimePicker(
                        value: TimeOfDay(
                          hour: preferences.quietStartMinute ~/ 60,
                          minute: preferences.quietStartMinute % 60,
                        ),
                        onChanged: (time) => controller.update(
                          preferences.copyWith(
                            quietStartMinute: time.hour * 60 + time.minute,
                          ),
                        ),
                        enabled: preferences.quietHoursEnabled,
                        semanticLabel: 'Quiet hours start time',
                      ),
                    ),
                    PikoSettingTile(
                      title: 'To',
                      trailing: PikoTimePicker(
                        value: TimeOfDay(
                          hour: preferences.quietEndMinute ~/ 60,
                          minute: preferences.quietEndMinute % 60,
                        ),
                        onChanged: (time) => controller.update(
                          preferences.copyWith(
                            quietEndMinute: time.hour * 60 + time.minute,
                          ),
                        ),
                        enabled: preferences.quietHoursEnabled,
                        semanticLabel: 'Quiet hours end time',
                      ),
                    ),
                    PikoSettingTile(
                      title: 'Time zone',
                      description: 'Quiet hours use this time zone on your Yapin account.',
                      trailing: PikoDropdown<String>(
                        value: preferences.timeZone,
                        items: timeZones,
                        labelBuilder: (zone) => zone,
                        searchable: true,
                        searchLabel: 'Search time zones',
                        searchHintText: 'City or region…',
                        width: 250,
                        semanticLabel: 'Quiet hours time zone',
                        onChanged: (zone) => controller.update(
                          preferences.copyWith(timeZone: zone),
                        ),
                      ),
                    ),
                    PikoSettingTile(
                      title: 'Friends can reach me',
                      description: 'Let direct messages and calls from friends through quiet hours.',
                      trailing: PikoSwitch(
                        value: preferences.friendsCanReach,
                        onChanged: preferences.quietHoursEnabled
                            ? (value) => controller.update(
                                preferences.copyWith(friendsCanReach: value),
                              )
                            : null,
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Future<void> _confirmRevokeAuthorizedApp(
    BuildContext context,
    YapinAuthorizedApp app,
  ) async {
    final confirmed = await showPikoDialog<bool>(
      context: context,
      barrierLabel: 'Confirm app access removal',
      builder: (dialogContext) => PikoDialog(
        title: 'Remove ${app.name}?',
        content: Text(
          'This app will lose access to your Yapin account right away. You can authorize it again later.',
          style: TextStyle(
            color: dialogContext.pikoColors.textSecondary,
            fontSize: 13,
            height: 1.4,
          ),
        ),
        actions: <Widget>[
          PikoButton(
            label: 'Cancel',
            variant: PikoButtonVariant.secondary,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          PikoButton(
            label: 'Remove access',
            variant: PikoButtonVariant.danger,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await ref.read(authorizedAppsControllerProvider.notifier).revoke(app);
  }

  String _authorizedAppDate(DateTime? date) {
    if (date == null) return 'Unknown date';
    final local = date.toLocal();
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
  }

  Widget _buildAuthorizedAppsTab(BuildContext context) {
    final state = ref.watch(authorizedAppsControllerProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (state.error != null) ...<Widget>[
          PikoBanner(message: state.error!, variant: PikoBannerVariant.danger),
          const SizedBox(height: 12),
        ],
        PikoSettingsSection(
          title: 'Authorized apps',
          description: 'Apps you signed in to with Yapin can only access the profile details shown below. Removing one revokes its access on your account.',
          child: state.loading
              ? const Center(child: PikoSpinner(size: 20))
              : state.apps.isEmpty
              ? Text(
                  'No apps have access to your Yapin account.',
                  style: TextStyle(
                    color: context.pikoColors.textMuted,
                    fontSize: 13,
                  ),
                )
              : Column(
                  children: <Widget>[
                    for (final app in state.apps)
                      PikoSettingTile(
                        title: app.name,
                        description: <String>[
                          if (app.ownerUsername?.isNotEmpty == true)
                            'by @${app.ownerUsername}',
                          'Can access ${app.scopes.isEmpty ? 'nothing' : app.scopes.map((scope) => scope.replaceAll('_', ' ')).join(', ')}.',
                          'Added ${_authorizedAppDate(app.firstAt)} · last used ${_authorizedAppDate(app.lastAt)}.',
                        ].join('\n'),
                        leading: PikoServerIcon(
                          initials: _authorizedAppInitials(app.name),
                          imageUrl: YapinMediaUrlBuilder.resolve(
                            'icons',
                            app.iconPath,
                          ),
                          size: 42,
                        ),
                        trailing: PikoButton(
                          label: 'Remove',
                          size: PikoButtonSize.sm,
                          variant: PikoButtonVariant.danger,
                          onPressed: () =>
                              _confirmRevokeAuthorizedApp(context, app),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildAccessibilityTab(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    final controller = ref.read(settingsControllerProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PikoSettingsSection(
          title: 'Display',
          description: 'Adjust scale and motion to suit your needs.',
          child: Column(
            children: [
              PikoSlider(
                label: 'App zoom level',
                value: settings.appZoom.toDouble(),
                min: 50,
                max: 200,
                step: 5,
                defaultValue: 100,
                marks: const [50, 75, 100, 125, 150, 175, 200],
                labelAllMarks: true,
                commitOnRelease: true,
                formatValue: (value) => '${value.round()}%',
                onChanged: (value) => controller.setAppZoom(value.round()),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Use Ctrl/Cmd + + or − to zoom; Ctrl/Cmd + 0 resets.',
                  style: TextStyle(
                    color: context.pikoColors.textMuted,
                    fontSize: 12,
                  ),
                ),
              ),
              PikoSettingTile(
                title: 'Reduce motion',
                description: 'Reduce animated effects.',
                trailing: PikoSwitch(
                  value: settings.reduceMotion,
                  onChanged: (_) => controller.toggleReduceMotion(),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        PikoSettingsSection(
          title: 'Messages',
          description: 'Tune message text size and spacing.',
          child: Column(
            children: [
              PikoSlider(
                label: 'Chat font size',
                value: settings.chatFontSize.toDouble(),
                min: 12,
                max: 24,
                step: 1,
                defaultValue: 14,
                marks: const [12, 14, 16, 18, 20, 22, 24],
                formatValue: (value) => '${value.round()}px',
                onChanged: (value) => controller.setChatFontSize(value.round()),
              ),
              const SizedBox(height: 22),
              PikoSlider(
                label: 'Space between message groups',
                value: settings.messageGroupSpacing.toDouble(),
                min: 0,
                max: 24,
                step: 1,
                defaultValue: 9,
                marks: const [0, 4, 9, 12, 16, 20, 24],
                formatValue: (value) => '${value.round()}px',
                onChanged: (value) =>
                    controller.setMessageGroupSpacing(value.round()),
              ),
              PikoSettingTile(
                title: 'Compact message mode',
                description: 'Reduce spacing between messages.',
                trailing: PikoSwitch(
                  value: settings.compactMode,
                  onChanged: (_) => controller.toggleCompactMode(),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAppearanceTab(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    final controller = ref.read(settingsControllerProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (supportsNativeTitleBarPreference) ...[
          PikoSettingsSection(
            title: 'Window',
            child: PikoSettingTile(
              title: 'Use native titlebar',
              description: 'Use your system’s titlebar and window controls.',
              trailing: PikoSwitch(
                value:
                    settings.useNativeTitleBar ?? supportsCustomWindowControls,
                onChanged:
                    settings.useNativeTitleBar == null ||
                        settings.changingTitleBar
                    ? null
                    : (native) async {
                        final saved = await controller.setNativeTitleBar(
                          native,
                        );
                        if (!mounted || !context.mounted || saved) return;
                        showPikoToast(
                          context: context,
                          message: 'Could not save your titlebar preference.',
                          variant: PikoToastVariant.danger,
                        );
                      },
              ),
            ),
          ),
          const SizedBox(height: 20),
        ],
        PikoSettingsSection(
          title: 'Typography',
          description: 'Choose a font and preview how it looks across Piko.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              PikoSettingsField(
                label: 'Interface font',
                child: PikoDropdown<String>(
                  value: settings.fontFamily,
                  items: <String>['Default', ..._googleFontFamilies],
                  labelBuilder: (family) =>
                      family == 'Default' ? 'System default' : family,
                  leadingBuilder: (family) => family == 'Default'
                      ? null
                      : SizedBox(
                          width: 30,
                          child: Text(
                            'Aa',
                            style: GoogleFontsLite.getFont(
                              family,
                              fontSize: 14,
                            ),
                          ),
                        ),
                  semanticLabel: 'Interface font',
                  searchLabel: 'Search Google Fonts',
                  searchHintText: 'Type a font name…',
                  searchable: true,
                  onChanged: controller.setFontFamily,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: context.pikoColors.composerBg,
                  borderRadius: BorderRadius.circular(PikoRadii.md),
                  border: Border.all(color: context.pikoColors.border),
                ),
                child: Text(
                  'The quick brown fox jumps over the lazy dog',
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: context.pikoColors.textPrimary),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        PikoSettingsSection(
          title: 'Emoji set',
          description: 'Choose how standard emoji appear throughout Piko.',
          child: PikoSettingsField(
            label: 'Emoji style',
            child: PikoDropdown<PikoEmojiSet>(
              value: settings.emojiSet,
              items: PikoEmojiSet.values,
              labelBuilder: (set) => switch (set) {
                PikoEmojiSet.fluent => 'Microsoft Fluent',
                PikoEmojiSet.twemoji => 'Twemoji',
                PikoEmojiSet.system => 'System emoji',
              },
              semanticLabel: 'Emoji style',
              searchLabel: 'Search emoji styles',
              searchable: true,
              onChanged: controller.setEmojiSet,
            ),
          ),
        ),
        const SizedBox(height: 20),
        PikoSettingsSection(
          title: 'Message layout',
          description: 'Choose how much conversation fits on screen.',
          child: PikoSettingTile(
            title: 'Compact message mode',
            description: 'Reduce vertical spacing between messages to fit more history on screen.',
            trailing: PikoSwitch(
              value: settings.compactMode,
              onChanged: (_) => ref
                  .read(settingsControllerProvider.notifier)
                  .toggleCompactMode(),
            ),
          ),
        ),
        const SizedBox(height: 20),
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
                title: 'Autoplay decorative animations',
                description: 'Play animated avatars, decorations, names, server icons and banners continuously. When off, hover to play.',
                trailing: PikoSwitch(
                  value: settings.autoplayDecorations && !settings.reduceMotion,
                  onChanged: settings.reduceMotion
                      ? null
                      : ref.read(settingsControllerProvider.notifier).setAutoplayDecorations,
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
                description: 'Keep decorative images and name effects still, including on hover.',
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
    final controller = ref.read(settingsControllerProvider.notifier);
    final workspace = ref.watch(workspaceControllerProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        PikoSettingsSection(
          title: 'Chat behavior',
          description:
              'Control message sending and live conversation feedback.',
          child: Column(
            children: <Widget>[
              PikoSettingTile(
                title: 'Press Enter to send',
                description: 'When enabled, Enter sends messages and Shift+Enter inserts a newline.',
                trailing: PikoSwitch(
                  value: settings.sendOnEnter,
                  onChanged: (_) => controller.toggleSendOnEnter(),
                ),
              ),
              PikoSettingTile(
                title: 'Show typing indicators',
                description: 'Show who is currently typing beneath the message timeline.',
                trailing: PikoSwitch(
                  value: settings.showTypingIndicators,
                  onChanged: (_) => controller.toggleTypingIndicators(),
                ),
              ),
              PikoSettingTile(
                title: 'Show rich previews in chat',
                description: 'Show link and server embed cards. Turn this off to keep chat lighter and reduce image loading.',
                trailing: PikoSwitch(
                  value: settings.showMessageEmbeds,
                  onChanged: (_) => controller.toggleShowMessageEmbeds(),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        PikoSettingsSection(
          title: 'Quick reactions',
          description: 'Your go-to emojis, one click away on every message. Server emojis work too.',
          child: _QuickReactionsSettings(
            values: settings.quickReactionEmojis,
            emojis: workspace.emojisById,
            onChanged: controller.setQuickReactionEmojis,
            onOpenPicker: _openQuickReactionPicker,
          ),
        ),
      ],
    );
  }

  void _openQuickReactionPicker(
    BuildContext anchorContext, {
    required int? replaceIndex,
  }) {
    final workspace = ref.read(workspaceControllerProvider);
    final settings = ref.read(settingsControllerProvider);
    final anchorBox = anchorContext.findRenderObject() as RenderBox?;
    if (anchorBox == null || !anchorBox.hasSize) return;
    final anchorRect = anchorBox.localToGlobal(Offset.zero) & anchorBox.size;
    showPikoPopover<void>(
      context: anchorContext,
      barrierLabel: 'Dismiss quick reaction picker',
      transitionDuration: PikoMotion.fast,
      builder: (dialogContext) => LayoutBuilder(
        builder: (layoutContext, constraints) {
          final anchor = pikoPopoverLocalRect(dialogContext, anchorRect);
          final rect = pikoPopoverRect(
            anchor: anchor,
            viewport: constraints.biggest,
            desired: const Size(430, 470),
            margin: 12,
            gap: 8,
          );
          return Stack(
            children: <Widget>[
              Positioned(
                left: rect.left,
                top: rect.top,
                child: SizedBox(
                  width: rect.width,
                  height: rect.height,
                  child: ComposerMediaPicker(
                    userId: workspace.currentUserId,
                    initialTab: MediaPickerTab.emojis,
                    emojisOnly: true,
                    emojis: workspace.emojisById,
                    servers: workspace.servers,
                    onLoadStickers: () async => const <YapinSticker>[],
                    onSearchGifs: (_) async => const <YapinGif>[],
                    onInsertText: (emoji) {
                      final next = [...settings.quickReactionEmojis];
                      if (replaceIndex == null) {
                        if (next.length < 5) next.add(emoji);
                      } else if (replaceIndex < next.length) {
                        next[replaceIndex] = emoji;
                      }
                      ref
                          .read(settingsControllerProvider.notifier)
                          .setQuickReactionEmojis(next);
                      Navigator.of(dialogContext).pop();
                    },
                    onSendMedia: (_) {},
                    onClose: () => Navigator.of(dialogContext).pop(),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildKeybindsTab(BuildContext context) {
    final colors = context.pikoColors;
    final settings = ref.watch(settingsControllerProvider);
    final primary = PikoShortcutLabels.primary;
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
            id: 'zoomIn',
            label: 'Zoom in',
            category: 'Application',
            fallback: LogicalKeyboardKey.equal,
            shift: false,
            alt: false,
          ),
          (
            id: 'zoomOut',
            label: 'Zoom out',
            category: 'Application',
            fallback: LogicalKeyboardKey.minus,
            shift: false,
            alt: false,
          ),
          (
            id: 'zoomReset',
            label: 'Reset zoom',
            category: 'Application',
            fallback: LogicalKeyboardKey.digit0,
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
            id: 'pushToTalk',
            label: 'Hold to talk',
            category: 'Voice',
            fallback: LogicalKeyboardKey.backquote,
            shift: false,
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
                                      if (bind.id != 'pushToTalk')
                                        PikoKeycap(primary),
                                      if (bind.shift) ...<Widget>[
                                        const SizedBox(width: 3),
                                        const PikoKeycap('⇧'),
                                      ],
                                      if (bind.alt) ...<Widget>[
                                        const SizedBox(width: 3),
                                        PikoKeycap(
                                          PikoShortcutLabels.alternate,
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

  Widget _buildUpdatesTab(BuildContext context) {
    final update = ref.watch(updateControllerProvider);
    final updateCtrl = ref.read(updateControllerProvider.notifier);
    final settings = ref.watch(settingsControllerProvider);
    final colors = context.pikoColors;
    final canInstall =
        update.eligibility.canInstallInPlace &&
        update.latestRelease?.assetFor(update.platform) != null;

    Future<void> openReleasePage() async {
      final target = update.latestRelease?.releaseUrl.trim().isNotEmpty == true
          ? update.latestRelease!.releaseUrl.trim()
          : 'https://github.com/ilyeshdz/piko/releases';
      final currentSettings = ref.read(settingsControllerProvider);
      final approved = await confirmPikoExternalLink(
        context: context,
        url: target,
        trustedDomains: currentSettings.trustedLinkDomains,
        onTrustDomain: ref
            .read(settingsControllerProvider.notifier)
            .trustLinkDomain,
      );
      if (!approved || !context.mounted) return;
      await ref.read(nativeBrowserBridgeProvider).openExternalUrl(target);
    }

    final statusText = switch (update.phase) {
      UpdatePhase.idle => 'Not checked yet this session',
      UpdatePhase.checking => 'Checking for updates…',
      UpdatePhase.upToDate => "You're up to date",
      UpdatePhase.available =>
        'Update available: ${update.latestRelease?.displayTitle ?? ''}',
      UpdatePhase.downloading =>
        'Downloading ${update.latestRelease?.displayTitle ?? 'update'}… ${(update.downloadProgress * 100).round()}%',
      UpdatePhase.verifying => 'Verifying checksum and extracting…',
      UpdatePhase.readyToInstall =>
        '${update.latestRelease?.displayTitle ?? 'Update'} is ready to install',
      UpdatePhase.installing => 'Restarting Piko…',
      UpdatePhase.error => update.errorMessage ?? 'Update check failed',
    };

    String formatLastChecked(DateTime? dt) {
      if (dt == null) return 'Never';
      final local = dt.toLocal();
      final hh = local.hour.toString().padLeft(2, '0');
      final mm = local.minute.toString().padLeft(2, '0');
      return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')} $hh:$mm';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _InfoCard(
          rows: <Widget>[
            const _InfoRow(label: 'Release channel', value: 'Alpha'),
            _InfoRow(
              label: 'Installed version',
              value: update.currentBuild.fullVersionLabel,
              monospace: true,
            ),
            _InfoRow(
              label: 'Last checked',
              value: formatLastChecked(update.lastCheckedAt),
            ),
            _InfoRow(label: 'Status', value: statusText),
          ],
        ),
        if (update.errorMessage != null) ...<Widget>[
          const SizedBox(height: 12),
          PikoBanner(
            message: update.errorMessage!,
            variant: PikoBannerVariant.danger,
          ),
        ],
        if (!update.eligibility.canInstallInPlace &&
            update.eligibility.reason != null) ...<Widget>[
          const SizedBox(height: 12),
          PikoBanner(
            message: update.eligibility.reason!,
            variant: PikoBannerVariant.info,
          ),
        ],
        if (update.phase == UpdatePhase.downloading ||
            update.phase == UpdatePhase.verifying) ...<Widget>[
          const SizedBox(height: 14),
          PikoProgressBar(value: update.downloadProgress),
        ],
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            PikoButton(
              label: 'Check for updates',
              icon: LucideIcons.refreshCw,
              loading: update.phase == UpdatePhase.checking,
              onPressed: update.isBusy
                  ? null
                  : () => updateCtrl.checkForUpdates(
                      manual: true,
                      autoDownload: true,
                    ),
            ),
            if (update.phase == UpdatePhase.readyToInstall)
              PikoButton(
                label: 'Restart & update',
                onPressed: updateCtrl.installAndRestart,
              )
            else if (update.phase == UpdatePhase.downloading)
              PikoButton(
                label: 'Cancel',
                variant: PikoButtonVariant.secondary,
                onPressed: updateCtrl.cancelDownload,
              )
            else if (update.hasUpdateAvailable && canInstall)
              PikoButton(
                label: 'Download & install',
                variant: PikoButtonVariant.secondary,
                onPressed: updateCtrl.downloadAndStageUpdate,
              )
            else if (update.hasUpdateAvailable)
              PikoButton(
                label: 'Open download',
                variant: PikoButtonVariant.secondary,
                onPressed: openReleasePage,
              ),
            PikoButton(
              label: 'Releases',
              variant: PikoButtonVariant.ghost,
              onPressed: openReleasePage,
            ),
          ],
        ),
        const SizedBox(height: 18),
        PikoSettingTile(
          title: 'Desktop notifications',
          description: 'Show system notifications for new messages while Piko is in the background.',
          trailing: PikoSwitch(
            value: settings.desktopNotifications,
            onChanged: (value) => ref
                .read(settingsControllerProvider.notifier)
                .setDesktopNotifications(value),
          ),
        ),
        const SizedBox(height: 8),
        PikoSettingTile(
          title: 'Keep running in the system tray',
          description: 'Closing the window hides Piko so it can keep receiving messages.',
          trailing: PikoSwitch(
            value: settings.minimizeToTray,
            onChanged: (value) => ref
                .read(settingsControllerProvider.notifier)
                .setMinimizeToTray(value),
          ),
        ),
        const SizedBox(height: 18),
        PikoSettingTile(
          title: 'Automatic updates on launch',
          description: 'Check for newer alpha builds and download them automatically whenever Piko opens.',
          trailing: PikoSwitch(
            value: settings.autoUpdateOnLaunch,
            onChanged: (_) => ref
                .read(settingsControllerProvider.notifier)
                .toggleAutoUpdateOnLaunch(),
          ),
        ),
        if (update.latestRelease?.changes.isNotEmpty == true) ...<Widget>[
          const SizedBox(height: 18),
          Text(
            "What's changed in ${update.latestRelease!.displayTitle}",
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          for (final item in update.latestRelease!.changes)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '• $item',
                style: TextStyle(
                  color: colors.textSecondary,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
            ),
        ],
      ],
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
          title: 'Performance monitor',
          description: 'Show live RAM, CPU, frame times and cache usage over the workspace. Sampling pauses when hidden.',
          trailing: PikoSwitch(
            value: settings.performanceMonitor,
            onChanged: ref.read(settingsControllerProvider.notifier).setPerformanceMonitor,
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
    this.expanded = false,
  });

  final SettingsTab tab;
  final bool selected;
  final VoidCallback onTap;
  final bool expanded;

  @override
  State<_SettingsNavRow> createState() => _SettingsNavRowState();
}

class _SettingsNavRowState extends State<_SettingsNavRow> {
  @override
  Widget build(BuildContext context) => PikoSettingsNavItem(
    label: widget.tab.label,
    icon: widget.tab.icon,
    selected: widget.selected,
    expanded: widget.expanded,
    onTap: widget.onTap,
  );
}

class _SettingsSectionTree extends StatelessWidget {
  const _SettingsSectionTree({
    super.key,
    required this.targets,
    required this.selectedId,
    required this.onTap,
  });

  final List<PikoSettingsSectionTarget> targets;
  final String? selectedId;
  final ValueChanged<PikoSettingsSectionTarget> onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Padding(
      padding: const EdgeInsets.only(left: 20, right: 0, top: 2, bottom: 6),
      child: Container(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: colors.borderStrong)),
        ),
        padding: const EdgeInsets.only(left: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final target in targets)
              _SettingsSectionTreeItem(
                title: target.title,
                selected: target.id == selectedId,
                onTap: () => onTap(target),
              ),
          ],
        ),
      ),
    );
  }
}

class _SettingsSectionTreeItem extends StatefulWidget {
  const _SettingsSectionTreeItem({
    required this.title,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SettingsSectionTreeItem> createState() =>
      _SettingsSectionTreeItemState();
}

class _SettingsSectionTreeItemState extends State<_SettingsSectionTreeItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final highlighted = widget.selected || _hovered;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Semantics(
            button: true,
            selected: widget.selected,
            label: widget.title,
            child: AnimatedContainer(
              duration: PikoMotion.fast,
              curve: PikoMotion.curve,
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: highlighted ? colors.activeItemBg : Colors.transparent,
                borderRadius: BorderRadius.circular(PikoRadii.xs),
              ),
              child: Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: highlighted ? colors.textPrimary : colors.textMuted,
                  fontSize: 12.5,
                  fontWeight: widget.selected
                      ? FontWeight.w600
                      : FontWeight.w500,
                ),
              ),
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

class _BaseThemeSwatch extends StatelessWidget {
  const _BaseThemeSwatch({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final PikoThemePreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final palette = PikoColors.forPreset(preset);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Semantics(
          button: true,
          selected: selected,
          label: '${preset.label} theme',
          child: SizedBox(
            width: 78,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AnimatedContainer(
                      duration: PikoMotion.fast,
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: palette.chatBg,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected
                              ? colors.accent
                              : palette.borderStrong,
                          width: selected ? 3 : 2,
                        ),
                      ),
                    ),
                    if (selected)
                      Positioned(
                        right: -1,
                        top: -1,
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: colors.accent,
                            shape: BoxShape.circle,
                            border: Border.all(color: colors.chatBg, width: 2),
                          ),
                          child: Icon(
                            LucideIcons.check,
                            size: 12,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  preset.label,
                  style: TextStyle(
                    color: selected ? colors.textPrimary : colors.textSecondary,
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemeBackupRow extends StatelessWidget {
  const _ThemeBackupRow({
    required this.title,
    required this.description,
    required this.action,
    this.isLast = false,
  });

  final String title;
  final String description;
  final Widget action;
  final bool isLast;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      PikoSettingTile(title: title, description: description, trailing: action),
      if (!isLast) Divider(height: 1, color: context.pikoColors.border),
    ],
  );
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
                    fontFamily: monospace ? kPikoMonospaceFamily : null,
                    fontFamilyFallback: monospace
                        ? kPikoMonospaceFallback
                        : null,
                    fontFeatures: monospace
                        ? const <FontFeature>[FontFeature.tabularFigures()]
                        : null,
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

class _QuickReactionsSettings extends StatelessWidget {
  const _QuickReactionsSettings({
    required this.values,
    required this.emojis,
    required this.onChanged,
    required this.onOpenPicker,
  });

  final List<String> values;
  final Map<String, YapinEmoji> emojis;
  final ValueChanged<List<String>> onChanged;
  final void Function(BuildContext context, {required int? replaceIndex})
  onOpenPicker;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.hoverBg,
            border: Border.all(color: colors.borderStrong),
            borderRadius: BorderRadius.circular(PikoRadii.md),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (var index = 0; index < values.length; index++)
                    _QuickReactionSlot(
                      value: values[index],
                      emojis: emojis,
                      onTap: (anchorContext) =>
                          onOpenPicker(anchorContext, replaceIndex: index),
                      onRemove: values.length > 3
                          ? () => onChanged([...values]..removeAt(index))
                          : null,
                    ),
                  if (values.length < 5)
                    Builder(
                      builder: (buttonContext) => _QuickReactionAddSlot(
                        onTap: () =>
                            onOpenPicker(buttonContext, replaceIndex: null),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Pick 3 to 5. They show when you hover a message and at the top of the message menu.',
                style: TextStyle(color: colors.textSecondary, fontSize: 12.5),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuickReactionSlot extends StatefulWidget {
  const _QuickReactionSlot({
    required this.value,
    required this.emojis,
    required this.onTap,
    this.onRemove,
  });

  final String value;
  final Map<String, YapinEmoji> emojis;
  final ValueChanged<BuildContext> onTap;
  final VoidCallback? onRemove;

  @override
  State<_QuickReactionSlot> createState() => _QuickReactionSlotState();
}

class _QuickReactionSlotState extends State<_QuickReactionSlot> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Builder(
      builder: (buttonContext) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            GestureDetector(
              onTap: () => widget.onTap(buttonContext),
              child: Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.sidebarBg,
                  border: Border.all(color: colors.borderStrong, width: 1.5),
                  borderRadius: BorderRadius.circular(PikoRadii.md),
                ),
                child: PikoEmojiDisplay(
                  value: widget.value,
                  emojiById: widget.emojis,
                  emojis: widget.emojis.values.toList(growable: false),
                  size: 25,
                ),
              ),
            ),
            if (_hovered && widget.onRemove != null)
              Positioned(
                top: -8,
                right: -8,
                child: PikoIconButton(
                  icon: LucideIcons.x,
                  tooltip: 'Remove quick reaction',
                  size: 20,
                  iconSize: 12,
                  onPressed: widget.onRemove,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _QuickReactionAddSlot extends StatelessWidget {
  const _QuickReactionAddSlot({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Semantics(
      button: true,
      label: 'Add quick reaction',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.transparent,
              border: Border.all(color: colors.borderStrong, width: 1.5),
              borderRadius: BorderRadius.circular(PikoRadii.md),
            ),
            child: Icon(LucideIcons.plus, size: 20, color: colors.textPrimary),
          ),
        ),
      ),
    );
  }
}
