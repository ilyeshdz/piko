import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'ui/piko_ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Cap raster & SVG caches so long desktop sessions stay lean on RAM.
  PikoImageCache.configureCaches();
  runApp(const ProviderScope(child: PikoApp()));
}
