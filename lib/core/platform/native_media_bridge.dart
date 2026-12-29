import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Metadata for a local file picked via `NSOpenPanel` or dropped onto the window.
class PickedLocalFile {
  const PickedLocalFile({
    required this.path,
    required this.name,
    required this.size,
    required this.mime,
  });

  final String path;
  final String name;
  final int size;
  final String mime;

  bool get isImage {
    final lower = name.toLowerCase();
    return mime.startsWith('image/') ||
        lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.gif') ||
        lower.endsWith('.webp');
  }

  factory PickedLocalFile.fromMap(Map<dynamic, dynamic> map) {
    return PickedLocalFile(
      path: (map['path'] ?? '').toString(),
      name: (map['name'] ?? 'file').toString(),
      size: map['size'] is num ? (map['size'] as num).toInt() : 0,
      mime: (map['mime'] ?? 'application/octet-stream').toString(),
    );
  }
}

/// Completed voice message clip produced by `AVAudioRecorder`.
class RecordedVoiceClip {
  const RecordedVoiceClip({
    required this.path,
    required this.name,
    required this.size,
    required this.mime,
    required this.durationSecs,
    required this.waveform,
  });

  final String path;
  final String name;
  final int size;
  final String mime;
  final double durationSecs;
  final String waveform;

  factory RecordedVoiceClip.fromMap(Map<dynamic, dynamic> map) {
    return RecordedVoiceClip(
      path: (map['path'] ?? '').toString(),
      name: (map['name'] ?? 'voice.m4a').toString(),
      size: map['size'] is num ? (map['size'] as num).toInt() : 0,
      mime: (map['mime'] ?? 'audio/mp4').toString(),
      durationSecs: map['durationSecs'] is num
          ? (map['durationSecs'] as num).toDouble()
          : 0,
      waveform: (map['waveform'] ?? 'AA').toString(),
    );
  }
}

/// Live recording metering sample emitted at ~20 Hz while recording.
class VoiceRecordingTick {
  const VoiceRecordingTick({
    required this.durationSecs,
    required this.level,
    required this.bars,
  });

  final double durationSecs;
  final double level;
  final List<double> bars;
}

/// Live audio playback progress emitted by `AVAudioPlayer`.
class AudioPlaybackState {
  const AudioPlaybackState({
    required this.key,
    required this.playing,
    required this.positionSecs,
    required this.durationSecs,
  });

  final String key;
  final bool playing;
  final double positionSecs;
  final double durationSecs;

  factory AudioPlaybackState.fromMap(Map<dynamic, dynamic> map) {
    return AudioPlaybackState(
      key: (map['key'] ?? '').toString(),
      playing: map['playing'] == true,
      positionSecs: map['positionSecs'] is num
          ? (map['positionSecs'] as num).toDouble()
          : 0,
      durationSecs: map['durationSecs'] is num
          ? (map['durationSecs'] as num).toDouble()
          : 0,
    );
  }
}

/// Encodes normalized `[0.0, 1.0]` amplitude samples into Yapin's URL-safe
/// unpadded base64 waveform string (`^[A-Za-z0-9_-]{1,64}$`).
String encodeWaveform(List<double> levels, {int maxBars = 36}) {
  if (levels.isEmpty) {
    return base64Url.encode(List<int>.filled(8, 24)).replaceAll('=', '');
  }
  final target = math.min(maxBars, 48); // 48 bytes -> 64 base64 chars max
  final sampled = <int>[];
  if (levels.length <= target) {
    for (final v in levels) {
      sampled.add((v.clamp(0.0, 1.0) * 255).round().clamp(0, 255));
    }
  } else {
    final step = levels.length / target;
    for (var i = 0; i < target; i++) {
      final start = (i * step).floor();
      final end = math.min(levels.length, ((i + 1) * step).ceil());
      var peak = 0.0;
      for (var j = start; j < end; j++) {
        if (levels[j] > peak) peak = levels[j];
      }
      sampled.add((peak.clamp(0.0, 1.0) * 255).round().clamp(0, 255));
    }
  }
  return base64Url.encode(Uint8List.fromList(sampled)).replaceAll('=', '');
}

/// Decodes a URL-safe unpadded base64 waveform string into [targetBars]
/// normalized `[0.08, 1.0]` bar heights.
List<double> decodeWaveform(String? raw, {int targetBars = 36}) {
  if (raw == null || raw.isEmpty) {
    return List<double>.generate(
      targetBars,
      (i) => 0.18 + 0.52 * (math.sin(i * 0.55).abs()),
    );
  }
  try {
    final normalized = raw.replaceAll('-', '+').replaceAll('_', '/');
    final padLen = (4 - normalized.length % 4) % 4;
    final bytes = base64.decode(normalized + ('=' * padLen));
    if (bytes.isEmpty) {
      return List<double>.filled(targetBars, 0.25);
    }
    return List<double>.generate(targetBars, (i) {
      final idx = ((i * bytes.length) / targetBars).floor().clamp(
        0,
        bytes.length - 1,
      );
      final value = bytes[idx] / 255.0;
      return value.clamp(0.08, 1.0);
    });
  } on Object {
    return List<double>.filled(targetBars, 0.25);
  }
}

/// MethodChannel bridge for native macOS file picking, saving, drag-and-drop,
/// voice recording, and audio playback (`dev.piko/media`).
class NativeMediaBridge {
  NativeMediaBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('dev.piko/media') {
    _channel.setMethodCallHandler(_handleCallback);
  }

