import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:livekit_client/livekit_client.dart' as lk;

import '../platform/voice_audio_bridge.dart';
import 'voice_audio_preferences.dart';
import 'voice_capture_options.dart';

/// Captures a short, local WebRTC sample without publishing a track to a room.
class VoiceMicTest {
  static const sampleDuration = Duration(seconds: 4);
  static const _sampleRate = 24000;
  static const _maxBytes = _sampleRate * 2 * 4;

  lk.LocalAudioTrack? _track;
  Future<void> Function()? _removeRenderer;
  Future<bool>? _starting;
  final _sample = BytesBuilder(copy: false);
  final _firstFrame = Completer<void>();
  bool _closed = false;

  Future<void> start(
    VoiceAudioPreferences preferences, {
    required String inputId,
    required void Function(double) onLevel,
  }) async {
    final track = await lk.LocalAudioTrack.create(
      voiceCaptureOptions(preferences, inputId: inputId),
    );
    if (_closed) {
      await track.dispose();
      return;
    }
    _track = track;
    final meter = Stopwatch()..start();
    _removeRenderer = track.addAudioRenderer(
      onFrame: (frame) {
        if (_closed ||
            frame.sampleRate != _sampleRate ||
            frame.channels != 1 ||
            frame.format != lk.AudioFormat.Int16) {
          return;
        }
        final bytes = frame.data;
        final length = math.min(bytes.length, _maxBytes - _sample.length) & ~1;
        if (length <= 0) return;
        if (!_firstFrame.isCompleted) _firstFrame.complete();
        final pcm = ByteData.sublistView(bytes, 0, length);
        final adjusted = ByteData(length);
        var peak = 0;
        for (var offset = 0; offset < length; offset += 2) {
          final value =
              (pcm.getInt16(offset, Endian.little) *
                      preferences.inputVolume /
                      100)
                  .round()
                  .clamp(-32768, 32767);
          adjusted.setInt16(offset, value, Endian.little);
          peak = math.max(peak, value.abs());
        }
        _sample.add(adjusted.buffer.asUint8List());
        if (meter.elapsedMilliseconds >= 80) {
          meter.reset();
          onLevel(peak / 32768);
        }
      },
      options: const lk.AudioRendererOptions(sampleRate: _sampleRate),
    );
    await (_starting = track.start());
    if (!_closed) await _firstFrame.future.timeout(const Duration(seconds: 8));
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    if (!_firstFrame.isCompleted) _firstFrame.complete();
    try {
      await _removeRenderer?.call();
    } finally {
      try {
        final starting = _starting;
        if (starting != null) {
          await starting.catchError((Object _) => false);
          await VoiceAudioBridge.stopMicTestRecording();
        }
      } finally {
        try {
          await _track?.stop();
        } finally {
          await _track?.dispose();
        }
      }
    }
  }

  Uint8List? takeWav() {
    final pcm = _sample.takeBytes();
    if (pcm.isEmpty) return null;
    final header = ByteData(44)
      ..setUint32(0, 0x52494646)
      ..setUint32(4, pcm.length + 36, Endian.little)
      ..setUint32(8, 0x57415645)
      ..setUint32(12, 0x666d7420)
      ..setUint32(16, 16, Endian.little)
      ..setUint16(20, 1, Endian.little)
      ..setUint16(22, 1, Endian.little)
      ..setUint32(24, _sampleRate, Endian.little)
      ..setUint32(28, _sampleRate * 2, Endian.little)
      ..setUint16(32, 2, Endian.little)
      ..setUint16(34, 16, Endian.little)
      ..setUint32(36, 0x64617461)
      ..setUint32(40, pcm.length, Endian.little);
    return Uint8List.fromList([...header.buffer.asUint8List(), ...pcm]);
  }
}
