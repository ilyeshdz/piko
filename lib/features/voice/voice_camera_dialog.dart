import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/piko_ui.dart';
import '../workspace/workspace_controller.dart';
import 'voice_controller.dart';

/// Turns the camera off immediately, or shows a confirmation dialog with a
/// live local preview before turning it on.
Future<void> handleVoiceCameraAction(
  BuildContext context,
  WidgetRef ref,
) async {
  final call = ref.read(voiceControllerProvider).call;
  if (call == null || !call.canToggleMedia) return;
  final controller = ref.read(voiceControllerProvider.notifier);
  if (call.cameraActive) {
    await controller.toggleCamera();
    return;
  }
  final confirmed = await showPikoDialog<bool>(
    context: context,
    builder: (_) => const VoiceCameraDialog(),
  );
  if (confirmed == true) {
    await controller.toggleCamera();
  }
}

class VoiceCameraDialog extends ConsumerStatefulWidget {
  const VoiceCameraDialog({super.key});

  @override
  ConsumerState<VoiceCameraDialog> createState() => _VoiceCameraDialogState();
}

class _VoiceCameraDialogState extends ConsumerState<VoiceCameraDialog> {
  rtc.RTCVideoRenderer? _renderer;
  rtc.MediaStream? _stream;
  bool _loading = true;
  bool _unavailable = false;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_startPreview());
  }

  Future<void> _startPreview() async {
    final repo = ref.read(workspaceRepositoryProvider);
    if (repo == null || repo.isDemo) {
      if (mounted) {
        setState(() {
          _loading = false;
          _unavailable = true;
        });
      }
      return;
    }
    try {
      final stream = await rtc.navigator.mediaDevices.getUserMedia(
        const <String, dynamic>{
          'audio': false,
          'video': <String, dynamic>{
            'width': <String, int>{'ideal': 1280},
            'height': <String, int>{'ideal': 720},
            'frameRate': <String, int>{'ideal': 30},
            'facingMode': 'user',
          },
        },
      );
      if (_disposed) {
        await _disposeStream(stream);
        return;
      }
      final renderer = rtc.RTCVideoRenderer();
      await renderer.initialize();
      if (_disposed) {
        await renderer.dispose();
        await _disposeStream(stream);
        return;
      }
      renderer.srcObject = stream;
      _stream = stream;
      _renderer = renderer;
      if (mounted) {
        setState(() {
          _loading = false;
          _unavailable = false;
        });
      }
    } on Object {
      if (mounted) {
        setState(() {
          _loading = false;
          _unavailable = true;
        });
      }
    }
  }

  Future<void> _disposeStream(rtc.MediaStream? stream) async {
    if (stream == null) return;
    for (final track in stream.getTracks()) {
      try {
        await track.stop();
      } on Object {
        // Already stopped.
      }
    }
    try {
      await stream.dispose();
    } on Object {
      // Already disposed.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    final renderer = _renderer;
    final stream = _stream;
    _renderer = null;
    _stream = null;
    if (renderer != null) {
      renderer.srcObject = null;
      unawaited(renderer.dispose().catchError((Object _) {}));
    }
    unawaited(_disposeStream(stream));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final renderer = _renderer;

    return PikoDialog(
      title: 'Turn on camera?',
      subtitle:
          'Check your preview before sharing your video with the voice channel.',
      maxWidth: 500,
      content: AspectRatio(
        aspectRatio: 16 / 9,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(PikoRadii.lg),
          child: Container(
            decoration: BoxDecoration(
              color: colors.railBg,
              borderRadius: BorderRadius.circular(PikoRadii.lg),
              border: Border.all(color: colors.border),
            ),
            child: _loading
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const PikoSpinner(size: 20),
                        const SizedBox(height: 10),
                        Text(
                          'Starting camera preview…',
                          style: TextStyle(
                            color: colors.textSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  )
                : renderer != null && !_unavailable
                ? ValueListenableBuilder<rtc.RTCVideoValue>(
                    valueListenable: renderer,
                    builder: (context, value, _) {
                      final hasFrame =
                          value.renderVideo &&
                          value.width > 0 &&
                          value.height > 0;
                      return Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          rtc.RTCVideoView(
                            renderer,
                            mirror: true,
                            objectFit: rtc.RTCVideoViewObjectFit
                                .RTCVideoViewObjectFitCover,
                            filterQuality: FilterQuality.medium,
                          ),
                          if (!hasFrame)
                            const Center(child: PikoSpinner(size: 20)),
                        ],
                      );
                    },
                  )
                : Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          LucideIcons.video,
                          size: 32,
                          color: colors.textMuted,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Camera preview unavailable',
                          style: TextStyle(
                            color: colors.textSecondary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'You can still confirm to turn on your camera.',
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
      actions: <Widget>[
        PikoButton(
          label: 'Cancel',
          variant: PikoButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(false),
        ),
        PikoButton(
          label: 'Turn on camera',
          icon: LucideIcons.video,
          variant: PikoButtonVariant.primary,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    );
  }
}
