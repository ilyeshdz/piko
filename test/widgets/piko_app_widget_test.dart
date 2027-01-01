import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:piko/core/keyboard/shortcut_labels.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:piko/app/app.dart';
import 'package:piko/core/auth/session_storage.dart';
import 'package:piko/core/cache/piko_cache_store.dart';
import 'package:piko/core/models/profile.dart';
import 'package:piko/core/platform/window_bridge.dart';
import 'package:piko/core/repositories/workspace_repository.dart';
import 'package:piko/features/auth/auth_controller.dart';
import 'package:piko/features/settings/settings_controller.dart';
import 'package:piko/features/workspace/widgets/profile_popover.dart';
import 'package:piko/features/workspace/widgets/quick_switcher_dialog.dart';
import 'package:piko/features/workspace/widgets/server_rail.dart';
import 'package:piko/features/workspace/workspace_controller.dart';
import 'package:piko/ui/piko_ui.dart';

class _FailingProfileDemoRepo extends DemoWorkspaceRepository {
  _FailingProfileDemoRepo() : super(simulateReplies: false);

  bool failNextUpdate = false;

  @override
  Future<List<YapinCommunityCosmetic>> fetchCommunityCosmetics(
    YapinCosmeticKind kind,
  ) async => kind == YapinCosmeticKind.nameplate
      ? const [
          YapinCommunityCosmetic(
            name: 'White Palace',
            value: 'c:artist/r2-palace.gif',
          ),
        ]
      : const [];

  @override
  Future<YapinProfile> updateProfile({
    String? displayName,
    String? pronouns,
    String? bio,
    String? customStatus,
    String? accentColor,
    String? accentColor2,
    String? avatarPath,
    String? bannerPath,
    String? profileEffect,
    String? avatarDeco,
    YapinNameStyle? nameStyle,
    String? nameBanner,
  }) async {
    if (failNextUpdate) {
      failNextUpdate = false;
      throw Exception('permission denied for table profiles');
    }
    return super.updateProfile(
      displayName: displayName,
      pronouns: pronouns,
      bio: bio,
      customStatus: customStatus,
      accentColor: accentColor,
      accentColor2: accentColor2,
      avatarPath: avatarPath,
      bannerPath: bannerPath,
      profileEffect: profileEffect,
      avatarDeco: avatarDeco,
      nameStyle: nameStyle,
      nameBanner: nameBanner,
    );
  }
}

