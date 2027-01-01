import '../platform/voice_audio_bridge.dart';
import 'voice_audio_preferences.dart';

/// Streams live microphone level updates and optional low-latency loopback
/// without joining a WebRTC call.
abstract interface class VoiceMicTestRunner {
  Stream<double> get levels;

  Future<void> start({
    required String inputId,
    required String outputId,
    required VoiceAudioPreferences preferences,
  });

  Future<void> update({required VoiceAudioPreferences preferences});

  Future<void> stop();
}

class NativeVoiceMicTestRunner implements VoiceMicTestRunner {
  @override
  Stream<double> get levels => VoiceAudioBridge.onMicTestLevel;

  @override
  Future<void> start({
    required String inputId,
    required String outputId,
    required VoiceAudioPreferences preferences,
  }) => VoiceAudioBridge.startMicTest(
    inputId: inputId,
    outputId: outputId,
    inputGain: preferences.inputVolume / 100,
    outputGain: preferences.outputVolume / 100,
    loopback: preferences.playTestBack,
  );

  @override
  Future<void> update({required VoiceAudioPreferences preferences}) =>
      VoiceAudioBridge.updateMicTest(
        inputGain: preferences.inputVolume / 100,
        outputGain: preferences.outputVolume / 100,
        loopback: preferences.playTestBack,
      );

  @override
  Future<void> stop() => VoiceAudioBridge.stopMicTest();
}
