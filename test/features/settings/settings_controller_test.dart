import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/platform/window_bridge.dart';
import 'package:piko/features/settings/settings_controller.dart';
import 'package:piko/features/settings/custom_theme.dart';
import 'package:piko/ui/piko_emoji_input.dart';
import 'package:piko/ui/tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('decorative autoplay is opt-in and persists across launches', () async {
    final container = ProviderContainer.test();
    final controller = container.read(settingsControllerProvider.notifier);
    await pumpEventQueue();
    expect(container.read(settingsControllerProvider).cosmeticsConfig.autoplayDecorations,isFalse);
    controller.setAutoplayDecorations(true);
    await pumpEventQueue();
    final next = ProviderContainer.test();
    next.read(settingsControllerProvider);
    await pumpEventQueue();
    expect(next.read(settingsControllerProvider).cosmeticsConfig.autoplayDecorations,isTrue);
  });

  test('applies, saves and reloads the desktop titlebar preference', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const channel = MethodChannel(WindowBridge.channelName);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final requestedModes = <bool>[];
    Completer<bool>? pending;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'setNativeTitleBar');
      requestedModes.add(call.arguments as bool);
      return pending == null ? true : await pending.future;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final container = ProviderContainer.test();
    final controller = container.read(settingsControllerProvider.notifier);
    await pumpEventQueue();
    expect(container.read(settingsControllerProvider).useNativeTitleBar, isFalse);
    expect(requestedModes, [false]);

    pending = Completer<bool>();
    final enabling = controller.setNativeTitleBar(true);
    expect(container.read(settingsControllerProvider).changingTitleBar, isTrue);
    expect(await controller.setNativeTitleBar(false), isFalse);
    pending.complete(true);
    expect(await enabling, isTrue);
    expect(container.read(settingsControllerProvider).useNativeTitleBar, isTrue);

    pending = Completer<bool>()..complete(false);
    expect(await controller.setNativeTitleBar(false), isFalse);
    expect(container.read(settingsControllerProvider).useNativeTitleBar, isTrue);
    expect(container.read(settingsControllerProvider).changingTitleBar, isFalse);

    pending = null;
    final reopened = ProviderContainer.test();
    final reopenedController = reopened.read(
      settingsControllerProvider.notifier,
    );
    await pumpEventQueue();
    expect(reopened.read(settingsControllerProvider).useNativeTitleBar, isTrue);
    expect(await reopenedController.setNativeTitleBar(false), isTrue);
    expect(requestedModes, [false, true, false, true, false]);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('piko.settings.useNativeTitleBar'), isFalse);
  });

  test('SettingsController manages theme, chat, favorites, folders, audio, and advanced flags', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final ctrl = container.read(settingsControllerProvider.notifier);

    // Defaults
    var state = container.read(settingsControllerProvider);
    expect(state.themePreset, PikoThemePreset.oled);
    expect(state.primaryColorHex, '#A855FF');
    expect(state.compactMode, isFalse);
    expect(state.showTypingIndicators, isTrue);
    expect(state.showMessageEmbeds, isTrue);
    expect(state.sendOnEnter, isTrue);
    expect(state.micMuted, isFalse);
    expect(state.deafened, isFalse);
    expect(state.presenceStatus, 'online');
    expect(state.favoriteChannelIds, isEmpty);
    expect(state.hideMutedChannelsServerIds, isEmpty);
    expect(state.openFolderIds, isEmpty);
    expect(state.useHetznerProxy, isTrue);
    expect(state.useBinaryRealtime, isFalse);
    expect(state.developerMode, isFalse);

    // Theme preset & cycle
    ctrl.setThemePreset(PikoThemePreset.obsidian);
    expect(
      container.read(settingsControllerProvider).themePreset,
      PikoThemePreset.obsidian,
    );
    ctrl.cycleTheme();
    expect(
      container.read(settingsControllerProvider).themePreset,
      PikoThemePreset.light,
    );
    ctrl.cycleTheme();
    expect(
      container.read(settingsControllerProvider).themePreset,
      PikoThemePreset.oled,
    );

    // Toggles
    ctrl.toggleCompactMode();
    ctrl.toggleSendOnEnter();
    ctrl.toggleTypingIndicators();
    ctrl.toggleShowMessageEmbeds();
    ctrl.toggleHetznerProxy();
    ctrl.toggleBinaryRealtime();
    ctrl.toggleDeveloperMode();
    state = container.read(settingsControllerProvider);
    expect(state.compactMode, isTrue);
    expect(state.sendOnEnter, isFalse);
    expect(state.showTypingIndicators, isFalse);
    expect(state.showMessageEmbeds, isFalse);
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

    // Favorites, hide muted, and folder state toggles
    ctrl.toggleFavoriteChannel('c1');
    expect(
      container.read(settingsControllerProvider).favoriteChannelIds,
      <String>{'c1'},
    );
    ctrl.toggleFavoriteChannel('c1');
    expect(
      container.read(settingsControllerProvider).favoriteChannelIds,
      isEmpty,
    );

    ctrl.toggleHideMutedChannels('s1');
    expect(
      container.read(settingsControllerProvider).hideMutedChannelsServerIds,
      <String>{'s1'},
    );
    ctrl.toggleHideMutedChannels('s1');
    expect(
      container.read(settingsControllerProvider).hideMutedChannelsServerIds,
      isEmpty,
    );

    ctrl.toggleFolderOpen('f1');
    expect(container.read(settingsControllerProvider).openFolderIds, <String>{
      'f1',
    });
    ctrl.toggleFolderOpen('f1');
    expect(container.read(settingsControllerProvider).openFolderIds, isEmpty);
  });

  test('trusted link domains persist normalized exact hosts', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final controller = container.read(settingsControllerProvider.notifier);
    await Future<void>.delayed(const Duration(milliseconds: 10));

    controller.trustLinkDomain('Example.COM');
    controller.trustLinkDomain('example.com');
    expect(
      container.read(settingsControllerProvider).trustedLinkDomains,
      <String>{'example.com'},
    );

    await Future<void>.delayed(const Duration(milliseconds: 10));
    final restored = ProviderContainer();
    addTearDown(restored.dispose);
    restored.read(settingsControllerProvider);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(
      restored.read(settingsControllerProvider).trustedLinkDomains,
      <String>{'example.com'},
    );

    restored
        .read(settingsControllerProvider.notifier)
        .untrustLinkDomain('example.com');
    expect(
      restored.read(settingsControllerProvider).trustedLinkDomains,
      isEmpty,
    );
  });

  test(
    'SettingsController persists settings across container rebuilds',
    () async {
      final c1 = ProviderContainer();
      final ctrl1 = c1.read(settingsControllerProvider.notifier);
      ctrl1.setThemePreset(PikoThemePreset.obsidian);
      ctrl1.toggleFavoriteChannel('ch-1');
      ctrl1.toggleCompactMode();
      ctrl1.toggleShowMessageEmbeds();
      ctrl1.setFontFamily('Lato');
      ctrl1.setEmojiSet(PikoEmojiSet.system);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      c1.dispose();

      final c2 = ProviderContainer();
      addTearDown(c2.dispose);
      c2.read(settingsControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final restored = c2.read(settingsControllerProvider);
      expect(restored.themePreset, PikoThemePreset.obsidian);
      expect(restored.favoriteChannelIds, <String>{'ch-1'});
      expect(restored.compactMode, isTrue);
      expect(restored.showMessageEmbeds, isFalse);
      expect(restored.fontFamily, 'Lato');
      expect(restored.emojiSet, PikoEmojiSet.system);
    },
  );

  test('SettingsController persists and activates custom themes', () async {
    final first = ProviderContainer();
    final controller = first.read(settingsControllerProvider.notifier);
    const theme = PikoCustomTheme(
      id: 'my-theme',
      name: 'Evening',
      basePreset: PikoThemePreset.obsidian,
      colors: <String, String>{'chatBg': '#141520'},
    );
    controller.saveCustomTheme(theme);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    first.dispose();

    final restored = ProviderContainer();
    addTearDown(restored.dispose);
    restored.read(settingsControllerProvider);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(
      restored.read(settingsControllerProvider).customThemes,
      hasLength(1),
    );
    expect(
      restored.read(settingsControllerProvider).activeCustomThemeId,
      theme.id,
    );
    expect(
      restored.read(settingsControllerProvider).customThemes.single.colors,
      theme.colors,
    );

    restored
        .read(settingsControllerProvider.notifier)
        .setThemePreset(PikoThemePreset.light);
    expect(
      restored.read(settingsControllerProvider).activeCustomThemeId,
      isEmpty,
    );
  });

  test('theme data reset removes custom themes and restores defaults', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final controller = container.read(settingsControllerProvider.notifier);
    controller.saveCustomTheme(
      const PikoCustomTheme(
        id: 'reset-me',
        name: 'Temporary',
        basePreset: PikoThemePreset.light,
        colors: <String, String>{'chatBg': '#222222'},
      ),
    );
    controller.setPrimaryColor('#123456');
    controller.toggleHighContrast();

    controller.resetThemeData();
    final restored = container.read(settingsControllerProvider);
    expect(restored.customThemes, isEmpty);
    expect(restored.activeCustomThemeId, isEmpty);
    expect(restored.themePreset, PikoThemePreset.oled);
    expect(restored.primaryColorHex, PikoColors.defaultAccentHex);
    expect(restored.fontFamily, 'Default');
    expect(restored.emojiSet, PikoEmojiSet.fluent);
    expect(restored.highContrast, isFalse);
  });

  test(
    'SettingsController manages and persists decorative and motion flags',
    () async {
      final c1 = ProviderContainer();
      final ctrl = c1.read(settingsControllerProvider.notifier);

      var state = c1.read(settingsControllerProvider);
      expect(state.disableAllDecorations, isFalse);
      expect(state.showNameplates, isTrue);
      expect(state.showProfileEffects, isTrue);
      expect(state.showAvatarDecorations, isTrue);
      expect(state.showCustomNameStyles, isTrue);
      expect(state.showNameTextEffects, isTrue);
      expect(state.reduceMotion, isFalse);
      expect(state.cosmeticsConfig.effectiveNameTextEffects, isTrue);

      ctrl.toggleDisableAllDecorations();
      state = c1.read(settingsControllerProvider);
      expect(state.cosmeticsConfig.effectiveNameplates, isFalse);
      expect(state.cosmeticsConfig.effectiveProfileEffects, isFalse);
      expect(state.cosmeticsConfig.effectiveAvatarDecorations, isFalse);
      expect(state.cosmeticsConfig.effectiveCustomNameStyles, isFalse);
      expect(state.cosmeticsConfig.effectiveNameTextEffects, isFalse);

      ctrl.toggleDisableAllDecorations();
      ctrl.toggleShowNameplates();
      ctrl.toggleShowProfileEffects();
      ctrl.toggleShowAvatarDecorations();
      ctrl.toggleShowNameTextEffects();
      ctrl.toggleReduceMotion();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      c1.dispose();

      final c2 = ProviderContainer();
      addTearDown(c2.dispose);
      c2.read(settingsControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final restored = c2.read(settingsControllerProvider);
      expect(restored.showNameplates, isFalse);
      expect(restored.showProfileEffects, isFalse);
      expect(restored.showAvatarDecorations, isFalse);
      expect(restored.showNameTextEffects, isFalse);
      expect(restored.reduceMotion, isTrue);
      expect(restored.cosmeticsConfig.effectiveNameTextEffects, isFalse);
    },
  );
  test('zoom and chat font size are bounded and persist', () async {
    final first = ProviderContainer();
    final controller = first.read(settingsControllerProvider.notifier);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    controller.setAppZoom(250);
    controller.setChatFontSize(8);
    controller.setMessageGroupSpacing(50);
    expect(first.read(settingsControllerProvider).messageGroupSpacing, 24);
    expect(first.read(settingsControllerProvider).appZoom, 200);
    expect(first.read(settingsControllerProvider).chatFontSize, 12);
    controller.setAppZoom(120);
    controller.setChatFontSize(18);
    controller.setMessageGroupSpacing(16);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    first.dispose();
    final second = ProviderContainer();
    addTearDown(second.dispose);
    second.read(settingsControllerProvider);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(second.read(settingsControllerProvider).appZoom, 120);
    expect(second.read(settingsControllerProvider).chatFontSize, 18);
    expect(second.read(settingsControllerProvider).messageGroupSpacing, 16);
  });

  test('quick reactions support five unique saved emojis', () async {
    final first = ProviderContainer();
    final controller = first.read(settingsControllerProvider.notifier);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    controller.setQuickReactionEmojis(['🔥', '🎉', '🔥', '✅', '👀', '✨', '🚀']);
    expect(first.read(settingsControllerProvider).quickReactionEmojis, [
      '🔥',
      '🎉',
      '✅',
      '👀',
      '✨',
    ]);

    await Future<void>.delayed(const Duration(milliseconds: 50));
    first.dispose();
    final second = ProviderContainer();
    addTearDown(second.dispose);
    second.read(settingsControllerProvider);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(second.read(settingsControllerProvider).quickReactionEmojis, [
      '🔥',
      '🎉',
      '✅',
      '👀',
      '✨',
    ]);
  });
}
