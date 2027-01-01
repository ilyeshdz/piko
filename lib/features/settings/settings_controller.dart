import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/platform/window_bridge.dart';
import '../../core/voice/voice_audio_preferences.dart';
import '../../core/voice/voice_screen_share_options.dart';
import '../../ui/piko_cosmetics_scope.dart';
import '../../ui/piko_emoji_input.dart';
import '../../ui/tokens.dart';
import 'custom_theme.dart';

class PikoSettingsState {
  const PikoSettingsState({
    this.themePreset = PikoThemePreset.oled,
    this.primaryColorHex = PikoColors.defaultAccentHex,
    this.customThemes = const <PikoCustomTheme>[],
    this.activeCustomThemeId = '',
    this.fontFamily = 'Default',
    this.emojiSet = PikoEmojiSet.fluent,
    this.appZoom = 100,
    this.chatFontSize = 14,
    this.quickReactionEmojis = const <String>['👍', '❤️', '🚀'],
    this.messageGroupSpacing = 9,
    this.compactMode = false,
    this.showTypingIndicators = true,
    this.showMessageEmbeds = true,
    this.sendOnEnter = true,
    this.micMuted = false,
    this.deafened = false,
    this.joinVoiceMuted = false,
    this.voiceInputId = '',
    this.voiceOutputId = '',
    this.voiceAudio = const VoiceAudioPreferences(),
    this.voiceScreenShare = const VoiceScreenSharePreferences(),
    this.presenceStatus = 'online',
    this.favoriteChannelIds = const <String>{},
    this.trustedLinkDomains = const <String>{},
    this.hideMutedChannelsServerIds = const <String>{},
    this.openFolderIds = const <String>{},
    this.useHetznerProxy = true,
    this.useBinaryRealtime = false,
    this.developerMode = false,
    this.performanceMonitor = false,
    this.highContrast = false,
    this.useNativeTitleBar,
    this.changingTitleBar = false,
    this.disableAllDecorations = false,
    this.showNameplates = true,
    this.showProfileEffects = true,
    this.showAvatarDecorations = true,
    this.showCustomNameStyles = true,
    this.showNameTextEffects = true,
    this.reduceMotion = false,
    this.autoplayDecorations = false,
    this.autoUpdateOnLaunch = true,
    this.desktopNotifications = true,
    this.minimizeToTray = true,
    this.keybindOverrides = const <String, int>{},
  });

  final PikoThemePreset themePreset;
  final String primaryColorHex;
  final List<PikoCustomTheme> customThemes;
  final String activeCustomThemeId;
  final String fontFamily;
  final PikoEmojiSet emojiSet;
  final int appZoom;
  final int chatFontSize;
  final List<String> quickReactionEmojis;
  final int messageGroupSpacing;
  final bool compactMode;
  final bool showTypingIndicators;
  final bool showMessageEmbeds;
  final bool sendOnEnter;
  final bool micMuted;
  final bool deafened;
  final bool joinVoiceMuted;
  final String voiceInputId;
  final String voiceOutputId;
  final VoiceAudioPreferences voiceAudio;
  final VoiceScreenSharePreferences voiceScreenShare;
  final String presenceStatus;
  final Set<String> favoriteChannelIds;
  final Set<String> trustedLinkDomains;
  final Set<String> hideMutedChannelsServerIds;
  final Set<String> openFolderIds;
  final bool useHetznerProxy;
  final bool useBinaryRealtime;
  final bool developerMode;
  final bool performanceMonitor;
  final bool highContrast;
  /// Effective native mode, once the desktop runner has accepted the preference.
  final bool? useNativeTitleBar;
  final bool changingTitleBar;
  final bool disableAllDecorations;
  final bool showNameplates;
  final bool showProfileEffects;
  final bool showAvatarDecorations;
  final bool showCustomNameStyles;
  final bool showNameTextEffects;
  final bool reduceMotion;
  final bool autoplayDecorations;
  final bool autoUpdateOnLaunch;
  final bool desktopNotifications;
  final bool minimizeToTray;
  final Map<String, int> keybindOverrides;

  PikoCosmeticsConfig get cosmeticsConfig => PikoCosmeticsConfig(
    disableAllDecorations: disableAllDecorations,
    showNameplates: showNameplates,
    showProfileEffects: showProfileEffects,
    showAvatarDecorations: showAvatarDecorations,
    showCustomNameStyles: showCustomNameStyles,
    showNameTextEffects: showNameTextEffects,
    reduceMotion: reduceMotion,
    autoplayDecorations: autoplayDecorations,
  );

