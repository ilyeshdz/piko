// Alternate desktop entry point for a strictly read-only real-account tour.
// Reads the existing saved session without modifying credentials, sending
// messages, reacting, editing profiles, or joining/leaving servers.
//
// Build with:
//   flutter build macos --release -t test/benchmark/real_tour.dart \
//     --dart-define=PIKO_TOUR_MANIFEST=/tmp/piko_real_tour_manifest.json
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show FrameTiming;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/app.dart';
import 'package:piko/core/cache/piko_cache_store.dart';
import 'package:piko/core/models/profile.dart';
import 'package:piko/core/network/piko_http_overrides.dart';
import 'package:piko/core/platform/window_bridge.dart';
import 'package:piko/features/auth/auth_controller.dart';
import 'package:piko/features/performance/performance_controller.dart';
import 'package:piko/features/settings/settings_controller.dart';
import 'package:piko/features/settings/settings_modal.dart';
import 'package:piko/features/workspace/widgets/message_embeds.dart';
import 'package:piko/features/workspace/widgets/profile_popover.dart';
import 'package:piko/features/workspace/widgets/workspace_shell.dart';
import 'package:piko/features/workspace/workspace_controller.dart';
import 'package:piko/features/workspace/workspace_state.dart';
import 'package:piko/ui/piko_ui.dart';

const String _manifestPath = String.fromEnvironment(
  'PIKO_TOUR_MANIFEST',
  defaultValue: '/tmp/piko_real_tour_manifest.json',
);
const int _maxChannelsPerServer = int.fromEnvironment(
  'PIKO_TOUR_MAX_CHANNELS_PER_SERVER',
  defaultValue: 2,
);
const int _idleBeforeSeconds = int.fromEnvironment(
  'PIKO_TOUR_IDLE_BEFORE_SECS',
  defaultValue: 10,
);
const int _idleAfterSeconds = int.fromEnvironment(
  'PIKO_TOUR_IDLE_AFTER_SECS',
  defaultValue: 20,
);
const int _tourLoops = int.fromEnvironment(
  'PIKO_TOUR_LOOPS',
  defaultValue: 1,
);
const String _recoveryCheckpointsCsv = String.fromEnvironment(
  'PIKO_TOUR_CHECKPOINTS',
  defaultValue: '',
);
const bool _keepMonitor = bool.fromEnvironment(
  'PIKO_TOUR_KEEP_MONITOR',
  defaultValue: false,
);