  final MethodChannel _channel;
  final StreamController<bool> _dragActiveCtrl =
      StreamController<bool>.broadcast();
  final StreamController<List<PickedLocalFile>> _filesDroppedCtrl =
      StreamController<List<PickedLocalFile>>.broadcast();
  final StreamController<VoiceRecordingTick> _recordingTickCtrl =
      StreamController<VoiceRecordingTick>.broadcast();
  final StreamController<AudioPlaybackState> _playbackCtrl =
      StreamController<AudioPlaybackState>.broadcast();

  Stream<bool> get onDragActive => _dragActiveCtrl.stream;
  Stream<List<PickedLocalFile>> get onFilesDropped => _filesDroppedCtrl.stream;
  Stream<VoiceRecordingTick> get onRecordingTick => _recordingTickCtrl.stream;
  Stream<AudioPlaybackState> get onPlaybackState => _playbackCtrl.stream;

  Future<dynamic> _handleCallback(MethodCall call) async {
    switch (call.method) {
      case 'onDragStateChanged':
        final active = call.arguments == true;
        if (!_dragActiveCtrl.isClosed) _dragActiveCtrl.add(active);
      case 'onFilesDropped':
        final raw = call.arguments;
        if (raw is List && !_filesDroppedCtrl.isClosed) {
          final files = raw
              .whereType<Map>()
              .map(PickedLocalFile.fromMap)
              .where((f) => f.path.isNotEmpty)
              .toList();
          if (files.isNotEmpty) _filesDroppedCtrl.add(files);
        }
      case 'onRecordingTick':
        final args = call.arguments;
        if (args is Map && !_recordingTickCtrl.isClosed) {
          final rawBars = args['bars'];
          final bars = rawBars is List
              ? rawBars
                    .whereType<num>()
                    .map((v) => v.toDouble().clamp(0.0, 1.0))
                    .toList()
              : const <double>[];
          _recordingTickCtrl.add(
            VoiceRecordingTick(
              durationSecs: args['durationSecs'] is num
                  ? (args['durationSecs'] as num).toDouble()
                  : 0,
              level: args['level'] is num
                  ? (args['level'] as num).toDouble().clamp(0.0, 1.0)
                  : 0,
              bars: bars,
            ),
          );
        }
      case 'onPlaybackState':
        final args = call.arguments;
        if (args is Map && !_playbackCtrl.isClosed) {
          _playbackCtrl.add(AudioPlaybackState.fromMap(args));
        }
    }
  }

  Future<List<PickedLocalFile>> pickFiles({bool allowMultiple = false}) async {
    try {
      final raw = await _channel.invokeMethod<dynamic>(
        'pickFiles',
        <String, dynamic>{'allowMultiple': allowMultiple},
      );
      if (raw is List) {
        return raw
            .whereType<Map>()
            .map(PickedLocalFile.fromMap)
            .where((f) => f.path.isNotEmpty)
            .toList();
      }
      return const <PickedLocalFile>[];
    } on MissingPluginException {
      return const <PickedLocalFile>[];
    }
  }

  Future<String?> saveFile({
    required String suggestedName,
    required Uint8List bytes,
  }) async {
    try {
      return await _channel.invokeMethod<String>('saveFile', <String, dynamic>{
        'suggestedName': suggestedName,
        'bytes': bytes,
      });
    } on MissingPluginException {
      return null;
    }
  }

  /// Copies a file already streamed to disk without loading it into Dart.
  /// Returns `null` when the native bridge or platform does not support it.
  Future<String?> saveFileFromPath({
    required String suggestedName,
    required String path,
  }) async {
    try {
      return await _channel.invokeMethod<String>(
        'saveFileFromPath',
        <String, dynamic>{'suggestedName': suggestedName, 'path': path},
      );
    } on MissingPluginException {
      return null;
    }
  }

  Future<bool> startVoiceRecording() async {
    try {
      final ok = await _channel.invokeMethod<bool>('startVoiceRecording');
      return ok == true;
    } on MissingPluginException {
      return false;
    }
  }

  Future<RecordedVoiceClip?> stopVoiceRecording() async {
    try {
      final raw = await _channel.invokeMethod<dynamic>('stopVoiceRecording');
      if (raw is Map) {
        return RecordedVoiceClip.fromMap(raw);
      }
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> cancelVoiceRecording() async {
    try {
      await _channel.invokeMethod<void>('cancelVoiceRecording');
    } on MissingPluginException {
      // No-op on unsupported platforms.
    }
  }

  Future<void> playAudio({required String key, required String url}) async {
    try {
      await _channel.invokeMethod<void>('playAudio', <String, dynamic>{
        'key': key,
        'url': url,
      });
    } on MissingPluginException {
      // No-op on unsupported platforms.
    }
  }

  Future<void> pauseAudio() async {
    try {
      await _channel.invokeMethod<void>('pauseAudio');
    } on MissingPluginException {
      // No-op on unsupported platforms.
    }
  }

  Future<void> seekAudio(double seconds) async {
    try {
      await _channel.invokeMethod<void>('seekAudio', <String, dynamic>{
        'seconds': seconds,
      });
    } on MissingPluginException {
      // No-op on unsupported platforms.
    }
  }

  void dispose() {
    _channel.setMethodCallHandler(null);
    _dragActiveCtrl.close();
    _filesDroppedCtrl.close();
    _recordingTickCtrl.close();
    _playbackCtrl.close();
  }
}

final nativeMediaBridgeProvider = Provider<NativeMediaBridge>((ref) {
  final bridge = NativeMediaBridge();
  ref.onDispose(bridge.dispose);
  return bridge;
});
