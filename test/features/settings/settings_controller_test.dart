import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/features/settings/settings_controller.dart';
import 'package:piko/ui/tokens.dart';

void main() {
  test('SettingsController manages theme, chat, favorites, audio, and advanced flags',
      () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final ctrl = container.read(settingsControllerProvider.notifier);

    // Defaults
    var state = container.read(settingsControllerProvider);
    expect(state.themePreset, PikoThemePreset.oled);
    expect(state.compactMode, isFalse);
    expect(state.showTypingIndicators, isTrue);
    expect(state.sendOnEnter, isTrue);
    expect(state.micMuted, isFalse);
    expect(state.deafened, isFalse);
    expect(state.presenceStatus, 'online');
    expect(state.favoriteChannelIds, isEmpty);
    expect(state.useHetznerProxy, isTrue);
    expect(state.useBinaryRealtime, isFalse);
    expect(state.developerMode, isFalse);

    // Theme preset & cycle
    ctrl.setThemePreset(PikoThemePreset.obsidian);
    expect(container.read(settingsControllerProvider).themePreset, PikoThemePreset.obsidian);
    ctrl.cycleTheme();
    expect(container.read(settingsControllerProvider).themePreset, PikoThemePreset.light);
    ctrl.cycleTheme();
    expect(container.read(settingsControllerProvider).themePreset, PikoThemePreset.oled);

    // Toggles
    ctrl.toggleCompactMode();
    ctrl.toggleSendOnEnter();
    ctrl.toggleTypingIndicators();
    ctrl.toggleHetznerProxy();
    ctrl.toggleBinaryRealtime();
    ctrl.toggleDeveloperMode();
    state = container.read(settingsControllerProvider);
    expect(state.compactMode, isTrue);
    expect(state.sendOnEnter, isFalse);
    expect(state.showTypingIndicators, isFalse);
    expect(state.useHetznerProxy, isFalse);
    expect(state.useBinaryRealtime, isTrue);
    expect(state.developerMode, isTrue);

    // Audio coupling: deafening mutes mic; unmuting mic undeafens
    ctrl.toggleDeafened();
    state = container.read(settingsControllerProvider);
    expect(state.deafened, isTrue);
    expect(state.micMuted, isTrue);

    ctrl.toggleMicMuted();
    state = container.read(settingsControllerProvider);
    expect(state.micMuted, isFalse);
    expect(state.deafened, isFalse);

    // Presence
    ctrl.setPresenceStatus('dnd');
    expect(container.read(settingsControllerProvider).presenceStatus, 'dnd');

    // Favorites add & remove
    ctrl.toggleFavoriteChannel('c1');
    expect(container.read(settingsControllerProvider).favoriteChannelIds, <String>{'c1'});
    ctrl.toggleFavoriteChannel('c1');
    expect(container.read(settingsControllerProvider).favoriteChannelIds, isEmpty);
  });
}