List<int> _parseCheckpoints() {
  final raw = _recoveryCheckpointsCsv.trim();
  if (raw.isEmpty) return <int>[_idleAfterSeconds];
  final parsed = raw
      .split(',')
      .map((s) => int.tryParse(s.trim()))
      .whereType<int>()
      .where((v) => v > 0)
      .toSet()
      .toList()
    ..sort();
  return parsed.isEmpty ? <int>[_idleAfterSeconds] : parsed;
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

BuildContext? _findWorkspaceContext() {
  BuildContext? found;
  void visit(Element element) {
    if (found != null) return;
    if (element.widget is WorkspaceShell) {
      found = element;
      return;
    }
    element.visitChildren(visit);
  }

  final root = WidgetsBinding.instance.rootElement;
  if (root != null) visit(root);
  return found;
}

VoidCallback? _findFirstImagePreviewTap() {
  VoidCallback? found;
  void visitGesture(Element element) {
    if (found != null) return;
    final widget = element.widget;
    if (widget is GestureDetector && widget.onTap != null) {
      found = widget.onTap;
      return;
    }
    element.visitChildren(visitGesture);
  }

  void visit(Element element) {
    if (found != null) return;
    if (element.widget is PikoImagePreview) {
      element.visitChildren(visitGesture);
      return;
    }
    element.visitChildren(visit);
  }

  final root = WidgetsBinding.instance.rootElement;
  if (root != null) visit(root);
  return found;
}

String _mib(int bytes) => (bytes / 1048576).toStringAsFixed(2);

String _p95Ms(List<int> micros) {
  if (micros.isEmpty) return 'n/a';
  micros.sort();
  return (micros[(micros.length * 0.95).ceil() - 1] / 1000).toStringAsFixed(2);
}

Future<void> _printPhase(
  String label,
  Stopwatch clock,
  WindowBridge bridge,
  WorkspaceState ws,
  List<FrameTiming> timings, {
  int? cpuBefore,
  int? timeBefore,
  int? wsStateChanges,
  PikoCacheStats? cacheStats,
  bool? performanceMonitorVisible,
}) async {
  final cpuAfter = await bridge.processCpuMicros();
  final fp = await bridge.processFootprintBytes();
  final now = clock.elapsedMicroseconds;
  final cpu = (cpuBefore != null && timeBefore != null)
      ? cpuPercent(cpuBefore, cpuAfter, now - timeBefore)
      : null;
  final ic = PaintingBinding.instance.imageCache;
  final totalMsgs = ws.messagesByChannel.values.fold<int>(
    0,
    (sum, list) => sum + list.length,
  );
  final focus = FocusManager.instance.primaryFocus;
  final builds = [for (final t in timings) t.buildDuration.inMicroseconds];
  final rasters = [for (final t in timings) t.rasterDuration.inMicroseconds];
  final data = <String, dynamic>{
    'phase': label,
    'elapsedMs': clock.elapsedMilliseconds,
    'cpuPct': cpu == null ? null : double.parse(cpu.toStringAsFixed(2)),
    'rssMiB': double.parse(_mib(ProcessInfo.currentRss)),
    'peakRssMiB': double.parse(_mib(ProcessInfo.maxRss)),
    'footprintMiB': fp == null ? null : double.parse(_mib(fp)),
    'frames': timings.length,
    'p95BuildMs': _p95Ms(builds),
    'p95RasterMs': _p95Ms(rasters),
    'wsStateChanges': wsStateChanges,
    'performanceMonitorVisible': performanceMonitorVisible,
    'primaryFocus': focus == null
        ? null
        : '${focus.runtimeType}(${focus.debugLabel ?? ""})',
    'imageCacheBytesMiB': double.parse(_mib(ic.currentSizeBytes)),
    'imageCacheEntries': ic.currentSize,
    'imageCacheLive': ic.liveImageCount,
    'imageCachePending': ic.pendingImageCount,
    'svgCacheEntries': svg.cache.count,
    'cachedChannels': ws.messagesByChannel.length,
    'cachedMessages': totalMsgs,
    'cachedProfiles': ws.profiles.length,
    'cachedMemberLists': ws.membersByServer.length,
    'cachedMemberRolesServers': ws.memberRolesByServer.length,
    'cachedCommandsServers': ws.commandsByServer.length,
    'cachedReactionsMsgs': ws.reactionsByMessage.length,
    'stateMapSizes': <String, int>{
      'servers': ws.servers.length,
      'channels': ws.channels.length,
      'dmChannels': ws.dmChannels.length,
      'rolesByServer': ws.rolesByServer.length,
      'channelOverridesByServer': ws.channelOverridesByServer.length,
      'emojisById': ws.emojisById.length,
      'stickersById': ws.stickersById.length,
      'presenceByUser': ws.presenceByUser.length,
      'unreadBannerByChannel': ws.unreadBannerByChannel.length,
      'inviteCardsByCode': ws.inviteCardsByCode.length,
      'profiles': ws.profiles.length,
    },
    if (cacheStats != null)
      'diskCache': <String, dynamic>{
        'profiles': cacheStats.profileCount,
        'emojis': cacheStats.emojiCount,
        'bytesOnDisk': cacheStats.bytesOnDisk,
      },
  };
  stdout.writeln('[TELEMETRY] ${jsonEncode(data)}');
  await stdout.flush();
}

Future<void> main() async {
  HttpOverrides.global = PikoHttpOverrides();
  final clock = Stopwatch()..start();
  final binding = WidgetsFlutterBinding.ensureInitialized();
  PikoImageCache.configureCaches();
  final timings = <FrameTiming>[];
  binding.addTimingsCallback(timings.addAll);

  Future<void> settleFrame() async {
    binding.scheduleFrame();
    await binding.endOfFrame.timeout(
      const Duration(milliseconds: 250),
      onTimeout: () {},
    );
  }

  final container = ProviderContainer(
    overrides: [
      if (!_keepMonitor) performanceMonitorSuppressedProvider.overrideWithValue(true),
    ],
  );
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const PikoApp(),
    ),
  );

  await binding.waitUntilFirstFrameRasterized;
  stdout.writeln('[PHASE] first_frame_ms=${clock.elapsedMilliseconds}');
  await stdout.flush();

  final deadline = DateTime.now().add(const Duration(seconds: 30));
  while (DateTime.now().isBefore(deadline)) {
    final auth = container.read(authControllerProvider);
    final ws = container.read(workspaceControllerProvider);
    if (auth.status == AuthStatus.unauthenticated ||
        auth.status == AuthStatus.mfaRequired) {
      stderr.writeln(
        '[ERROR] Real tour aborted: auth status is ${auth.status.name}.',
      );
      await stderr.flush();
      exit(2);
    }
    if (auth.status == AuthStatus.authenticated &&
        !ws.isBootstrapping &&
        ws.servers.isNotEmpty) {
      break;
    }
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }

  final readyAuth = container.read(authControllerProvider);
  final readyWs = container.read(workspaceControllerProvider);
  if (readyAuth.status != AuthStatus.authenticated || readyWs.servers.isEmpty) {
    stderr.writeln(
      '[ERROR] Real tour timed out waiting for authenticated servers '
      '(status=${readyAuth.status.name}, bootstrapping=${readyWs.isBootstrapping}, '
      'servers=${readyWs.servers.length}).',
    );
    await stderr.flush();
    exit(2);
  }

  final bridge = container.read(windowBridgeProvider);
  final controller = container.read(workspaceControllerProvider.notifier);

  // Brief settle for initial channel messages & avatars.
  await Future<void>.delayed(const Duration(seconds: 3));
  await settleFrame();

  final initialServerId = readyWs.activeServerId;
  final initialChannelId = readyWs.activeChannelId;
  final initialServerName = readyWs.servers
      .where((s) => s.id == initialServerId)
      .firstOrNull
      ?.name;
  final initialChannelName = readyWs.channels
      .where((c) => c.id == initialChannelId)
      .firstOrNull
      ?.name;

  // Track workspace state churn during idle windows.
  var wsStateChanges = 0;
  final wsSub = container.listen<WorkspaceState>(
    workspaceControllerProvider,
    (_, _) => wsStateChanges++,
  );
  final cacheStore = container.read(pikoCacheStoreProvider);

  // Phase 1: Initial idle baseline.
  stdout.writeln('[PHASE] initial_idle_start');
  await stdout.flush();
  timings.clear();
  wsStateChanges = 0;
  var cpu0 = await bridge.processCpuMicros();
  var t0 = clock.elapsedMicroseconds;
  await Future<void>.delayed(const Duration(seconds: _idleBeforeSeconds));
  await _printPhase(
    'initial_idle',
    clock,
    bridge,
    container.read(workspaceControllerProvider),
    timings,
    cpuBefore: cpu0,
    timeBefore: t0,
    wsStateChanges: wsStateChanges,
    cacheStats: await cacheStore.getStats(),
    performanceMonitorVisible:
        !container.read(performanceMonitorSuppressedProvider) &&
        container.read(settingsControllerProvider).performanceMonitor,
  );

  // Phase 2: Read-only full account tour (optionally repeated for plateau testing).
  stdout.writeln('[PHASE] tour_start');
  await stdout.flush();
  timings.clear();
  cpu0 = await bridge.processCpuMicros();
  t0 = clock.elapsedMicroseconds;

  final manifestServers = <Map<String, dynamic>>[];
  final servers = List.of(container.read(workspaceControllerProvider).servers);
  var channelsVisited = 0;
  var profilesOpened = 0;
  var fullProfilesOpened = 0;
  var lightboxesOpened = 0;
  var dmVisited = false;
  var settingsOpened = false;

  for (var loopIdx = 0; loopIdx < _tourLoops; loopIdx++) {
    if (_tourLoops > 1) {
      stdout.writeln('[PHASE] tour_loop_${loopIdx + 1}');
      await stdout.flush();
    }
    for (var sIdx = 0; sIdx < servers.length; sIdx++) {
      final server = servers[sIdx];
      stdout.writeln(
        _tourLoops > 1
            ? '[TOUR] loop=${loopIdx + 1}/$_tourLoops server=${sIdx + 1}/${servers.length}'
            : '[TOUR] server=${sIdx + 1}/${servers.length}',
      );
      await stdout.flush();
    await controller.selectServer(server.id).timeout(
      const Duration(seconds: 5),
      onTimeout: () {},
    );
    await settleFrame();
    await Future<void>.delayed(const Duration(milliseconds: 450));

    final wsAfterServer = container.read(workspaceControllerProvider);
    final candidates = wsAfterServer
        .channelsForServer(server.id)
        .where((c) => c.isTextLike && wsAfterServer.canViewChannel(c))
        .take(_maxChannelsPerServer)
        .toList();

    final visitedNames = <String>[];
    var openedProfileInServer = false;

    for (final channel in candidates) {
      await controller.selectChannel(channel.id).timeout(
        const Duration(seconds: 5),
        onTimeout: () {},
      );
      await settleFrame();
      await Future<void>.delayed(const Duration(milliseconds: 550));
      visitedNames.add(channel.name ?? channel.id);
      channelsVisited++;

      // Scroll message history up and back down.
      final sc = _findMessageListScrollController();
      if (sc != null && sc.hasClients) {
        final max = sc.position.maxScrollExtent;
        if (max > 0) {
          for (final frac in const <double>[0.35, 0.7, 1.0]) {
            sc.jumpTo(max * frac);
            await settleFrame();
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
          sc.jumpTo(sc.position.minScrollExtent);
          await settleFrame();
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      }

      // Open member profile popover (read-only callbacks) once per server.
      if (!openedProfileInServer) {
        final wsNow = container.read(workspaceControllerProvider);
        final ctx = _findWorkspaceContext();
        final selfId = wsNow.currentUserId;
        YapinProfile? target;
        final memberIds = wsNow.membersByServer[server.id] ?? const <String>[];
        for (final uid in memberIds) {
          if (uid != selfId && wsNow.profiles.containsKey(uid)) {
            target = wsNow.profiles[uid];
            break;
          }
        }
        if (target == null) {
          for (final msg in wsNow.activeMessages.reversed) {
            if (msg.authorId != selfId &&
                wsNow.profiles.containsKey(msg.authorId)) {
              target = wsNow.profiles[msg.authorId];
              break;
            }
          }
        }
        if (ctx != null && ctx.mounted && target != null) {
          openedProfileInServer = true;
          unawaited(
            showMemberProfilePopover(
              context: ctx,
              profile: target,
              presenceStatus: wsNow.presenceByUser[target.id],
              roles: const [],
              isSelf: false,
              onMessage: () {},
              profiles: wsNow.profiles,
              channels: wsNow.allChannels,
              emojisById: wsNow.emojisById,
            ),
          );
          await Future<void>.delayed(const Duration(milliseconds: 350));
          if (ctx.mounted) {
            await Navigator.of(ctx, rootNavigator: true).maybePop();
          }
          await settleFrame();
          await Future<void>.delayed(const Duration(milliseconds: 100));
          profilesOpened++;

          if (fullProfilesOpened < 3 && ctx.mounted) {
            unawaited(
              showFullProfileModal(
                context: ctx,
                profile: target,
                presenceStatus: wsNow.presenceByUser[target.id],
                roles: const [],
                isSelf: false,
                isBlocked: false,
                profiles: wsNow.profiles,
                servers: wsNow.servers,
                channels: wsNow.allChannels,
                emojisById: wsNow.emojisById,
                onFetchMutuals: (_) async => const YapinMutuals(),
                onMessage: () {},
                onToggleBlock: (_) {},
                onSelectServer: (_) {},
                onOpenDm: (_) {},
              ),
            );
            await Future<void>.delayed(const Duration(milliseconds: 450));
            if (ctx.mounted) {
              await Navigator.of(ctx, rootNavigator: true).maybePop();
            }
            await settleFrame();
            await Future<void>.delayed(const Duration(milliseconds: 100));
            fullProfilesOpened++;
          }
        }
      }

      // Open inline image preview lightbox if visible in current channel.
      final previewTap = _findFirstImagePreviewTap();
      final imgCtx = _findWorkspaceContext();
      if (previewTap != null && imgCtx != null && imgCtx.mounted) {
        previewTap();
        await Future<void>.delayed(const Duration(milliseconds: 450));
        if (imgCtx.mounted) {
          await Navigator.of(imgCtx, rootNavigator: true).maybePop();
        }
        await settleFrame();
        await Future<void>.delayed(const Duration(milliseconds: 100));
        lightboxesOpened++;
      }
    }

    if (loopIdx == 0) {
      manifestServers.add(<String, dynamic>{
        'name': server.name,
        'channels': visitedNames,
      });
    }
  }
  if (_tourLoops > 1) {
    await _printPhase(
      'tour_loop_${loopIdx + 1}_end',
      clock,
      bridge,
      container.read(workspaceControllerProvider),
      timings,
      cpuBefore: cpu0,
      timeBefore: t0,
      cacheStats: await cacheStore.getStats(),
    );
  }
  }

  // Visit DMs briefly.
  await controller.selectServer(null).timeout(
    const Duration(seconds: 5),
    onTimeout: () {},
  );
  await settleFrame();
  await Future<void>.delayed(const Duration(milliseconds: 700));
  dmVisited = true;

  // Open Settings modal briefly (read-only).
  final settingsCtx = _findWorkspaceContext();
  if (settingsCtx != null && settingsCtx.mounted) {
    unawaited(SettingsModal.show(settingsCtx, initialTab: SettingsTab.profile));
    await Future<void>.delayed(const Duration(milliseconds: 550));
    if (settingsCtx.mounted) {
      await Navigator.of(settingsCtx, rootNavigator: true).maybePop();
    }
    await settleFrame();
    await Future<void>.delayed(const Duration(milliseconds: 120));
    settingsOpened = true;
  }

  stdout.writeln('[PHASE] tour_peak');
  await stdout.flush();
  await _printPhase(
    'tour_peak',
    clock,
    bridge,
    container.read(workspaceControllerProvider),
    timings,
    cpuBefore: cpu0,
    timeBefore: t0,
  );

  // Return to initial server/channel and measure recovery idle.
  if (initialServerId != null) {
    await controller.selectServer(initialServerId).timeout(
      const Duration(seconds: 5),
      onTimeout: () {},
    );
  }
  if (initialChannelId != null) {
    await controller.selectChannel(initialChannelId).timeout(
      const Duration(seconds: 5),
      onTimeout: () {},
    );
  }
  await settleFrame();

  stdout.writeln('[PHASE] recovery_idle_start');
  await stdout.flush();
  timings.clear();
  wsStateChanges = 0;
  cpu0 = await bridge.processCpuMicros();
  t0 = clock.elapsedMicroseconds;
  final checkpoints = _parseCheckpoints();
  var waitedSecs = 0;
  for (final targetSecs in checkpoints) {
    final delta = targetSecs - waitedSecs;
    if (delta > 0) {
      await Future<void>.delayed(Duration(seconds: delta));
      waitedSecs = targetSecs;
    }
    stdout.writeln('[PHASE] recovery_checkpoint_${targetSecs}s');
    await stdout.flush();
    await _printPhase(
      targetSecs == checkpoints.last
          ? 'recovery_idle'
          : 'recovery_checkpoint_${targetSecs}s',
      clock,
      bridge,
      container.read(workspaceControllerProvider),
      timings,
      cpuBefore: cpu0,
      timeBefore: t0,
      wsStateChanges: wsStateChanges,
      cacheStats: await cacheStore.getStats(),
      performanceMonitorVisible:
          !container.read(performanceMonitorSuppressedProvider) &&
          container.read(settingsControllerProvider).performanceMonitor,
    );
  }
  wsSub.close();

  final manifest = <String, dynamic>{
    'initialServerName': initialServerName,
    'initialChannelName': initialChannelName,
    'serverCount': servers.length,
    'channelCount': channelsVisited,
    'profilesOpened': profilesOpened,
    'fullProfilesOpened': fullProfilesOpened,
    'lightboxesOpened': lightboxesOpened,
    'dmVisited': dmVisited,
    'settingsOpened': settingsOpened,
    'servers': manifestServers,
  };
  await File(_manifestPath).writeAsString(jsonEncode(manifest));
  stdout.writeln(
    '[SUMMARY] servers=${servers.length} channels=$channelsVisited '
    'profiles=$profilesOpened fullProfiles=$fullProfilesOpened '
    'lightboxes=$lightboxesOpened dm=$dmVisited settings=$settingsOpened',
  );
  stdout.writeln('[PHASE] recovery_idle_end');
  await stdout.flush();
  exit(0);
}
