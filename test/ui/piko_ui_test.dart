import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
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

  testWidgets('PikoTooltip displays label and shortcut keycaps on hover',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        const PikoTooltip(
          label: 'Mute microphone',
          shortcuts: <String>['⌘', '⇧', 'M'],
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(Icons.mic_rounded),
          ),
        ),
      ),
    );

    expect(find.text('Mute microphone'), findsNothing);

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);

    await gesture.moveTo(tester.getCenter(find.byIcon(Icons.mic_rounded)));
    await tester.pumpAndSettle();

    expect(find.text('Mute microphone'), findsOneWidget);
    expect(find.byType(PikoKeycap), findsNWidgets(3));
    expect(find.text('⌘'), findsOneWidget);
    expect(find.text('⇧'), findsOneWidget);
    expect(find.text('M'), findsOneWidget);

    await gesture.moveTo(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Mute microphone'), findsNothing);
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

    await tester.tap(find.byType(PikoSwitch));
    await tester.pumpAndSettle();
    expect(switchValue, isTrue);
  });
}
