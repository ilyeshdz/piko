import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Native features that require access to WebRTC's capture stage or a local player.
abstract final class VoiceAudioBridge {
  static const _channel = MethodChannel('dev.piko/voice-audio');

  static bool get supportsInputGain =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

  static Future<void> setInputGain(double gain) async {
    if (!supportsInputGain) return;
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
    if (!supportsInputGain) return false;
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

  static Future<void> stopMicTestRecording() =>
      _channel.invokeMethod<void>('stopMicTestRecording');

  static Future<void> playTestSample(Uint8List wav) =>
      _channel.invokeMethod<void>('playTestSample', wav);

  static Future<void> stopTestSample() async {
    try {
      await _channel.invokeMethod<void>('stopTestSample');
    } on MissingPluginException {
      // This platform does not have a sample player.
    }
  }
}