  PikoSettingsState copyWith({
    PikoThemePreset? themePreset,
    String? primaryColorHex,
    List<PikoCustomTheme>? customThemes,
    String? activeCustomThemeId,
    String? fontFamily,
    PikoEmojiSet? emojiSet,
    int? appZoom,
    int? chatFontSize,
    List<String>? quickReactionEmojis,
    int? messageGroupSpacing,
    bool? compactMode,
    bool? showTypingIndicators,
    bool? showMessageEmbeds,
    bool? sendOnEnter,
    bool? micMuted,
    bool? deafened,
    bool? joinVoiceMuted,
    String? voiceInputId,
    String? voiceOutputId,
    VoiceAudioPreferences? voiceAudio,
    VoiceScreenSharePreferences? voiceScreenShare,
    String? presenceStatus,
    Set<String>? favoriteChannelIds,
    Set<String>? trustedLinkDomains,
    Set<String>? hideMutedChannelsServerIds,
    Set<String>? openFolderIds,
    bool? useHetznerProxy,
    bool? useBinaryRealtime,
    bool? developerMode,
    bool? performanceMonitor,
    bool? highContrast,
    bool? useNativeTitleBar,
    bool? changingTitleBar,
    bool? disableAllDecorations,
    bool? showNameplates,
    bool? showProfileEffects,
    bool? showAvatarDecorations,
    bool? showCustomNameStyles,
    bool? showNameTextEffects,
    bool? reduceMotion,
    bool? autoplayDecorations,
    bool? autoUpdateOnLaunch,
    bool? desktopNotifications,
    bool? minimizeToTray,
    Map<String, int>? keybindOverrides,
  }) {
    return PikoSettingsState(
      themePreset: themePreset ?? this.themePreset,
      primaryColorHex: primaryColorHex ?? this.primaryColorHex,
      customThemes: customThemes ?? this.customThemes,
      activeCustomThemeId: activeCustomThemeId ?? this.activeCustomThemeId,
      fontFamily: fontFamily ?? this.fontFamily,
      emojiSet: emojiSet ?? this.emojiSet,
      appZoom: appZoom ?? this.appZoom,
      chatFontSize: chatFontSize ?? this.chatFontSize,
      quickReactionEmojis: quickReactionEmojis ?? this.quickReactionEmojis,
      messageGroupSpacing: messageGroupSpacing ?? this.messageGroupSpacing,
      compactMode: compactMode ?? this.compactMode,
      showTypingIndicators: showTypingIndicators ?? this.showTypingIndicators,
      showMessageEmbeds: showMessageEmbeds ?? this.showMessageEmbeds,
      sendOnEnter: sendOnEnter ?? this.sendOnEnter,
      micMuted: micMuted ?? this.micMuted,
      deafened: deafened ?? this.deafened,
      joinVoiceMuted: joinVoiceMuted ?? this.joinVoiceMuted,
      voiceInputId: voiceInputId ?? this.voiceInputId,
      voiceOutputId: voiceOutputId ?? this.voiceOutputId,
      voiceAudio: voiceAudio ?? this.voiceAudio,
      voiceScreenShare: voiceScreenShare ?? this.voiceScreenShare,
      presenceStatus: presenceStatus ?? this.presenceStatus,
      favoriteChannelIds: favoriteChannelIds ?? this.favoriteChannelIds,
      trustedLinkDomains: trustedLinkDomains ?? this.trustedLinkDomains,
      hideMutedChannelsServerIds:
          hideMutedChannelsServerIds ?? this.hideMutedChannelsServerIds,
      openFolderIds: openFolderIds ?? this.openFolderIds,
      useHetznerProxy: useHetznerProxy ?? this.useHetznerProxy,
      useBinaryRealtime: useBinaryRealtime ?? this.useBinaryRealtime,
      developerMode: developerMode ?? this.developerMode,
      performanceMonitor: performanceMonitor ?? this.performanceMonitor,
      highContrast: highContrast ?? this.highContrast,
      useNativeTitleBar: useNativeTitleBar ?? this.useNativeTitleBar,
      changingTitleBar: changingTitleBar ?? this.changingTitleBar,
      disableAllDecorations:
          disableAllDecorations ?? this.disableAllDecorations,
      showNameplates: showNameplates ?? this.showNameplates,
      showProfileEffects: showProfileEffects ?? this.showProfileEffects,
      showAvatarDecorations:
          showAvatarDecorations ?? this.showAvatarDecorations,
      showCustomNameStyles: showCustomNameStyles ?? this.showCustomNameStyles,
      showNameTextEffects: showNameTextEffects ?? this.showNameTextEffects,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      autoplayDecorations: autoplayDecorations ?? this.autoplayDecorations,
      autoUpdateOnLaunch: autoUpdateOnLaunch ?? this.autoUpdateOnLaunch,
      desktopNotifications: desktopNotifications ?? this.desktopNotifications,
      minimizeToTray: minimizeToTray ?? this.minimizeToTray,
      keybindOverrides: keybindOverrides ?? this.keybindOverrides,
    );
  }
}

