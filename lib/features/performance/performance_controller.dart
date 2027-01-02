import 'dart:async';
import 'dart:io';
import 'dart:ui' show FrameTiming;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform/window_bridge.dart';

final firstFrameProvider = FutureProvider<Duration?>((ref) => null);

/// Allows automated read-only tours to suppress the debug overlay in memory
/// without modifying the user's persisted preferences.
final performanceMonitorSuppressedProvider = Provider<bool>((ref) => false);

typedef PerformanceSample = ({
  int rss,
  int peak,
  int? footprint,
  double? cpu,
  int frames,
  int buildMicros,
  int rasterMicros,
  int worstStageMicros,
  int imageBytes,
  int liveImages,
});

final performanceProvider =
    NotifierProvider.autoDispose<PerformanceController, PerformanceSample?>(
      PerformanceController.new,
    );

double? cpuPercent(int? previous, int? current, int elapsedMicros) {
  if (previous == null ||
      current == null ||
      current < previous ||
      elapsedMicros <= 0) {
    return null;
  }
  return (current - previous) * 100 / elapsedMicros;
}

class PerformanceController extends Notifier<PerformanceSample?> {
  @override
  PerformanceSample? build() {
    final binding = WidgetsBinding.instance;
    final bridge = ref.watch(windowBridgeProvider);
    final clock = Stopwatch()..start();
    int? previousCpu;
    var previousTime = 0;
    var frames = 0;
    var build = 0;
    var raster = 0;
    var worst = 0;
    var busy = false;
    var disposed = false;

    void record(List<FrameTiming> timings) {
      for (final timing in timings) {
        final ui = timing.buildDuration.inMicroseconds;
        final paint = timing.rasterDuration.inMicroseconds;
        frames++;
        build += ui;
        raster += paint;
        if (ui > worst) worst = ui;
        if (paint > worst) worst = paint;
      }
    }

    Future<void> sample() async {
      if (busy) return;
      busy = true;
      final (cpu, footprint) = await (
        bridge.processCpuMicros(),
        bridge.processFootprintBytes(),
      ).wait;
      if (disposed || !ref.mounted) return;
      busy = false;
      final now = clock.elapsedMicroseconds;
      final images = PaintingBinding.instance.imageCache;
      state = (
        rss: ProcessInfo.currentRss,
        peak: ProcessInfo.maxRss,
        footprint: footprint,
        cpu: cpuPercent(previousCpu, cpu, now - previousTime),
        frames: frames,
        buildMicros: build,
        rasterMicros: raster,
        worstStageMicros: worst,
        imageBytes: images.currentSizeBytes,
        liveImages: images.liveImageCount,
      );
      previousTime = now;
      previousCpu = cpu;
      frames = build = raster = worst = 0;
    }

    binding.addTimingsCallback(record);
    final timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(sample()),
    );
    ref.onDispose(() {
      disposed = true;
      timer.cancel();
      binding.removeTimingsCallback(record);
    });
    unawaited(sample());
    return null;
  }
}
