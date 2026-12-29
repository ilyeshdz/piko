import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/platform/native_media_bridge.dart';
import '../../../ui/piko_ui.dart';

/// Interactive voice message player with 36-bar scrubbable waveform, play/pause,
/// duration indicator, and right-click `Save audio…` menu.
class PikoVoiceMessagePlayer extends StatefulWidget {
  const PikoVoiceMessagePlayer({
    super.key,
    required this.messageId,
    required this.audioUrl,
    required this.durationSecs,
    required this.bridge,
    this.waveform,
    this.suggestedName,
    this.onSaveAudio,
  });

  final String messageId;
  final String audioUrl;
  final double durationSecs;
  final NativeMediaBridge bridge;
  final String? waveform;
  final String? suggestedName;
  final Future<void> Function(String url, {String? suggestedName})? onSaveAudio;

  @override
  State<PikoVoiceMessagePlayer> createState() => _PikoVoiceMessagePlayerState();
}

class _PikoVoiceMessagePlayerState extends State<PikoVoiceMessagePlayer> {
  StreamSubscription<AudioPlaybackState>? _sub;
  late List<double> _bars;
  bool _playing = false;
  double _positionSecs = 0;
  double _totalSecs = 0;

  @override
  void initState() {
    super.initState();
    _totalSecs = widget.durationSecs > 0 ? widget.durationSecs : 1;
    _bars = decodeWaveform(widget.waveform, targetBars: 36);
    _sub = widget.bridge.onPlaybackState.listen((st) {
      if (!mounted) return;
      if (st.key == widget.messageId) {
        setState(() {
          _playing = st.playing;
          _positionSecs = st.positionSecs;
          if (st.durationSecs > 0) _totalSecs = st.durationSecs;
        });
      } else if (_playing) {
        setState(() => _playing = false);
      }
    });
  }

  @override
  void didUpdateWidget(covariant PikoVoiceMessagePlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.waveform != widget.waveform) {
      _bars = decodeWaveform(widget.waveform, targetBars: 36);
    }
    if (oldWidget.durationSecs != widget.durationSecs &&
        widget.durationSecs > 0) {
      _totalSecs = widget.durationSecs;
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  String _formatDuration(double seconds) {
    final clamped = seconds.isFinite && seconds > 0 ? seconds.round() : 0;
    final mins = clamped ~/ 60;
    final secs = clamped % 60;
    return '${mins.toString().padLeft(1, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  void _togglePlay() {
    if (_playing) {
      widget.bridge.pauseAudio();
    } else {
      widget.bridge.playAudio(key: widget.messageId, url: widget.audioUrl);
    }
  }

  void _seekFraction(double fraction) {
    final target = (fraction.clamp(0.0, 1.0)) * _totalSecs;
    setState(() => _positionSecs = target);
    if (_playing) {
      widget.bridge.seekAudio(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final progress = _totalSecs > 0
        ? (_positionSecs / _totalSecs).clamp(0.0, 1.0)
        : 0.0;

    return GestureDetector(
      onSecondaryTapDown: widget.onSaveAudio == null
          ? null
          : (d) {
              showPikoPopoverMenu(
                context: context,
                position: d.globalPosition,
                width: 190,
                entries: <PikoMenuEntry>[
                  PikoMenuEntry(
                    label: 'Save audio…',
                    icon: LucideIcons.download,
                    onTap: () => widget.onSaveAudio!(
                      widget.audioUrl,
                      suggestedName: widget.suggestedName ?? 'voice.m4a',
                    ),
                  ),
                ],
              );
            },
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: colors.surfaceElevated,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: colors.borderStrong),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: _togglePlay,
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: colors.accent,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _playing ? LucideIcons.pause : LucideIcons.play,
                    size: 18,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: LayoutBuilder(
                  builder: (ctx, constraints) {
                    final width = constraints.maxWidth;
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) => _seekFraction(
                        width > 0 ? d.localPosition.dx / width : 0,
                      ),
                      child: SizedBox(
                        height: 28,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: <Widget>[
                            for (var i = 0; i < _bars.length; i++)
                              Container(
                                width: 3,
                                height: 4 + (_bars[i] * 22),
                                decoration: BoxDecoration(
                                  color: (i / _bars.length) <= progress
                                      ? colors.accent
                                      : colors.textMuted.withValues(
                                          alpha: 0.45,
                                        ),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 10),
              Text(
                _playing
                    ? _formatDuration(_positionSecs)
                    : _formatDuration(_totalSecs),
                style: TextStyle(
                  color: colors.textSecondary,
                  fontSize: 11.5,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