final settingsControllerProvider =
    NotifierProvider<SettingsController, PikoSettingsState>(
      SettingsController.new,
    );

class SettingsController extends Notifier<PikoSettingsState> {
  static const String _kTheme = 'piko.settings.theme';
  static const String _kPrimaryColor = 'piko.settings.primaryColor';
  static const String _kCustomThemes = 'piko.settings.customThemes';
  static const String _kActiveCustomTheme = 'piko.settings.activeCustomTheme';
  static const String _kFontFamily = 'piko.settings.fontFamily';
  static const String _kEmojiSet = 'piko.settings.emojiSet';
  static const String _kAppZoom = 'piko.settings.appZoom';
  static const String _kChatFontSize = 'piko.settings.chatFontSize';
  static const String _kQuickReactionEmojis =
      'piko.settings.quickReactionEmojis';
  static const String _kMessageGroupSpacing =
      'piko.settings.messageGroupSpacing';
  static const String _kCompact = 'piko.settings.compact';
  static const String _kTyping = 'piko.settings.typing';
  static const String _kShowMessageEmbeds = 'piko.settings.showMessageEmbeds';
  static const _kJoinVoiceMuted = 'piko.settings.voice.joinMuted';
  static const _kVoiceInputId = 'piko.settings.voice.inputId';
  static const _kVoiceOutputId = 'piko.settings.voice.outputId';
  static const _kVoiceAudio = 'piko.settings.voice.audio';
  static const _kVoiceScreenShare = 'piko.settings.voice.screenShare';
  static const String _kSendOnEnter = 'piko.settings.sendOnEnter';
  static const String _kFavorites = 'piko.settings.favorites';
  static const String _kTrustedLinkDomains = 'piko.settings.trustedLinkDomains';
  static const String _kHideMutedServers = 'piko.settings.hideMutedServers';
  static const String _kOpenFolders = 'piko.settings.openFolders';
  static const String _kHetzner = 'piko.settings.useHetznerProxy';
  static const String _kBinaryRt = 'piko.settings.useBinaryRealtime';
  static const String _kDevMode = 'piko.settings.developerMode';
  static const String _kMonitor = 'piko.settings.performanceMonitor';
  static const String _kNativeTitleBar = 'piko.settings.useNativeTitleBar';
  static const String _kHighContrast = 'piko.settings.highContrast';
  static const String _kDisableAllDecorations =
      'piko.settings.disableAllDecorations';
  static const String _kShowNameplates = 'piko.settings.showNameplates';
  static const String _kShowProfileEffects = 'piko.settings.showProfileEffects';
  static const String _kShowAvatarDecorations =
      'piko.settings.showAvatarDecorations';
  static const String _kShowCustomNameStyles =
      'piko.settings.showCustomNameStyles';
  static const String _kShowNameTextEffects =
      'piko.settings.showNameTextEffects';
  static const String _kReduceMotion = 'piko.settings.reduceMotion';
  static const String _kAutoplayDecorations = 'piko.settings.autoplayDecorations';
  static const String _kAutoUpdateOnLaunch = 'piko.settings.autoUpdateOnLaunch';
  static const String _kDesktopNotifications = 'piko.settings.desktopNotifications';
  static const String _kMinimizeToTray = 'piko.settings.minimizeToTray';
  static const String _kKeybinds = 'piko.settings.keybinds';

