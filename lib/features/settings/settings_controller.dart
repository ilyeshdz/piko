import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ui/tokens.dart';

class PikoSettingsState {
  const PikoSettingsState({
    this.themePreset = PikoThemePreset.oled,
    this.compactMode = false,
    this.showTypingIndicators = true,
    this.sendOnEnter = true,
    this.micMuted = false,
    this.deafened = false,
    this.presenceStatus = 'online',
    this.favoriteChannelIds = const <String>{},
    this.useHetznerProxy = true,
    this.useBinaryRealtime = false,
    this.developerMode = false,
  });

  final PikoThemePreset themePreset;
  final bool compactMode;
  final bool showTypingIndicators;
  final bool sendOnEnter;
  final bool micMuted;
  final bool deafened;
  final String presenceStatus;
  final Set<String> favoriteChannelIds;
  final bool useHetznerProxy;
  final bool useBinaryRealtime;
  final bool developerMode;

  PikoSettingsState copyWith({
    PikoThemePreset? themePreset,
    bool? compactMode,
    bool? showTypingIndicators,
    bool? sendOnEnter,
    bool? micMuted,
    bool? deafened,
    String? presenceStatus,
    Set<String>? favoriteChannelIds,
    bool? useHetznerProxy,
    bool? useBinaryRealtime,
    bool? developerMode,
  }) {
    return PikoSettingsState(
      themePreset: themePreset ?? this.themePreset,
      compactMode: compactMode ?? this.compactMode,
      showTypingIndicators: showTypingIndicators ?? this.showTypingIndicators,
      sendOnEnter: sendOnEnter ?? this.sendOnEnter,
      micMuted: micMuted ?? this.micMuted,
      deafened: deafened ?? this.deafened,
      presenceStatus: presenceStatus ?? this.presenceStatus,
      favoriteChannelIds: favoriteChannelIds ?? this.favoriteChannelIds,
      useHetznerProxy: useHetznerProxy ?? this.useHetznerProxy,
      useBinaryRealtime: useBinaryRealtime ?? this.useBinaryRealtime,
      developerMode: developerMode ?? this.developerMode,
    );
  }
}

final settingsControllerProvider =
    NotifierProvider<SettingsController, PikoSettingsState>(
  SettingsController.new,
);

class SettingsController extends Notifier<PikoSettingsState> {
  @override
  PikoSettingsState build() => const PikoSettingsState();

  void setThemePreset(PikoThemePreset preset) {
    state = state.copyWith(themePreset: preset);
  }

  void cycleTheme() {
    const order = PikoThemePreset.values;
    final nextIdx = (order.indexOf(state.themePreset) + 1) % order.length;
    state = state.copyWith(themePreset: order[nextIdx]);
  }

  void toggleCompactMode() {
    state = state.copyWith(compactMode: !state.compactMode);
  }

  void toggleTypingIndicators() {
    state = state.copyWith(showTypingIndicators: !state.showTypingIndicators);
  }

  void toggleSendOnEnter() {
    state = state.copyWith(sendOnEnter: !state.sendOnEnter);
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
  }

  void toggleHetznerProxy() {
    state = state.copyWith(useHetznerProxy: !state.useHetznerProxy);
  }

  void toggleBinaryRealtime() {
    state = state.copyWith(useBinaryRealtime: !state.useBinaryRealtime);
  }

  void toggleDeveloperMode() {
    state = state.copyWith(developerMode: !state.developerMode);
  }
}
