import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'core/network/piko_http_overrides.dart';
import 'features/performance/performance_controller.dart';
import 'ui/piko_ui.dart';

void main() {
  HttpOverrides.global = PikoHttpOverrides();
  final startup = Stopwatch()..start();
  final binding = WidgetsFlutterBinding.ensureInitialized();
  final firstFrame = binding.waitUntilFirstFrameRasterized.then((_) {
    startup.stop();
    return startup.elapsed;
  });
  // Cap raster & SVG caches so long desktop sessions stay lean on RAM.
  PikoImageCache.configureCaches();
  runApp(
    ProviderScope(
      overrides: [firstFrameProvider.overrideWith((ref) => firstFrame)],
      child: const PikoApp(),
    ),
  );
}
