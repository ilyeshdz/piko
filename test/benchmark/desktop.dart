// Alternate desktop entry point. Uses only demo data and in-memory stores.
import 'dart:io';
import 'dart:ui' show FrameTiming;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/auth/session_storage.dart';
import 'package:piko/core/cache/piko_cache_store.dart';
import 'package:piko/core/platform/window_bridge.dart';
import 'package:piko/core/repositories/workspace_repository.dart';
import 'package:piko/features/auth/auth_controller.dart';
import 'package:piko/features/performance/performance_controller.dart';
import 'package:piko/features/workspace/widgets/workspace_shell.dart';
import 'package:piko/features/workspace/workspace_controller.dart';
import 'package:piko/ui/piko_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  final clock = Stopwatch()..start();
  final binding = WidgetsFlutterBinding.ensureInitialized();
  PikoImageCache.configureCaches();
  SharedPreferences.setMockInitialValues({});
  final container = ProviderContainer(
    overrides: [
      sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
      pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
      workspaceRepositoryProvider.overrideWithValue(
        DemoWorkspaceRepository(simulateReplies: false),
      ),
    ],
  );
  final timings = <FrameTiming>[];
  binding.addTimingsCallback(timings.addAll);
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: PikoTheme.forPreset(PikoThemePreset.oled),
        home: const WorkspaceShell(),
      ),
    ),
  );
  await binding.waitUntilFirstFrameRasterized;
  stdout.writeln(
    'Dart entry to first raster signal: ${clock.elapsedMilliseconds} ms',
  );
  final bridge = container.read(windowBridgeProvider);
  final controller = container.read(workspaceControllerProvider.notifier);
  await Future<void>.delayed(const Duration(seconds: 5));
  if (container.read(workspaceControllerProvider).activeChannelId == null) {
    throw StateError('Demo workspace failed to load');
  }
  Future<void> measure(String name, Future<void> Function() task) async {
    timings.clear();
    final before = await bridge.processCpuMicros();
    final start = clock.elapsedMicroseconds;
    await task();
    final after = await bridge.processCpuMicros();
    final duration = clock.elapsedMicroseconds - start;
    final cpu = cpuPercent(before, after, duration);
    String memory(int bytes) => (bytes / 1048576).toStringAsFixed(1);
    String p95(List<int> values) {
      if (values.isEmpty) return 'n/a';
      values.sort();
      return (values[(values.length * 0.95).ceil() - 1] / 1000).toStringAsFixed(
        2,
      );
    }

    stdout.writeln(
      '$name ${duration / 1000000} s, CPU ${cpu?.toStringAsFixed(2)}%, RSS ${memory(ProcessInfo.currentRss)} MiB, peak ${memory(ProcessInfo.maxRss)} MiB, ${timings.length} frames, p95 build/raster ms ${p95([for (final t in timings) t.buildDuration.inMicroseconds])}/${p95([for (final t in timings) t.rasterDuration.inMicroseconds])}',
    );
  }

  Future<void> idle() => Future<void>.delayed(const Duration(seconds: 15));
  await measure('idle', idle);
  await measure('60 switches', () async {
    const ids = ['ch-general', 'ch-protocol', 'ch-welcome'];
    for (var i = 0; i < 60; i++) {
      final id = ids[i % ids.length];
      await controller.selectChannel(id);
      await binding.endOfFrame;
      if (container.read(workspaceControllerProvider).activeChannelId != id) {
        throw StateError('Failed to select $id');
      }
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
    await Future<void>.delayed(const Duration(seconds: 1));
  });
  await measure('idle after switching', idle);
  await stdout.flush();
  exit(0);
}
