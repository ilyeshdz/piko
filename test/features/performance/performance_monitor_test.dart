import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/platform/window_bridge.dart';
import 'package:piko/features/performance/performance_controller.dart';
import 'package:piko/features/performance/performance_monitor.dart';
import 'package:piko/features/settings/settings_controller.dart';
import 'package:piko/features/workspace/workspace_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('CPU includes every core and discards invalid intervals', () {
    expect(cpuPercent(null, 50, 100), isNull);
    expect(cpuPercent(5, null, 100), isNull);
    expect(cpuPercent(51, 50, 100), isNull);
    expect(cpuPercent(0, 100, 0), isNull);
    expect(cpuPercent(50, 200, 100), 150);
  });

  test('monitor defaults off and persists when enabled', () async {
    final container = ProviderContainer.test();
    final settings = container.read(settingsControllerProvider.notifier);
    await pumpEventQueue();
    expect(
      container.read(settingsControllerProvider).performanceMonitor,
      isFalse,
    );
    settings.setPerformanceMonitor(true);
    await pumpEventQueue();
    final next = ProviderContainer.test();
    next.read(settingsControllerProvider);
    await pumpEventQueue();
    expect(next.read(settingsControllerProvider).performanceMonitor, isTrue);
  });

  testWidgets(
    'monitor collapses, moves and stops sampling when hidden or closed',
    (tester) async {
      const channel = MethodChannel(WindowBridge.channelName);
      final messenger = tester.binding.defaultBinaryMessenger;
      var calls = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method != 'processCpuMicros') return null;
        calls++;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final container = ProviderContainer.test(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(null),
          firstFrameProvider.overrideWith(
            (ref) => const Duration(milliseconds: 123),
          ),
        ],
      );
      Widget app(bool visible) => UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.light),
          home: Scaffold(
            body: TickerMode(
              enabled: visible,
              child: Consumer(
                builder: (context, ref, _) =>
                    ref.watch(settingsControllerProvider).performanceMonitor
                    ? const PerformanceMonitor()
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(app(true));
      await tester.pumpAndSettle();
      expect(calls, 0);
      container
          .read(settingsControllerProvider.notifier)
          .setPerformanceMonitor(true);
      await tester.pumpAndSettle();
      expect(find.text('RAM · resident'), findsOneWidget);
      expect(find.text('123 ms'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(calls, greaterThanOrEqualTo(2));
      await tester.tap(find.byIcon(LucideIcons.chevronUp));
      await tester.pumpAndSettle();
      expect(find.text('Peak RAM'), findsNothing);
      await tester.tap(find.byIcon(LucideIcons.arrowLeft));
      await tester.pumpAndSettle();
      expect(find.byIcon(LucideIcons.arrowRight), findsOneWidget);
      await tester.pumpWidget(app(false));
      await tester.pumpAndSettle();
      final paused = calls;
      await tester.pump(const Duration(seconds: 3));
      expect(calls, paused);
      await tester.pumpWidget(app(true));
      await tester.pumpAndSettle();
      expect(calls, greaterThan(paused));
      await tester.tap(find.byIcon(LucideIcons.x));
      await tester.pumpAndSettle();
      final stopped = calls;
      await tester.pump(const Duration(seconds: 3));
      expect(calls, stopped);
      expect(find.byType(PerformanceMonitor), findsNothing);
    },
  );

  testWidgets(
    'monitor shows physical footprint when available and omits it when null',
    (tester) async {
      const channel = MethodChannel(WindowBridge.channelName);
      final messenger = tester.binding.defaultBinaryMessenger;
      int? footprintBytes = 104857600;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'processFootprintBytes') return footprintBytes;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final container = ProviderContainer.test(
        overrides: [workspaceRepositoryProvider.overrideWithValue(null)],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: PikoTheme.forPreset(PikoThemePreset.light),
            home: const Scaffold(body: PerformanceMonitor()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('RAM · footprint'), findsOneWidget);
      expect(find.text('100.0 MiB'), findsOneWidget);

      footprintBytes = null;
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('RAM · footprint'), findsNothing);
    },
  );

  testWidgets(
    'performanceMonitorSuppressedProvider defaults false and hides monitor',
    (tester) async {
      final defaultContainer = ProviderContainer.test();
      expect(defaultContainer.read(performanceMonitorSuppressedProvider), isFalse);

      final suppressedContainer = ProviderContainer.test(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(null),
          performanceMonitorSuppressedProvider.overrideWithValue(true),
        ],
      );
      suppressedContainer
          .read(settingsControllerProvider.notifier)
          .setPerformanceMonitor(true);
      await tester.pump();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: suppressedContainer,
          child: MaterialApp(
            theme: PikoTheme.forPreset(PikoThemePreset.light),
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) =>
                    !ref.watch(performanceMonitorSuppressedProvider) &&
                        ref.watch(settingsControllerProvider).performanceMonitor
                    ? const PerformanceMonitor()
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PerformanceMonitor), findsNothing);
    },
  );
}