  SharedPreferences? _prefs;
  bool _trustedLinkDomainsEdited = false;

  @override
  PikoSettingsState build() {
    Future<void>.microtask(_hydrate);
    return const PikoSettingsState();
  }

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!ref.mounted) return;
      _prefs = prefs;
      final themeName = prefs.getString(_kTheme);
      final preset =
          PikoThemePreset.values
              .where((p) => p.name == themeName)
              .firstOrNull ??
          state.themePreset;
      state = state.copyWith(
        themePreset: preset,
        primaryColorHex:
            prefs.getString(_kPrimaryColor) ?? state.primaryColorHex,
        customThemes: _readCustomThemes(prefs.getString(_kCustomThemes)),
        activeCustomThemeId: prefs.getString(_kActiveCustomTheme) ?? '',
        fontFamily: prefs.getString(_kFontFamily) ?? state.fontFamily,
        emojiSet: PikoEmojiSet.values.firstWhere(
          (set) => set.name == prefs.getString(_kEmojiSet),
          orElse: () => state.emojiSet,
        ),
        appZoom: (prefs.getInt(_kAppZoom) ?? state.appZoom).clamp(50, 200),
        chatFontSize: (prefs.getInt(_kChatFontSize) ?? state.chatFontSize)
            .clamp(12, 24),
        quickReactionEmojis: _normalizeQuickReactionEmojis(
          prefs.getStringList(_kQuickReactionEmojis) ??
              state.quickReactionEmojis,
        ),
        messageGroupSpacing:
            (prefs.getInt(_kMessageGroupSpacing) ?? state.messageGroupSpacing)
                .clamp(0, 24),
        compactMode: prefs.getBool(_kCompact) ?? state.compactMode,
        showTypingIndicators:
            prefs.getBool(_kTyping) ?? state.showTypingIndicators,
        showMessageEmbeds:
            prefs.getBool(_kShowMessageEmbeds) ?? state.showMessageEmbeds,
        sendOnEnter: prefs.getBool(_kSendOnEnter) ?? state.sendOnEnter,
        joinVoiceMuted: prefs.getBool(_kJoinVoiceMuted) ?? state.joinVoiceMuted,
        voiceInputId: prefs.getString(_kVoiceInputId) ?? state.voiceInputId,
        voiceOutputId: prefs.getString(_kVoiceOutputId) ?? state.voiceOutputId,
        voiceAudio: _readVoiceAudio(prefs.getString(_kVoiceAudio)),
        voiceScreenShare: _readVoiceScreenShare(
          prefs.getString(_kVoiceScreenShare),
        ),
        favoriteChannelIds:
            prefs.getStringList(_kFavorites)?.toSet() ??
            state.favoriteChannelIds,
        trustedLinkDomains: _trustedLinkDomainsEdited
            ? state.trustedLinkDomains
            : (prefs
                      .getStringList(_kTrustedLinkDomains)
                      ?.map((domain) => domain.toLowerCase().trim())
                      .where((domain) => domain.isNotEmpty)
                      .toSet() ??
                  state.trustedLinkDomains),
        hideMutedChannelsServerIds:
            prefs.getStringList(_kHideMutedServers)?.toSet() ??
            state.hideMutedChannelsServerIds,
        openFolderIds:
            prefs.getStringList(_kOpenFolders)?.toSet() ?? state.openFolderIds,
        useHetznerProxy: prefs.getBool(_kHetzner) ?? state.useHetznerProxy,
        useBinaryRealtime: prefs.getBool(_kBinaryRt) ?? state.useBinaryRealtime,
        developerMode: prefs.getBool(_kDevMode) ?? state.developerMode,
        performanceMonitor: prefs.getBool(_kMonitor) ?? state.performanceMonitor,
        highContrast: prefs.getBool(_kHighContrast) ?? state.highContrast,
        disableAllDecorations:
            prefs.getBool(_kDisableAllDecorations) ??
            state.disableAllDecorations,
        showNameplates: prefs.getBool(_kShowNameplates) ?? state.showNameplates,
        showProfileEffects:
            prefs.getBool(_kShowProfileEffects) ?? state.showProfileEffects,
        showAvatarDecorations:
            prefs.getBool(_kShowAvatarDecorations) ??
            state.showAvatarDecorations,
        showCustomNameStyles:
            prefs.getBool(_kShowCustomNameStyles) ?? state.showCustomNameStyles,
        showNameTextEffects:
            prefs.getBool(_kShowNameTextEffects) ?? state.showNameTextEffects,
        reduceMotion: prefs.getBool(_kReduceMotion) ?? state.reduceMotion,
        autoplayDecorations: prefs.getBool(_kAutoplayDecorations) ?? state.autoplayDecorations,
        autoUpdateOnLaunch:
            prefs.getBool(_kAutoUpdateOnLaunch) ?? state.autoUpdateOnLaunch,
        desktopNotifications:
            prefs.getBool(_kDesktopNotifications) ?? state.desktopNotifications,
        minimizeToTray: prefs.getBool(_kMinimizeToTray) ?? state.minimizeToTray,
        keybindOverrides: _readKeybindOverrides(prefs.getString(_kKeybinds)),
      );
    } on Object {
      // Ignore unavailable SharedPreferences (e.g. unmocked unit tests).
    }
    if (!ref.mounted || !supportsNativeTitleBarPreference) return;
    final native = _prefs?.get(_kNativeTitleBar) == true;
    final applied = await ref
        .read(windowBridgeProvider)
        .setNativeTitleBar(native);
    if (!ref.mounted || !applied) return;
    state = state.copyWith(useNativeTitleBar: native);
  }

  Future<bool> setNativeTitleBar(bool native) async {
    final previous = state.useNativeTitleBar;
    if (previous == null || state.changingTitleBar) return false;
    if (native == previous) return true;

    state = state.copyWith(changingTitleBar: true);
    final bridge = ref.read(windowBridgeProvider);
    try {
      final applied = await bridge.setNativeTitleBar(native);
      if (!ref.mounted || !applied) return false;
      state = state.copyWith(useNativeTitleBar: native);

      try {
        if (await _prefs?.setBool(_kNativeTitleBar, native) == true) return true;
      } on Exception {
        // Restore the previous titlebar when the preference cannot be saved.
      }
      if (!ref.mounted) return false;
      final restored = await bridge.setNativeTitleBar(previous);
      if (!ref.mounted) return false;
      if (restored) state = state.copyWith(useNativeTitleBar: previous);
      return false;
    } finally {
      if (ref.mounted) state = state.copyWith(changingTitleBar: false);
    }
  }

  void _save(void Function(SharedPreferences prefs) write) {
    final prefs = _prefs;
    if (prefs != null) {
      unawaited(Future<void>(() => write(prefs)).catchError((_) {}));
      return;
    }
    unawaited(
      SharedPreferences.getInstance()
          .then((p) {
            _prefs = p;
            write(p);
          })
          .catchError((_) {}),
    );
  }

  void setThemePreset(PikoThemePreset preset) {
    state = state.copyWith(themePreset: preset, activeCustomThemeId: '');
    _save((p) => p.setString(_kTheme, preset.name));
    _save((p) => p.setString(_kActiveCustomTheme, ''));
  }

  void saveCustomTheme(PikoCustomTheme theme, {bool activate = true}) {
    final themes = [...state.customThemes];
    final index = themes.indexWhere((item) => item.id == theme.id);
    if (index < 0) {
      themes.add(theme);
    } else {
      themes[index] = theme;
    }
    final activeId = activate ? theme.id : state.activeCustomThemeId;
    state = state.copyWith(
      customThemes: List.unmodifiable(themes),
      activeCustomThemeId: activeId,
    );
    _save((prefs) {
      prefs.setString(
        _kCustomThemes,
        jsonEncode(
          themes
              .map((item) => <String, Object?>{...item.toJson(), 'id': item.id})
              .toList(),
        ),
      );
      prefs.setString(_kActiveCustomTheme, activeId);
    });
  }

  void saveCustomThemes(Iterable<PikoCustomTheme> imported) {
    final themes = [...state.customThemes];
    for (final theme in imported) {
      final index = themes.indexWhere((item) => item.id == theme.id);
      if (index < 0) {
        themes.add(theme);
      } else {
        themes[index] = theme;
      }
    }
    state = state.copyWith(customThemes: List.unmodifiable(themes));
    _save(
      (prefs) => prefs.setString(
        _kCustomThemes,
        jsonEncode(
          themes
              .map((item) => <String, Object?>{...item.toJson(), 'id': item.id})
              .toList(),
        ),
      ),
    );
  }

  void resetThemeData() {
    state = state.copyWith(
      themePreset: PikoThemePreset.oled,
      primaryColorHex: PikoColors.defaultAccentHex,
      fontFamily: 'Default',
      emojiSet: PikoEmojiSet.fluent,
      customThemes: const <PikoCustomTheme>[],
      activeCustomThemeId: '',
      highContrast: false,
    );
    _save((prefs) {
      prefs.setString(_kTheme, PikoThemePreset.oled.name);
      prefs.setString(_kPrimaryColor, PikoColors.defaultAccentHex);
      prefs.setString(_kFontFamily, 'Default');
      prefs.setString(_kEmojiSet, PikoEmojiSet.fluent.name);
      prefs.setString(_kCustomThemes, '[]');
      prefs.setString(_kActiveCustomTheme, '');
      prefs.setBool(_kHighContrast, false);
    });
  }

  void activateCustomTheme(String id) {
    if (!state.customThemes.any((theme) => theme.id == id)) return;
    state = state.copyWith(activeCustomThemeId: id);
    _save((prefs) => prefs.setString(_kActiveCustomTheme, id));
  }

  void removeCustomTheme(String id) {
    final themes = state.customThemes.where((theme) => theme.id != id).toList();
    final activeId = state.activeCustomThemeId == id
        ? ''
        : state.activeCustomThemeId;
    state = state.copyWith(
      customThemes: List.unmodifiable(themes),
      activeCustomThemeId: activeId,
    );
    _save((prefs) {
      prefs.setString(
        _kCustomThemes,
        jsonEncode(
          themes
              .map((item) => <String, Object?>{...item.toJson(), 'id': item.id})
              .toList(),
        ),
      );
      prefs.setString(_kActiveCustomTheme, activeId);
    });
  }

  List<PikoCustomTheme> _readCustomThemes(String? source) {
    if (source == null || source.isEmpty) return const <PikoCustomTheme>[];
    try {
      final decoded = jsonDecode(source);
      if (decoded is! List) return const <PikoCustomTheme>[];
      return List.unmodifiable(
        decoded.whereType<Map>().map((raw) {
          final map = Map<String, dynamic>.from(raw);
          final id = map.remove('id')?.toString();
          return PikoCustomTheme.fromJson(map, id: id);
        }),
      );
    } on Object {
      return const <PikoCustomTheme>[];
    }
  }

  void setPrimaryColor(String hex) {
    state = state.copyWith(primaryColorHex: hex);
    _save((p) => p.setString(_kPrimaryColor, hex));
  }

  void setFontFamily(String family) {
    state = state.copyWith(fontFamily: family);
    _save((p) => p.setString(_kFontFamily, family));
  }

  void setEmojiSet(PikoEmojiSet emojiSet) {
    state = state.copyWith(emojiSet: emojiSet);
    _save((prefs) => prefs.setString(_kEmojiSet, emojiSet.name));
  }

  void setAppZoom(int value) {
    final next = value.clamp(50, 200);
    state = state.copyWith(appZoom: next);
    _save((p) => p.setInt(_kAppZoom, next));
  }

  void setChatFontSize(int value) {
    final next = value.clamp(12, 24);
    state = state.copyWith(chatFontSize: next);
    _save((p) => p.setInt(_kChatFontSize, next));
  }

  void setQuickReactionEmojis(List<String> values) {
    final next = _normalizeQuickReactionEmojis(values);
    state = state.copyWith(quickReactionEmojis: next);
    _save((prefs) => prefs.setStringList(_kQuickReactionEmojis, next));
  }

  static List<String> _normalizeQuickReactionEmojis(List<String> values) =>
      values
          .map((value) => value.trim())
          .where((value) => value.isNotEmpty)
          .toSet()
          .take(5)
          .toList(growable: false);

  void setMessageGroupSpacing(int value) {
    final next = value.clamp(0, 24);
    state = state.copyWith(messageGroupSpacing: next);
    _save((p) => p.setInt(_kMessageGroupSpacing, next));
  }

  void cycleTheme() {
    const order = PikoThemePreset.values;
    final nextIdx = (order.indexOf(state.themePreset) + 1) % order.length;
    setThemePreset(order[nextIdx]);
  }

  void toggleCompactMode() {
    final next = !state.compactMode;
    state = state.copyWith(compactMode: next);
    _save((p) => p.setBool(_kCompact, next));
  }

  void toggleTypingIndicators() {
    final next = !state.showTypingIndicators;
    state = state.copyWith(showTypingIndicators: next);
    _save((p) => p.setBool(_kTyping, next));
  }

  void toggleShowMessageEmbeds() {
    final next = !state.showMessageEmbeds;
    state = state.copyWith(showMessageEmbeds: next);
    _save((prefs) => prefs.setBool(_kShowMessageEmbeds, next));
  }

  void toggleSendOnEnter() {
    final next = !state.sendOnEnter;
    state = state.copyWith(sendOnEnter: next);
    _save((p) => p.setBool(_kSendOnEnter, next));
  }

  void setJoinVoiceMuted(bool value) {
    state = state.copyWith(joinVoiceMuted: value);
    _save((prefs) => prefs.setBool(_kJoinVoiceMuted, value));
  }

  static VoiceAudioPreferences _readVoiceAudio(String? encoded) {
    if (encoded != null) {
      try {
        final data = jsonDecode(encoded);
        if (data is Map<String, dynamic>) {
          return VoiceAudioPreferences.fromJson(data);
        }
      } on FormatException {
        // Keep the defaults if the saved preferences are unreadable.
      }
    }
    return const VoiceAudioPreferences();
  }

  void setVoiceAudio(VoiceAudioPreferences audio) {
    state = state.copyWith(voiceAudio: audio);
    _save((prefs) => prefs.setString(_kVoiceAudio, jsonEncode(audio.toJson())));
  }

  static VoiceScreenSharePreferences _readVoiceScreenShare(String? encoded) {
    if (encoded != null) {
      try {
        return VoiceScreenSharePreferences.fromJson(jsonDecode(encoded));
      } on FormatException {
        // Keep the defaults if the saved preferences are unreadable.
      }
    }
    return const VoiceScreenSharePreferences();
  }

  void setVoiceScreenShare(VoiceScreenSharePreferences value) {
    state = state.copyWith(voiceScreenShare: value);
    _save(
      (prefs) =>
          prefs.setString(_kVoiceScreenShare, jsonEncode(value.toJson())),
    );
  }

  void setVoiceDevice({required bool input, required String id}) {
    state = input ? state.copyWith(voiceInputId: id) : state.copyWith(voiceOutputId: id);
    _save((prefs) => prefs.setString(input ? _kVoiceInputId : _kVoiceOutputId, id));
  }

  void toggleMicMuted() {
    final next = !state.micMuted;
    state = state.copyWith(
      micMuted: next,
      deafened: next ? state.deafened : false,
    );
  }

  void toggleDeafened() {
    final next = !state.deafened;
    state = state.copyWith(
      deafened: next,
      micMuted: next ? true : state.micMuted,
    );
  }

  void setPresenceStatus(String status) {
    state = state.copyWith(presenceStatus: status);
  }

  void toggleFavoriteChannel(String channelId) {
    final next = Set<String>.from(state.favoriteChannelIds);
    if (!next.add(channelId)) {
      next.remove(channelId);
    }
    state = state.copyWith(favoriteChannelIds: next);
    _save((p) => p.setStringList(_kFavorites, next.toList()));
  }

  void trustLinkDomain(String domain) {
    final normalized = domain.trim().toLowerCase();
    if (normalized.isEmpty || state.trustedLinkDomains.contains(normalized)) {
      return;
    }
    final next = <String>{...state.trustedLinkDomains, normalized};
    _trustedLinkDomainsEdited = true;
    state = state.copyWith(trustedLinkDomains: next);
    _save((prefs) => prefs.setStringList(_kTrustedLinkDomains, next.toList()));
  }

  void untrustLinkDomain(String domain) {
    final next = Set<String>.from(state.trustedLinkDomains)..remove(domain);
    _trustedLinkDomainsEdited = true;
    state = state.copyWith(trustedLinkDomains: next);
    _save((prefs) => prefs.setStringList(_kTrustedLinkDomains, next.toList()));
  }

  void toggleHideMutedChannels(String serverId) {
    final next = Set<String>.from(state.hideMutedChannelsServerIds);
    if (!next.add(serverId)) {
      next.remove(serverId);
    }
    state = state.copyWith(hideMutedChannelsServerIds: next);
    _save((p) => p.setStringList(_kHideMutedServers, next.toList()));
  }

  void toggleFolderOpen(String folderId) {
    final next = Set<String>.from(state.openFolderIds);
    if (!next.add(folderId)) {
      next.remove(folderId);
    }
    state = state.copyWith(openFolderIds: next);
    _save((p) => p.setStringList(_kOpenFolders, next.toList()));
  }

  void toggleHetznerProxy() {
    final next = !state.useHetznerProxy;
    state = state.copyWith(useHetznerProxy: next);
    _save((p) => p.setBool(_kHetzner, next));
  }

  void toggleBinaryRealtime() {
    final next = !state.useBinaryRealtime;
    state = state.copyWith(useBinaryRealtime: next);
    _save((p) => p.setBool(_kBinaryRt, next));
  }

  void setPerformanceMonitor(bool enabled) {
    state = state.copyWith(performanceMonitor: enabled);
    _save((prefs) => prefs.setBool(_kMonitor, enabled));
  }

  void toggleDeveloperMode() {
    final next = !state.developerMode;
    state = state.copyWith(developerMode: next);
    _save((p) => p.setBool(_kDevMode, next));
  }

  void toggleHighContrast() {
    final next = !state.highContrast;
    state = state.copyWith(highContrast: next);
    _save((p) => p.setBool(_kHighContrast, next));
  }

  void toggleDisableAllDecorations() {
    final next = !state.disableAllDecorations;
    state = state.copyWith(disableAllDecorations: next);
    _save((p) => p.setBool(_kDisableAllDecorations, next));
  }

  void toggleShowNameplates() {
    final next = !state.showNameplates;
    state = state.copyWith(showNameplates: next);
    _save((p) => p.setBool(_kShowNameplates, next));
  }

  void toggleShowProfileEffects() {
    final next = !state.showProfileEffects;
    state = state.copyWith(showProfileEffects: next);
    _save((p) => p.setBool(_kShowProfileEffects, next));
  }

  void toggleShowAvatarDecorations() {
    final next = !state.showAvatarDecorations;
    state = state.copyWith(showAvatarDecorations: next);
    _save((p) => p.setBool(_kShowAvatarDecorations, next));
  }

  void toggleShowCustomNameStyles() {
    final next = !state.showCustomNameStyles;
    state = state.copyWith(showCustomNameStyles: next);
    _save((p) => p.setBool(_kShowCustomNameStyles, next));
  }

  void toggleShowNameTextEffects() {
    final next = !state.showNameTextEffects;
    state = state.copyWith(showNameTextEffects: next);
    _save((p) => p.setBool(_kShowNameTextEffects, next));
  }

  void setAutoplayDecorations(bool enabled) {
    state = state.copyWith(autoplayDecorations: enabled);
    _save((prefs) => prefs.setBool(_kAutoplayDecorations, enabled));
  }

  void toggleReduceMotion() {
    final next = !state.reduceMotion;
    state = state.copyWith(reduceMotion: next);
    _save((p) => p.setBool(_kReduceMotion, next));
  }

  void toggleAutoUpdateOnLaunch() {
    final next = !state.autoUpdateOnLaunch;
    state = state.copyWith(autoUpdateOnLaunch: next);
    _save((p) => p.setBool(_kAutoUpdateOnLaunch, next));
  }

  void setDesktopNotifications(bool value) {
    state = state.copyWith(desktopNotifications: value);
    _save((prefs) => prefs.setBool(_kDesktopNotifications, value));
  }

  void setMinimizeToTray(bool value) {
    state = state.copyWith(minimizeToTray: value);
    _save((prefs) => prefs.setBool(_kMinimizeToTray, value));
  }

  Map<String, int> _readKeybindOverrides(String? encoded) {
    if (encoded == null) return state.keybindOverrides;
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is Map) {
        return <String, int>{
          for (final entry in decoded.entries)
            if (entry.key is String && entry.value is int)
              entry.key as String: entry.value as int,
        };
      }
    } on Object {
      // Corrupt local settings should not prevent startup.
    }
    return state.keybindOverrides;
  }

  void setKeybindOverride(String id, int keyId) {
    final next = Map<String, int>.from(state.keybindOverrides)..[id] = keyId;
    state = state.copyWith(keybindOverrides: next);
    _save((p) => p.setString(_kKeybinds, jsonEncode(next)));
  }
}
