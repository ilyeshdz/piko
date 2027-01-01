// Alternate desktop entry point. Uses only demo data and in-memory stores.
// Supports --dart-define=PIKO_BENCH_MODE=standard|stress|soak and
// --dart-define=PIKO_SOAK_SECONDS=120.
import 'dart:async';
import 'dart:io';
import 'dart:ui' show FrameTiming;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/auth/session_storage.dart';
import 'package:piko/core/cache/piko_cache_store.dart';
import 'package:piko/core/models/bootstrap_payload.dart';
import 'package:piko/core/models/message.dart';
import 'package:piko/core/models/profile.dart';
import 'package:piko/core/platform/window_bridge.dart';
import 'package:piko/core/realtime/realtime_models.dart';
import 'package:piko/core/repositories/workspace_repository.dart';
import 'package:piko/features/auth/auth_controller.dart';
import 'package:piko/features/performance/performance_controller.dart';
import 'package:piko/features/workspace/widgets/workspace_shell.dart';
import 'package:piko/features/workspace/workspace_controller.dart';
import 'package:piko/ui/piko_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _benchMode = String.fromEnvironment(
  'PIKO_BENCH_MODE',
  defaultValue: 'standard',
);
const int _soakSeconds = int.fromEnvironment(
  'PIKO_SOAK_SECONDS',
  defaultValue: 120,
);

class _StressDemoRepository extends DemoWorkspaceRepository {
  _StressDemoRepository() : super(simulateReplies: false) {
    _parentSub = super.liveEvents.listen(_merged.add);
    final base = DateTime.utc(2026, 12, 1);
    _history1000 = List<YapinMessage>.generate(
      1000,
      (i) => YapinMessage(
        id: 'stress-m-$i',
        channelId: 'ch-general',
        authorId: 'stress-u-${i % 2000}',
        content: i % 5 == 0
            ? 'Stress message #$i with a longer body mentioning performance and scrolling responsiveness.'
            : 'Stress message #$i',
        createdAt: base.add(Duration(seconds: i * 10)),
      ),
    );
    _syntheticProfiles = <String, YapinProfile>{
      for (var i = 0; i < 2000; i++)
        'stress-u-$i': YapinProfile(
          id: 'stress-u-$i',
          username: 'member_$i',
          displayName: 'Member $i',
        ),
    };
  }

  final StreamController<RealtimeEvent> _merged =
      StreamController<RealtimeEvent>.broadcast();
  late final StreamSubscription<RealtimeEvent> _parentSub;
  late final List<YapinMessage> _history1000;
  late final Map<String, YapinProfile> _syntheticProfiles;

  void emitEvent(RealtimeEvent event) => _merged.add(event);

  @override
  Stream<RealtimeEvent> get liveEvents => _merged.stream;

  @override
  Future<BootstrapPayload> bootstrap({String? openServerId}) async {
    final base = await super.bootstrap(openServerId: openServerId);
    final profiles = <String, YapinProfile>{
      ...base.profiles,
      ..._syntheticProfiles,
    };
    final members = <String, List<String>>{
      for (final entry in base.membersByServer.entries)
        entry.key: entry.key == 'srv-piko-hq'
            ? <String>[...entry.value, ..._syntheticProfiles.keys]
            : entry.value,
    };
    return BootstrapPayload(
      profiles: profiles,
      servers: base.servers,
      categories: base.categories,
      channels: base.channels,
      dmChannels: base.dmChannels,
      membersByServer: members,
      memberNicknames: base.memberNicknames,
      rolesByServer: base.rolesByServer,
      memberRolesByServer: base.memberRolesByServer,
      friends: base.friends,
      blockedIds: base.blockedIds,
      unreadByChannel: base.unreadByChannel,
      mentionsByChannel: base.mentionsByChannel,
      mutedChannelIds: base.mutedChannelIds,
      mutedServerIds: base.mutedServerIds,
      emojis: base.emojis,
      featureFlags: base.featureFlags,
      featureFlagsByKey: base.featureFlagsByKey,
    );
  }

  @override
  Future<ChannelMessagesPage> fetchChannelMessages(
    String channelId, {
    DateTime? before,
    int limit = 50,
  }) async {
    if (channelId != 'ch-general') {
      return super.fetchChannelMessages(channelId, before: before, limit: limit);
    }
    final filtered = before == null
        ? _history1000
        : _history1000.where((m) => m.createdAt.isBefore(before)).toList();
    final start = filtered.length > limit ? filtered.length - limit : 0;
    final page = filtered.sublist(start);
    final authorIds = page.map((m) => m.authorId).toSet();
    return ChannelMessagesPage(
      messages: List<YapinMessage>.from(page),
      profiles: [
        for (final id in authorIds) ?_syntheticProfiles[id],
      ],
      reactions: const [],
    );
  }

  @override
  Future<void> dispose() async {
    await _parentSub.cancel();
    await _merged.close();
    await super.dispose();
  }
}

ScrollController? _findMessageListScrollController() {
  ScrollController? found;
  void visit(Element element) {
    if (found != null) return;
    final widget = element.widget;
    if (widget is ListView && widget.reverse && widget.controller != null) {
      found = widget.controller;
      return;
    }
    element.visitChildren(visit);
  }

  final root = WidgetsBinding.instance.rootElement;
  if (root != null) visit(root);
  return found;
}