void main() {
  testWidgets(
    'Full Piko desktop flow: titlebar -> tooltips -> shortcuts -> settings -> sign out',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      const windowChannel = MethodChannel(WindowBridge.channelName);
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(windowChannel, (call) async {
        if (call.method == 'setNativeTitleBar') return true;
        throw MissingPluginException();
      });
      addTearDown(() => messenger.setMockMethodCallHandler(windowChannel, null));
      await tester.binding.setSurfaceSize(const Size(1280, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues(<String, Object>{
        'piko.alpha_notice.dismissed.v1': true,
      });

      final demoRepo = _FailingProfileDemoRepo();
      final container = ProviderContainer(
        overrides: [
          sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
          pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
          workspaceRepositoryProvider.overrideWith((ref) {
            final auth = ref.watch(authControllerProvider);
            if (auth.status == AuthStatus.demo) {
              return demoRepo;
            }
            return null;
          }),
        ],
      );
      addTearDown(() {
        container.dispose();
        demoRepo.dispose();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const PikoApp()),
      );
      await tester.pumpAndSettle();

      // Zoom shortcuts work before login and reset to the default size.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.equal);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      expect(container.read(settingsControllerProvider).appZoom, 110);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.minus);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      expect(container.read(settingsControllerProvider).appZoom, 100);

      // Login screen + integrated titlebar
      expect(find.text('Piko'), findsWidgets);
      expect(find.text("Sign in to Yapin'"), findsNWidgets(2));
      expect(find.text('Explore demo workspace'), findsNothing);

      // Enter demo workspace through the controller; login no longer offers it.
      container.read(authControllerProvider.notifier).enterDemoMode();
      await tester.pumpAndSettle();

      expect(find.text('Piko HQ'), findsWidgets);
      expect(find.text('DEMO'), findsOneWidget);
      expect(find.text('welcome'), findsWidgets);
      expect(find.text('BOT'), findsWidgets);
      expect(find.text('Kari'), findsWidgets);
      // Favorites icon stays hidden until at least one channel is starred.
      expect(
        find.descendant(
          of: find.byType(ServerRail),
          matching: find.byIcon(LucideIcons.star),
        ),
        findsNothing,
      );
      // Quick switcher button is hidden from UI (opened via Cmd+K).
      expect(find.bySemanticsLabel('Quick switcher'), findsNothing);
      // Header update icon stays hidden when no update is available.
      expect(find.byIcon(LucideIcons.download), findsNothing);
      // PLUS badge never appears inline inside chat messages.
      expect(find.byType(PikoPlusBadge), findsNothing);
      // Invite icon on channel rows is removed.
      expect(find.byIcon(LucideIcons.userPlus), findsNothing);

      // Hover footer & header buttons -> compact non-fullscreen tooltips
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);

      await mouse.moveTo(
        tester.getCenter(find.bySemanticsLabel('Mute microphone')),
      );
      await tester.pumpAndSettle();
      final micTooltip = find.text('Mute microphone');
      expect(micTooltip, findsOneWidget);
      expect(find.text(PikoShortcutLabels.primary), findsOneWidget);
      expect(find.text('⇧'), findsOneWidget);
      expect(find.text('M'), findsOneWidget);
      final micCardSize = tester.getSize(
        find.ancestor(of: micTooltip, matching: find.byType(Container)).first,
      );
      expect(micCardSize.width, lessThan(260));
      expect(micCardSize.height, lessThan(80));

      await mouse.moveTo(
        tester.getCenter(find.bySemanticsLabel('Pinned messages')),
      );
      await tester.pumpAndSettle();
      final pinsTooltip = find.text('Pinned messages');
      expect(pinsTooltip, findsOneWidget);
      final pinsCardSize = tester.getSize(
        find.ancestor(of: pinsTooltip, matching: find.byType(Container)).first,
      );
      expect(pinsCardSize.width, lessThan(260));
      expect(pinsCardSize.height, lessThan(80));
      await mouse.moveTo(const Offset(500, 400));
      await tester.pumpAndSettle();

      // Global keyboard shortcut: Cmd+K opens & toggles Quick Switcher
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      expect(find.byType(QuickSwitcherDialog), findsOneWidget);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      expect(find.byType(QuickSwitcherDialog), findsNothing);

      // Global keyboard shortcut: Cmd+Shift+M mutes mic, Cmd+Shift+D deafens audio
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      expect(container.read(settingsControllerProvider).micMuted, isTrue);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      expect(container.read(settingsControllerProvider).deafened, isTrue);

      // Global keyboard shortcut: Cmd+F focuses Search messages
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      final searchField = find.widgetWithText(TextField, 'Search messages');
      expect(tester.widget<TextField>(searchField).focusNode?.hasFocus, isTrue);

      // Global keyboard shortcut: Cmd+, opens Settings modal
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.comma);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      expect(find.text('Profile preview'), findsOneWidget);

      await tester.tap(find.text('Privacy').first);
      await tester.pumpAndSettle();
      expect(find.text('Profile visibility'), findsWidgets);
      expect(find.text('Hide me from leaderboards'), findsOneWidget);

      await tester.tap(find.text('Account').first);
      await tester.pumpAndSettle();
      expect(find.text('Quiet hours'), findsWidgets);
      expect(find.text('Friends can reach me'), findsOneWidget);
      expect(find.byType(PikoTimePicker), findsNWidgets(2));

      await tester.tap(find.text('Authorized Apps').first);
      await tester.pumpAndSettle();
      expect(find.text('Authorized apps'), findsWidgets);
      expect(
        find.text('No apps have access to your Yapin account.'),
        findsOneWidget,
      );

      // The settings tree is generated from the currently rendered sections.
      await tester.tap(find.text('Themes').first);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Base theme'), findsOneWidget);
      expect(find.bySemanticsLabel('Your themes'), findsOneWidget);
      expect(find.bySemanticsLabel('Colors and fonts'), findsOneWidget);
      expect(find.bySemanticsLabel('Share and back up'), findsOneWidget);
      final baseTop = tester.getTopLeft(find.text('Base theme').first).dy;
      final yourThemesTop = tester
          .getTopLeft(find.text('Your themes').first)
          .dy;
      final editorTop = tester
          .getTopLeft(find.text('Colors and fonts').first)
          .dy;
      final backupTop = tester
          .getTopLeft(find.text('Share and back up').first)
          .dy;
      expect(baseTop, lessThan(yourThemesTop));
      expect(yourThemesTop, lessThan(editorTop));
      expect(editorTop, lessThan(backupTop));
      await tester.tap(find.bySemanticsLabel('Colors and fonts'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit your profile'));
      await tester.pumpAndSettle();

      final nameplateRow = find.ancestor(
        of: find.text('Nameplate'),
        matching: find.byType(PikoSettingTile),
      );
      await tester.tap(
        find.descendant(of: nameplateRow, matching: find.text('Edit')),
      );
      await tester.pumpAndSettle();
      final picker = find
          .ancestor(
            of: find.widgetWithText(PikoButton, 'Apply'),
            matching: find.byType(PikoModalFrame),
          )
          .first;
      final applyRect = tester.getRect(
        find.widgetWithText(PikoButton, 'Apply'),
      );
      final cancelRect = tester.getRect(
        find.widgetWithText(PikoButton, 'Cancel'),
      );
      final closeRect = tester.getRect(
        find.descendant(
          of: picker,
          matching: find.byWidgetPredicate(
            (widget) => widget is PikoIconButton && widget.tooltip == 'Close',
          ),
        ),
      );
      expect(applyRect.right, closeTo(closeRect.right, 1));
      expect(cancelRect.right, closeTo(applyRect.left - 8, 1));
      final cosmeticSearch = find.descendant(
        of: find.widgetWithText(PikoInput, 'Search nameplate options'),
        matching: find.byType(TextField),
      );
      await tester.enterText(cosmeticSearch, 'white palace');
      await tester.pumpAndSettle();
      expect(find.text('White Palace'), findsOneWidget);
      expect(find.text('Sakura'), findsNothing);
      await tester.tap(find.text('White Palace'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('You have unsaved changes'), findsNothing);

      await tester.tap(
        find.descendant(of: nameplateRow, matching: find.text('Edit')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(cosmeticSearch, 'ocean');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ocean'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(find.text('You have unsaved changes'), findsOneWidget);

      // Failed profile save shows inline error banner and never shows Saved!
      demoRepo.failNextUpdate = true;
      final displayNameField = find.widgetWithText(TextField, 'Kari');
      await tester.enterText(displayNameField, 'Kari Draft');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save changes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('permission denied for table profiles'),
        findsOneWidget,
      );
      expect(find.text('Saved!'), findsNothing);

      // Update display name and succeed
      final failedDraftField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.controller?.text == 'Kari Draft',
      );
      await tester.enterText(failedDraftField, 'Kari Dev');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save changes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save changes'));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      // Themes have their own settings section, separate from Appearance.
      await tester.tap(find.text('Themes'));
      await tester.pumpAndSettle();
      expect(find.text('Your themes'), findsNWidgets(2));
      expect(find.text('Base theme'), findsNWidgets(2));
      expect(find.text('Colors and fonts'), findsNWidgets(2));
      expect(find.text('Typography'), findsOneWidget);
      expect(find.text('Surfaces'), findsOneWidget);
      expect(find.text('Theme name'), findsOneWidget);
      expect(find.text('Cancel'), findsNothing);
      await tester.tap(find.text('Obsidian'));
      await tester.pumpAndSettle();
      expect(
        container.read(settingsControllerProvider).themePreset.name,
        'obsidian',
      );
      await tester.tap(find.text('Appearance'));
      await tester.pumpAndSettle();
      expect(find.text('Your themes'), findsNothing);
      expect(find.text('Typography'), findsWidgets);
      expect(find.text('Emoji set'), findsWidgets);
      final nativeTitleBarSwitch = find.descendant(
        of: find.widgetWithText(PikoSettingTile, 'Use native titlebar'),
        matching: find.byType(PikoSwitch),
      );
      expect(find.byType(PikoWindowTitleBar), findsOneWidget);
      await tester.ensureVisible(nativeTitleBarSwitch);
      await tester.pumpAndSettle();
      await tester.tap(nativeTitleBarSwitch);
      await tester.pumpAndSettle();
      expect(find.byType(PikoWindowTitleBar), findsNothing);
      await tester.ensureVisible(nativeTitleBarSwitch);
      await tester.pumpAndSettle();
      await tester.tap(nativeTitleBarSwitch);
      await tester.pumpAndSettle();
      expect(find.byType(PikoWindowTitleBar), findsOneWidget);

      final fontDropdown = find.text('System default');
      await tester.ensureVisible(fontDropdown);
      await tester.pumpAndSettle();
      await tester.tap(fontDropdown);
      await tester.pumpAndSettle();
      final fontPopover = find.byType(PikoPopoverSurface);
      await tester.enterText(
        find.descendant(of: fontPopover, matching: find.byType(PikoInput)),
        'Lato',
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: fontPopover, matching: find.text('Lato')).last,
      );
      await tester.pumpAndSettle();
      expect(container.read(settingsControllerProvider).fontFamily, 'Lato');
      final emojiDropdown = find.text('Microsoft Fluent');
      await tester.ensureVisible(emojiDropdown);
      await tester.pumpAndSettle();
      await tester.tap(emojiDropdown);
      await tester.pumpAndSettle();
      final emojiPopover = find.byType(PikoPopoverSurface);
      await tester.enterText(
        find.descendant(of: emojiPopover, matching: find.byType(PikoInput)),
        'system',
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .descendant(of: emojiPopover, matching: find.text('System emoji'))
            .last,
      );
      await tester.pumpAndSettle();
      expect(
        container.read(settingsControllerProvider).emojiSet,
        PikoEmojiSet.system,
      );
      final updatesTab = find.text('Updates').first;
      await tester.ensureVisible(updatesTab);
      await tester.pumpAndSettle();
      await tester.tap(updatesTab);
      await tester.pumpAndSettle();
      expect(find.text('Custom themes'), findsNothing);

      // Toggle Settings closed with Cmd+,
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.comma);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      expect(find.text('Profile preview'), findsNothing);

      // Navigate to another server & Favorites
      await tester.tap(find.text('FB').first);
      await tester.pumpAndSettle();
      expect(find.text('desktop-ui'), findsWidgets);

      await tester.tap(find.text('PH').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('general').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark as read'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Add to favorites'));
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .descendant(
              of: find.byType(ServerRail),
              matching: find.byIcon(LucideIcons.star),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Favorites'), findsOneWidget);

      // Open SelfProfilePopover and sign out
      final footerBar = find
          .ancestor(
            of: find.bySemanticsLabel('User settings'),
            matching: find.byType(Row),
          )
          .first;
      await tester.tap(
        find.descendant(of: footerBar, matching: find.text('Kari Dev')).first,
      );
      await tester.pumpAndSettle();
      expect(find.byType(SelfProfilePopover), findsOneWidget);
      await tester.tap(find.text('Switch account / Sign out'));
      await tester.pumpAndSettle();
      expect(find.text("Sign in to Yapin'"), findsNWidgets(2));

      debugDefaultTargetPlatformOverride = null;
    },
  );
}
