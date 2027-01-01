import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

typedef NativeVoiceDeviceEntry = ({String id, String label});
typedef NativeVoiceDeviceList = ({
  List<NativeVoiceDeviceEntry> microphones,
  List<NativeVoiceDeviceEntry> speakers,
  String? defaultMicrophone,
  String? defaultSpeaker,
});

/// Native features that require access to WebRTC's capture stage, CoreAudio
/// routing, a low-latency local mic monitor, or desktop capture metadata.
abstract final class VoiceAudioBridge {
  static const _channel = MethodChannel('dev.piko/voice-audio');
  static final _devicesChanged = StreamController<void>.broadcast();
  static final _micTestLevels = StreamController<double>.broadcast();
  static bool _handlerRegistered = false;

  static bool get isMacOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

  static bool get supportsInputGain => isMacOS;

  static void _ensureHandler() {
    if (_handlerRegistered || !isMacOS) return;
    _handlerRegistered = true;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onDevicesChanged':
          if (!_devicesChanged.isClosed) _devicesChanged.add(null);
        case 'onMicTestLevel':
          final value = call.arguments;
          if (value is num && !_micTestLevels.isClosed) {
            _micTestLevels.add(value.toDouble().clamp(0.0, 1.0));
          }
      }
      return null;
    });
  }

  static Stream<void> get onDevicesChanged {
    _ensureHandler();
    return _devicesChanged.stream;
  }

  static Stream<double> get onMicTestLevel {
    _ensureHandler();
    return _micTestLevels.stream;
  }

  static Future<bool> ensureMicrophonePermission() async {
    if (!isMacOS) return true;
    _ensureHandler();
    try {
      return await _channel.invokeMethod<bool>('ensureMicrophonePermission') ??
          false;
    } on MissingPluginException {
      return true;
    }
  }

  static Future<NativeVoiceDeviceList?> listDevices() async {
    if (!isMacOS) return null;
    _ensureHandler();
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>(
        'listDevices',
      );
      if (raw == null) return null;
      List<NativeVoiceDeviceEntry> parse(Object? value) {
        if (value is! List) return const <NativeVoiceDeviceEntry>[];
        final entries = <NativeVoiceDeviceEntry>[];
        final ids = <String>{};
        for (final item in value) {
          if (item is! Map) continue;
          final id = item['id'];
          final label = item['label'];
          if (id is! String || id.isEmpty || !ids.add(id)) continue;
          final trimmed = label is String ? label.trim() : '';
          entries.add((
            id: id,
            label: trimmed.isEmpty ? 'Device ${entries.length + 1}' : trimmed,
          ));
        }
        return entries;
      }

      final defaultMic = raw['defaultMicrophone'] as String?;
      final defaultSpeaker = raw['defaultSpeaker'] as String?;
      return (
        microphones: parse(raw['microphones']),
        speakers: parse(raw['speakers']),
        defaultMicrophone: (defaultMic != null && defaultMic.trim().isNotEmpty)
            ? defaultMic.trim()
            : null,
        defaultSpeaker:
            (defaultSpeaker != null && defaultSpeaker.trim().isNotEmpty)
            ? defaultSpeaker.trim()
            : null,
      );
    } on MissingPluginException {
      return null;
    }
  }

  static Future<void> setInputGain(double gain) async {
    if (!supportsInputGain) return;
    _ensureHandler();
    try {
      await _channel.invokeMethod<void>('setInputGain', gain);
    } on MissingPluginException {
      // The Flutter test host does not load native plugins.
    }
  }

  static Future<bool> switchDevice({
    required bool input,
    required String id,
  }) async {
    if (!isMacOS) return false;
    _ensureHandler();
    try {
      return await _channel.invokeMethod<bool>('switchDevice', {
            'input': input,
            'id': id,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<void> startMicTest({
    required String inputId,
    required String outputId,
    required double inputGain,
    required double outputGain,
    required bool loopback,
  }) async {
    if (!isMacOS) return;
    _ensureHandler();
    try {
      await _channel.invokeMethod<void>('startMicTest', {
        'inputId': inputId,
        'outputId': outputId,
        'inputGain': inputGain,
        'outputGain': outputGain,
        'loopback': loopback,
      });
    } on MissingPluginException {
      // No native mic tester on this host.
    }
  }

  static Future<void> updateMicTest({
    required double inputGain,
    required double outputGain,
    required bool loopback,
  }) async {
    if (!isMacOS) return;
    _ensureHandler();
    try {
      await _channel.invokeMethod<void>('updateMicTest', {
        'inputGain': inputGain,
        'outputGain': outputGain,
        'loopback': loopback,
      });
    } on MissingPluginException {
      // No native mic tester on this host.
    }
  }

  static Future<void> stopMicTest() async {
    if (!isMacOS) return;
    _ensureHandler();
    try {
      await _channel.invokeMethod<void>('stopMicTest');
    } on MissingPluginException {
      // No native mic tester on this host.
    }
  }

  static Future<List<Map<String, Object?>>?> enrichDesktopSources(
    List<Map<String, Object?>> rawSources,
  ) async {
    if (!isMacOS) return null;
    _ensureHandler();
    try {
      final result = await _channel.invokeListMethod<Object?>(
        'enrichDesktopSources',
        rawSources,
      );
      if (result == null) return null;
      return [
        for (final item in result)
          if (item is Map)
            {for (final entry in item.entries) '${entry.key}': entry.value},
      ];
    } on MissingPluginException {
      return null;
    }
  }
}
