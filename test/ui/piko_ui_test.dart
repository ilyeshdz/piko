import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/ui/piko_ui.dart';

Widget _wrap(Widget child, {PikoThemePreset preset = PikoThemePreset.oled}) {
  return MaterialApp(
    theme: PikoTheme.forPreset(preset),
    home: Scaffold(
      body: Center(child: child),
    ),
  );
}

void main() {
  testWidgets('PikoButton handles variants, loading, and disabled states',
      (tester) async {
    var tapped = 0;

    await tester.pumpWidget(
      _wrap(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            PikoButton(
              label: 'Primary',
              onPressed: () => tapped++,
            ),
            const PikoButton(
              label: 'Secondary',
              variant: PikoButtonVariant.secondary,
            ),
            const PikoButton(
              label: 'Loading',
              loading: true,
              onPressed: null,
            ),
          ],
        ),
      ),
    );

    await tester.tap(find.text('Primary'));
    expect(tapped, 1);

    await tester.tap(find.text('Secondary'));
    expect(tapped, 1);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('PikoTooltip renders compact bounded bubble on hover for all directions and dismisses',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);

    for (final direction in PikoTooltipDirection.values) {
      await tester.pumpWidget(
        _wrap(
          PikoTooltip(
            label: 'Mute microphone',
            shortcuts: const <String>['⌘', '⇧', 'M'],
            direction: direction,
            child: const SizedBox(
              width: 40,
              height: 40,
              child: Icon(Icons.mic_rounded),
            ),
          ),
        ),
      );

      expect(find.text('Mute microphone'), findsNothing);
      await gesture.moveTo(tester.getCenter(find.byIcon(Icons.mic_rounded)));
      await tester.pumpAndSettle();

      final labelFinder = find.text('Mute microphone');
      expect(labelFinder, findsOneWidget);
      expect(find.byType(PikoKeycap), findsNWidgets(3));

      // Ensure the tooltip bubble itself stays compact (never fullscreen).
      final containerFinder = find.ancestor(
        of: labelFinder,
        matching: find.byType(Container),
      ).first;
      final size = tester.getSize(containerFinder);
      expect(size.width, lessThan(280));
      expect(size.height, lessThan(90));

      final rect = tester.getRect(containerFinder);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(900));
      expect(rect.bottom, lessThanOrEqualTo(600));

      await gesture.moveTo(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('Mute microphone'), findsNothing);
    }

    // Dismisses immediately on pointer down
    await tester.pumpWidget(
      _wrap(
        const PikoTooltip(
          label: 'Pinned messages',
          direction: PikoTooltipDirection.bottom,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(Icons.push_pin_outlined),
          ),
        ),
      ),
    );
    await gesture.moveTo(tester.getCenter(find.byIcon(Icons.push_pin_outlined)));
    await tester.pumpAndSettle();
    expect(find.text('Pinned messages'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.push_pin_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Pinned messages'), findsNothing);
  });

  testWidgets('PikoTooltip clamps inside viewport when target sits near top-right edge',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: PikoTheme.forPreset(PikoThemePreset.oled),
        home: const Scaffold(
          body: Align(
            alignment: Alignment.topRight,
            child: PikoTooltip(
              label: 'Pinned messages',
              direction: PikoTooltipDirection.top,
              child: SizedBox(
                width: 32,
                height: 32,
                child: Icon(Icons.push_pin_outlined),
              ),
            ),
          ),
        ),
      ),
    );

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);

    await gesture.moveTo(tester.getCenter(find.byIcon(Icons.push_pin_outlined)));
    await tester.pumpAndSettle();

    final rect = tester.getRect(find.text('Pinned messages'));
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(600));
  });

  testWidgets('Badges, PikoSwitch, and PikoAvatar render expected content',
      (tester) async {
    var switchValue = false;

    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const PikoBotBadge(),
              const PikoRolePill(name: 'Staff', color: Color(0xFF10B981)),
              const PikoUnreadBadge(count: 142),
              const PikoUnreadBadge(count: 7),
              const PikoNewBadge(),
              const PikoAvatar(
                initials: 'PK',
                presenceStatus: 'online',
                showRing: true,
              ),
              PikoSwitch(
                value: switchValue,
                onChanged: (v) => setState(() => switchValue = v),
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('BOT'), findsOneWidget);
    expect(find.text('Staff'), findsOneWidget);
    expect(find.text('99+'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('NEW'), findsOneWidget);
    expect(find.text('PK'), findsOneWidget);

    final singleBadgeSize = tester.getSize(find.byType(PikoUnreadBadge).last);
    expect(singleBadgeSize.width, 18);
    expect(singleBadgeSize.height, 18);
    final multiBadgeSize = tester.getSize(find.byType(PikoUnreadBadge).first);
    expect(multiBadgeSize.height, 18);
    expect(multiBadgeSize.width, greaterThan(18));

    await tester.tap(find.byType(PikoSwitch));
    await tester.pumpAndSettle();
    expect(switchValue, isTrue);
  });

  test('PikoChannelIcon maps distinct icons for each channel type', () {
    expect(
      PikoChannelIcon.iconFor(const YapinChannel(id: '1', kind: 'text', name: 'rules')),
      Icons.gavel_rounded,
    );
    expect(
      PikoChannelIcon.iconFor(const YapinChannel(id: '2', kind: 'voice', name: 'stage', stage: true)),
      Icons.podcasts_rounded,
    );
    expect(
      PikoChannelIcon.iconFor(const YapinChannel(id: '3', kind: 'voice', name: 'lounge')),
      Icons.volume_up_rounded,
    );
    expect(
      PikoChannelIcon.iconFor(const YapinChannel(id: '4', kind: 'forum', name: 'help')),
      Icons.forum_outlined,
    );
    expect(
      PikoChannelIcon.iconFor(const YapinChannel(id: '5', kind: 'thread', name: 'bug')),
      Icons.subdirectory_arrow_right_rounded,
    );
    expect(
      PikoChannelIcon.iconFor(const YapinChannel(id: '6', kind: 'text', name: 'ticket-1', ticketBy: 'u1')),
      Icons.confirmation_number_outlined,
    );
    expect(
      PikoChannelIcon.iconFor(const YapinChannel(id: '7', kind: 'text', name: 'announcements')),
      Icons.campaign_rounded,
    );
    expect(
      PikoChannelIcon.iconFor(const YapinChannel(id: '8', kind: 'text', name: 'guide', readOnly: true)),
      Icons.menu_book_outlined,
    );
    expect(
      PikoChannelIcon.iconFor(const YapinChannel(id: '9', kind: 'text', name: 'staff', isPrivate: true)),
      Icons.lock_outline_rounded,
    );
    expect(
      PikoChannelIcon.iconFor(const YapinChannel(id: '10', kind: 'text', name: 'general')),
      Icons.tag_rounded,
    );
  });
}
