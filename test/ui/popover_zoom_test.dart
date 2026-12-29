import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/features/workspace/widgets/mention_popovers.dart';
import 'package:piko/ui/piko_ui.dart';

Widget zoomApp(double zoom, Widget child) => MaterialApp(
  theme: PikoTheme.forPreset(PikoThemePreset.oled),
  builder: (context, navigator) => LayoutBuilder(
    builder: (context, constraints) {
      final size = Size(
        constraints.maxWidth / zoom,
        constraints.maxHeight / zoom,
      );
      return Transform.scale(
        scale: zoom,
        alignment: Alignment.topLeft,
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: size.width,
          maxWidth: size.width,
          minHeight: size.height,
          maxHeight: size.height,
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(size: size),
            child: navigator!,
          ),
        ),
      );
    },
  ),
  home: Scaffold(body: child),
);

void main() {
  for (final zoom in [0.75, 1.5]) {
    testWidgets('context menu tracks global pointer at $zoom zoom', (
      tester,
    ) async {
      var selected = false;
      await tester.pumpWidget(
        zoomApp(
          zoom,
          Stack(
            children: [
              Positioned(
                left: 120,
                top: 100,
                child: Builder(
                  builder: (context) => GestureDetector(
                    onSecondaryTapDown: (details) => showPikoPopoverMenu(
                      context: context,
                      position: details.globalPosition,
                      entries: [
                        PikoMenuEntry(
                          label: 'Run action',
                          onTap: () => selected = true,
                        ),
                      ],
                    ),
                    child: const SizedBox(
                      width: 100,
                      height: 40,
                      child: Text('Anchor'),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      final tap = tester.getCenter(find.text('Anchor'));
      await tester.tapAt(tap, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      final menu = tester.getTopLeft(find.byType(PikoPopoverSurface));
      expect(menu.dx, closeTo(tap.dx, 1));
      expect(menu.dy, closeTo(tap.dy, 1));
      await tester.tap(find.text('Run action'));
      await tester.pumpAndSettle();
      expect(selected, isTrue);
    });
    testWidgets('dropdown aligns and works at $zoom zoom', (tester) async {
      var selected = 'Alpha';
      await tester.pumpWidget(
        zoomApp(
          zoom,
          Stack(
            children: [
              Positioned(
                left: 120,
                top: 100,
                child: StatefulBuilder(
                  builder: (context, setState) => PikoDropdown<String>(
                    value: selected,
                    items: const ['Alpha', 'Beta'],
                    labelBuilder: (v) => v,
                    onChanged: (v) => setState(() => selected = v),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      final buttonRect = tester.getRect(find.byType(PikoDropdown<String>));
      await tester.tap(find.text('Alpha'));
      await tester.pumpAndSettle();
      final menu = tester.getTopLeft(find.byType(PikoPopoverSurface));
      expect(menu.dx, closeTo(buttonRect.left, 1));
      expect(menu.dy, closeTo(buttonRect.bottom + 6 * zoom, 1));
      await tester.tap(find.text('Beta'));
      await tester.pumpAndSettle();
      expect(selected, 'Beta');
    });
    testWidgets(
      'channel info uses the zoomed overlay coordinate space at $zoom',
      (tester) async {
        await tester.pumpWidget(
          zoomApp(
            zoom,
            Stack(
              children: [
                Positioned(
                  left: 120,
                  top: 100,
                  child: Builder(
                    builder: (context) => GestureDetector(
                      onTapDown: (details) => showChannelInfoPopover(
                        context: context,
                        channel: const YapinChannel(
                          id: 'c',
                          kind: 'text',
                          name: 'general',
                        ),
                        isRules: false,
                        anchor: details.globalPosition,
                        onJumpToChannel: () {},
                      ),
                      child: const SizedBox(
                        width: 100,
                        height: 40,
                        child: Text('Channel anchor'),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        final tap = tester.getCenter(find.text('Channel anchor'));
        await tester.tapAt(tap);
        await tester.pumpAndSettle();
        final menu = tester.getTopLeft(find.byType(PikoPopoverSurface));
        expect(menu.dx, closeTo(tap.dx, 1));
        expect(menu.dy, closeTo(tap.dy, 1));
      },
    );
  }
  testWidgets('menu stays inside a small zoomed viewport and can scroll', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var chosen = false;
    await tester.pumpWidget(
      zoomApp(
        1.5,
        Stack(
          children: [
            Positioned(
              right: 15,
              bottom: 20,
              child: Builder(
                builder: (context) => GestureDetector(
                  onSecondaryTapDown: (details) => showPikoPopoverMenu(
                    context: context,
                    position: details.globalPosition,
                    entries: List.generate(
                      12,
                      (index) => PikoMenuEntry(
                        label: 'Item $index',
                        onTap: () => chosen = index == 11,
                      ),
                    ),
                  ),
                  child: const SizedBox(
                    width: 50,
                    height: 30,
                    child: Text('Menu'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.text('Menu'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byType(PikoPopoverSurface));
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(420));
    expect(rect.bottom, lessThanOrEqualTo(320));
    await tester.drag(find.byType(PikoPopoverSurface), const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Item 11'));
    await tester.pumpAndSettle();
    expect(chosen, isTrue);
  });
}
