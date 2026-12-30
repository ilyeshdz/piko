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
      return OverflowBox(
        alignment: Alignment.topLeft,
        minWidth: size.width,
        maxWidth: size.width,
        minHeight: size.height,
        maxHeight: size.height,
        child: Transform.scale(
          scale: zoom,
          alignment: Alignment.topLeft,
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
  testWidgets('server tag preview opens to the right of its anchor', (
    tester,
  ) async {
    await tester.pumpWidget(
      zoomApp(
        1,
        Stack(
          children: [
            Positioned(
              left: 140,
              top: 180,
              child: Builder(
                builder: (context) => GestureDetector(
                  onTapDown: (details) => showServerInfoPopover(
                    context: context,
                    server: null,
                    fallbackTag: 'YPP',
                    anchor: details.globalPosition,
                    isJoined: false,
                    onlineCount: 0,
                    onOpenServer: null,
                    onJoinServer: null,
                  ),
                  child: const SizedBox(
                    width: 40,
                    height: 24,
                    child: Text('YPP'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final anchor = tester.getCenter(find.text('YPP'));
    await tester.tapAt(anchor);
    await tester.pumpAndSettle();

    final preview = tester.getRect(find.byType(PikoPopoverSurface));
    expect(preview.left, greaterThan(anchor.dx));
    expect(preview.top, lessThan(anchor.dy));
    expect(preview.bottom, greaterThan(anchor.dy));
  });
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

  test('pikoPopoverRect opens below, flips above and clamps to viewport', () {
    const viewport = Size(1000, 700);
    const desired = Size(430, 470);

    final below = pikoPopoverRect(
      anchor: const Rect.fromLTWH(600, 60, 32, 28),
      viewport: viewport,
      desired: desired,
    );
    expect(below.top, 60 + 28 + 8);
    expect(below.size, desired);
    expect(below.center.dx, closeTo(616, 0.01));

    final above = pikoPopoverRect(
      anchor: const Rect.fromLTWH(920, 620, 32, 28),
      viewport: viewport,
      desired: desired,
    );
    expect(above.bottom, 620 - 8);
    expect(above.right, lessThanOrEqualTo(1000 - 12));
    expect(above.left, greaterThanOrEqualTo(12));

    final leftEdge = pikoPopoverRect(
      anchor: const Rect.fromLTWH(10, 60, 32, 28),
      viewport: viewport,
      desired: desired,
    );
    expect(leftEdge.left, 12);

    final tiny = pikoPopoverRect(
      anchor: const Rect.fromLTWH(10, 260, 32, 28),
      viewport: const Size(320, 420),
      desired: desired,
    );
    expect(tiny.width, lessThanOrEqualTo(320 - 24));
    expect(tiny.height, lessThanOrEqualTo(420 - 24));
    expect(tiny.left, greaterThanOrEqualTo(12));
    expect(tiny.top, greaterThanOrEqualTo(12));
    expect(tiny.right, lessThanOrEqualTo(320 - 12));
    expect(tiny.bottom, lessThanOrEqualTo(420 - 12));
  });

  testWidgets('anchor conversion follows app zoom for custom popovers', (
    tester,
  ) async {
    for (final zoom in [0.75, 1.5]) {
      await tester.pumpWidget(
        zoomApp(
          zoom,
          Stack(
            children: [
              Positioned(
                right: 80,
                bottom: 60,
                child: Builder(
                  builder: (context) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      final box = context.findRenderObject() as RenderBox;
                      final anchor = box.localToGlobal(Offset.zero) & box.size;
                      showPikoPopover<void>(
                        context: context,
                        builder: (dialogContext) => LayoutBuilder(
                          builder: (context, constraints) {
                            final rect = pikoPopoverRect(
                              anchor: pikoPopoverLocalRect(
                                dialogContext,
                                anchor,
                              ),
                              viewport: constraints.biggest,
                              desired: const Size(430, 470),
                              margin: 12,
                              gap: 8,
                            );
                            return Stack(
                              children: [
                                Positioned(
                                  left: rect.left,
                                  top: rect.top,
                                  child: SizedBox(
                                    width: rect.width,
                                    height: rect.height,
                                    child: const PikoPopoverSurface(
                                      child: SizedBox.shrink(),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      );
                    },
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
      await tester.pumpAndSettle();
      final anchorRect = tester.getRect(find.text('Anchor'));
      await tester.tapAt(anchorRect.center);
      await tester.pumpAndSettle();
      final popoverRect = tester.getRect(find.byType(PikoPopoverSurface));
      final viewport = tester.view.physicalSize / tester.view.devicePixelRatio;
      // Placement margins are expressed in overlay units, so they are scaled
      // by the app zoom on screen.
      final margin = 12 * zoom;
      expect(popoverRect.left, greaterThanOrEqualTo(margin - 0.5));
      expect(popoverRect.top, greaterThanOrEqualTo(margin - 0.5));
      expect(
        popoverRect.right,
        lessThanOrEqualTo(viewport.width - margin + 0.5),
      );
      expect(
        popoverRect.bottom,
        lessThanOrEqualTo(viewport.height - margin + 0.5),
      );
      if (470 * zoom <= anchorRect.top - 20 * zoom) {
        expect(popoverRect.bottom, lessThanOrEqualTo(anchorRect.top + 1));
      }
      // The popover scales with the app zoom.
      expect(popoverRect.width, closeTo(430 * zoom, 0.5));
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
    }
  });
}