Future<void> main() async {
  final clock = Stopwatch()..start();
  final binding = WidgetsFlutterBinding.ensureInitialized();
  PikoImageCache.configureCaches();
  SharedPreferences.setMockInitialValues({});
  final stressRepo = _benchMode == 'stress' ? _StressDemoRepository() : null;
  final container = ProviderContainer(
    overrides: [
      sessionStorageProvider.overrideWithValue(InMemorySessionStorage()),
      pikoCacheStoreProvider.overrideWithValue(PikoCacheStore.inMemory()),
      workspaceRepositoryProvider.overrideWithValue(
        stressRepo ?? DemoWorkspaceRepository(simulateReplies: false),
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
    '[$_benchMode] Dart entry to first raster signal: ${clock.elapsedMilliseconds} ms',
  );
  final bridge = container.read(windowBridgeProvider);
  final controller = container.read(workspaceControllerProvider.notifier);
  await Future<void>.delayed(const Duration(seconds: 5));
  if (container.read(workspaceControllerProvider).activeChannelId == null) {
    throw StateError('Demo workspace failed to load');
  }

  String memory(int bytes) => (bytes / 1048576).toStringAsFixed(1);
  String p95(List<int> values) {
    if (values.isEmpty) return 'n/a';
    values.sort();
    return (values[(values.length * 0.95).ceil() - 1] / 1000).toStringAsFixed(
      2,
    );
  }

  Future<void> measure(String name, Future<void> Function() task) async {
    timings.clear();
    final before = await bridge.processCpuMicros();
    final start = clock.elapsedMicroseconds;
    await task();
    final after = await bridge.processCpuMicros();
    final footprint = await bridge.processFootprintBytes();
    final duration = clock.elapsedMicroseconds - start;
    final cpu = cpuPercent(before, after, duration);
    final fpLabel =
        footprint == null ? 'n/a' : '${memory(footprint)} MiB';
    stdout.writeln(
      '$name ${(duration / 1000000).toStringAsFixed(3)} s, CPU ${cpu?.toStringAsFixed(2)}%, RSS ${memory(ProcessInfo.currentRss)} MiB, peak ${memory(ProcessInfo.maxRss)} MiB, footprint $fpLabel, ${timings.length} frames, p95 build/raster ms ${p95([for (final t in timings) t.buildDuration.inMicroseconds])}/${p95([for (final t in timings) t.rasterDuration.inMicroseconds])}',
    );
  }

  Future<void> idle(int seconds) => Future<void>.delayed(Duration(seconds: seconds));
  const ids = ['ch-general', 'ch-protocol', 'ch-welcome'];

  if (_benchMode == 'stress' && stressRepo != null) {
    await measure('stress_initial_idle', () => idle(5));
    await measure('stress_load_1000_scroll', () async {
      await controller.selectChannel('ch-general');
      await binding.endOfFrame;
      for (var page = 0; page < 8; page++) {
        await controller.loadMessages('ch-general', older: true);
        await binding.endOfFrame;
      }
      final sc = _findMessageListScrollController();
      if (sc != null && sc.hasClients) {
        final max = sc.position.maxScrollExtent;
        for (var step = 1; step <= 10; step++) {
          sc.jumpTo(max * (step / 10));
          await binding.endOfFrame;
        }
        sc.jumpTo(sc.position.minScrollExtent);
        await binding.endOfFrame;
      }
    });
    await measure('stress_burst_200msg_500pres', () async {
      final base = DateTime.utc(2027, 1, 2);
      for (var i = 0; i < 200; i++) {
        stressRepo.emitEvent(
          RtMessageEvent(
            operation: 'INSERT',
            record: {
              'id': 'burst-m-$i',
              'channel_id': 'ch-general',
              'author_id': 'stress-u-${i % 2000}',
              'content': 'Burst message #$i',
              'created_at': base.add(Duration(milliseconds: i * 10)).toIso8601String(),
            },
          ),
        );
        if (i % 20 == 0) await binding.endOfFrame;
      }
      for (var i = 0; i < 500; i++) {
        stressRepo.emitEvent(
          RtPresenceEvent(
            full: false,
            serverId: 'srv-piko-hq',
            rows: [
              {
                'uid': 'stress-u-${i % 2000}',
                'st': const ['online', 'idle', 'dnd', 'off'][i % 4],
              },
            ],
          ),
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
      await binding.endOfFrame;
    });
    await measure('stress_recovery_idle', () => idle(15));
  } else if (_benchMode == 'soak') {
    final rounds = (_soakSeconds / 15).ceil();
    for (var round = 1; round <= rounds; round++) {
      await measure('soak_r${round}_t${round * 15}s', () async {
        for (var i = 0; i < 6; i++) {
          final id = ids[(round * 6 + i) % ids.length];
          await controller.selectChannel(id);
          await binding.endOfFrame;
          await Future<void>.delayed(const Duration(milliseconds: 120));
        }
        await idle(9);
      });
    }
  } else {
    await measure('idle', () => idle(15));
    await measure('60 switches', () async {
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
    await measure('idle after switching', () => idle(15));
  }

  await stdout.flush();
  exit(0);
}
