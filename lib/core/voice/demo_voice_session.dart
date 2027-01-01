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
  Future<void> setScreenShare(bool enabled) async {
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
