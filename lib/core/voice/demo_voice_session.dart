import '../network/yapin_voice_api.dart';
import 'voice_audio_preferences.dart';
import 'voice_session.dart';

class DemoVoiceSession implements VoiceSession {
  bool _microphoneActive = false;
  bool _cameraActive = false;
  bool _screenShareActive = false;

  @override
  Stream<VoiceMediaEvent> get events => const Stream.empty();

  @override
  bool get canSpeak => true;

  @override
  bool get microphoneActive => _microphoneActive;

  @override
  bool get cameraActive => _cameraActive;

  @override
  bool get screenShareActive => _screenShareActive;

  @override
  Future<void> connect(
    YapinVoiceTicket ticket, {
    required bool deafened,
    required bool microphoneEnabled,
    required String inputId,
    required String outputId,
  }) async {
    _microphoneActive = microphoneEnabled && !deafened;
  }

  @override
  Future<void> setAudioPreferences(VoiceAudioPreferences preferences) async {}

  @override
  Future<void> setMicrophone(bool enabled) async {
    _microphoneActive = enabled;
  }

  @override
  Future<void> setDeafened(bool deafened) async {}

  @override
  Future<void> setCamera(bool enabled) async {
    _cameraActive = enabled;
  }

  @override
  Future<List<VoiceScreenShareSource>> listScreenShareSources() async =>
      const <VoiceScreenShareSource>[
        VoiceScreenShareSource(
          id: 'demo-screen-1',
          name: 'Built-in Display',
          kind: VoiceScreenShareSourceKind.screen,
          width: 1920,
          height: 1080,
        ),
        VoiceScreenShareSource(
          id: 'demo-window-1',
          name: 'Piko',
          appName: 'Piko',
          kind: VoiceScreenShareSourceKind.window,
          width: 1280,
          height: 800,
        ),
        VoiceScreenShareSource(
          id: 'demo-window-2',
          name: 'Browser',
          appName: 'Browser',
          kind: VoiceScreenShareSourceKind.window,
          width: 1440,
          height: 900,
        ),
      ];

  @override
  Future<void> setScreenShare(
    bool enabled, {
    VoiceScreenShareOptions? options,
  }) async {
    _screenShareActive = enabled;
  }

  @override
  Future<void> setDevice({required bool input, required String id}) async {}

  @override
  Future<void> close() async {
    _microphoneActive = false;
    _cameraActive = false;
    _screenShareActive = false;
  }
}
