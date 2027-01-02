import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/piko_ui.dart';
import '../settings/settings_controller.dart';
import '../voice/voice_controller.dart';
import '../workspace/workspace_controller.dart';
import '../workspace/workspace_state.dart';
import 'performance_controller.dart';

String _formatMemory(int bytes) =>
    bytes > 0 ? '${(bytes / 1048576).toStringAsFixed(1)} MiB' : '—';

String _formatMs(num micros) => '${(micros / 1000).toStringAsFixed(2)} ms';

Map<String, String> _buildMetricsMap(
  PerformanceSample sample,
  Duration? startup,
  WorkspaceState workspace,
  VoiceState voice,
) {
  final histories = workspace.messagesByChannel.values;
  final messages = histories.fold<int>(0, (n, rows) => n + rows.length);
  final count = sample.frames;
  return <String, String>{
    'RAM · resident': _formatMemory(sample.rss),
    if (sample.footprint != null && sample.footprint! > 0)
      'RAM · footprint': _formatMemory(sample.footprint!),
    'CPU · one core = 100%': sample.cpu == null
        ? '—'
        : '${sample.cpu!.toStringAsFixed(1)}%',
    'Peak RAM': _formatMemory(sample.peak),
    if (startup != null)
      'Dart start → first frame': '${startup.inMilliseconds} ms',
    'Frames this interval': '$count',
    'Build · mean': count == 0 ? '—' : _formatMs(sample.buildMicros / count),
    'Raster · mean': count == 0 ? '—' : _formatMs(sample.rasterMicros / count),
    'Slowest build or raster':
        count == 0 ? '—' : _formatMs(sample.worstStageMicros),
    'Image cache': sample.imageBytes == 0
        ? '0 MiB'
        : _formatMemory(sample.imageBytes),
    'Live images': '${sample.liveImages}',
    'Cached messages': '$messages in ${histories.length} channels',
    'Profiles': '${workspace.profiles.length}',
    'Realtime': workspace.connectionState.name,
    'Voice': voice.call?.phase.name ?? 'No call',
    if (voice.call != null)
      'Cameras / shares':
          '${voice.cameras.length} / ${voice.screenShares.length}',
  };
}

class PerformanceMonitor extends ConsumerStatefulWidget {
  const PerformanceMonitor({super.key});

  @override
  ConsumerState<PerformanceMonitor> createState() => _PerformanceMonitorState();
}

class _PerformanceMonitorState extends ConsumerState<PerformanceMonitor> {
  bool _right = true;
  bool _compact = false;

  @override
  Widget build(BuildContext context) {
    // Piko disables TickerMode while the desktop window is hidden. Removing
    // this watch disposes the sampler, including its engine timing callback.
    if (!TickerMode.valuesOf(context).enabled) return const SizedBox.shrink();
    final hasSample = ref.watch(performanceProvider.select((s) => s != null));
    if (!hasSample) return const SizedBox.shrink();
    final colors = context.pikoColors;
    const mode = kReleaseMode
        ? 'Release'
        : (kProfileMode ? 'Profile' : 'Debug');
    Widget action(IconData icon, String label, VoidCallback callback) =>
        PikoIconButton(
          icon: icon,
          tooltip: label,
          keyboardFocusable: true,
          size: 26,
          iconSize: 15,
          onPressed: callback,
        );
    return Align(
      alignment: _right ? Alignment.topRight : Alignment.topLeft,
      child: RepaintBoundary(
        child: PikoPopoverSurface(
          width: 300,
          margin: const EdgeInsets.all(10),
          padding: const EdgeInsets.fromLTRB(12, 8, 10, 10),
          child: SingleChildScrollView(
            primary: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Performance',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    action(
                      LucideIcons.copy,
                      'Copy performance snapshot',
                      () async {
                        final sample = ref.read(performanceProvider);
                        if (sample == null) return;
                        try {
                          final metrics = _buildMetricsMap(
                            sample,
                            ref.read(firstFrameProvider).asData?.value,
                            ref.read(workspaceControllerProvider),
                            ref.read(voiceControllerProvider),
                          );
                          final report = [
                            'Piko · $mode',
                            for (final item in metrics.entries)
                              '${item.key}  ${item.value}',
                          ].join('\n');
                          await Clipboard.setData(ClipboardData(text: report));
                          if (!mounted || !context.mounted) return;
                          showPikoToast(
                            context: context,
                            message: 'Performance snapshot copied.',
                          );
                        } on Object {
                          if (!mounted || !context.mounted) return;
                          showPikoToast(
                            context: context,
                            message: 'Could not copy snapshot.',
                            variant: PikoToastVariant.danger,
                          );
                        }
                      },
                    ),
                    action(
                      _right ? LucideIcons.arrowLeft : LucideIcons.arrowRight,
                      'Move monitor',
                      () => setState(() => _right = !_right),
                    ),
                    action(
                      _compact
                          ? LucideIcons.chevronDown
                          : LucideIcons.chevronUp,
                      _compact ? 'Show details' : 'Collapse monitor',
                      () => setState(() => _compact = !_compact),
                    ),
                    action(
                      LucideIcons.x,
                      'Close performance monitor',
                      () => ref
                          .read(settingsControllerProvider.notifier)
                          .setPerformanceMonitor(false),
                    ),
                  ],
                ),
                RepaintBoundary(
                  child: _PerformanceMetricsRows(compact: _compact),
                ),
                if (!_compact)
                  Padding(
                    padding: const EdgeInsets.only(top: 9),
                    child: Text(
                      '$mode · Piko process only · Updates every second. GPU load and power are unavailable.',
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.35,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PerformanceMetricsRows extends ConsumerWidget {
  const _PerformanceMetricsRows({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sample = ref.watch(performanceProvider);
    if (sample == null) return const SizedBox.shrink();
    final startup = ref.watch(firstFrameProvider).asData?.value;
    final colors = context.pikoColors;
    final metrics = _buildMetricsMap(
      sample,
      startup,
      ref.read(workspaceControllerProvider),
      ref.read(voiceControllerProvider),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final item in metrics.entries.take(compact ? 2 : metrics.length))
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    item.key,
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      item.value,
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
