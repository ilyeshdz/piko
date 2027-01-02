import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Minimal macOS platform hooks for capabilities that `livekit_client` and
/// `flutter_webrtc` do not expose directly or safely in Dart:
/// - off-main-thread audio device switching (avoids macOS UI freezes in `flutter_webrtc`)
/// - capture-stage microphone gain
/// - standalone local microphone level monitor (without a PeerConnection)
/// - desktop screen-share thumbnail JPEG conversion & window metadata
abstract final class VoiceAudioBridge {
  static const _channel = MethodChannel('dev.piko/voice-audio');
  static final _micTestLevels = StreamController<double>.broadcast();
  static bool _handlerRegistered = false;

  static bool get isMacOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

  static bool get supportsInputGain => isMacOS;

  static void _ensureHandler() {
    if (_handlerRegistered || !isMacOS) return;
    _handlerRegistered = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onMicTestLevel') {
        final value = call.arguments;
        if (value is num && !_micTestLevels.isClosed) {
          _micTestLevels.add(value.toDouble().clamp(0.0, 1.0));
        }
      }
      return null;
    });
  }

  static Stream<double> get onMicTestLevel {
    _ensureHandler();
    return _micTestLevels.stream;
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

  /// Switches the WebRTC audio device on a background queue on macOS.
  ///
  /// `flutter_webrtc` 1.8.0 runs `selectAudioInput`/`selectAudioOutput`
  /// synchronously on the main thread on macOS, freezing the Flutter UI while
  /// CoreAudio/AVAudioEngine reconfigures.
  static Future<void> switchDevice({
    required bool input,
    required String id,
  }) async {
    if (!isMacOS) return;
    _ensureHandler();
    try {
      await _channel.invokeMethod<void>('switchDevice', {
        'input': input,
        'id': id,
      });
    } on MissingPluginException {
      // The Flutter test host does not load native plugins.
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

  /// Lists macOS screens and windows natively via ScreenCaptureKit with
  /// strictly aspect-fit JPEG thumbnails, avoiding `flutter_webrtc`'s
  /// `RTCDesktopMediaList` recreation and uncompressed TIFF resizing bug.
  /// Returns `null` when unavailable (non-macOS, macOS < 14, or tests).
  static Future<List<Map<String, Object?>>?> listDesktopSources() async {
    if (!isMacOS) return null;
    _ensureHandler();
    try {
      final result = await _channel.invokeListMethod<Object?>(
        'listDesktopSources',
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
