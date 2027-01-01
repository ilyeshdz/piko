import '../network/yapin_voice_api.dart';
import 'voice_audio_preferences.dart';
import 'voice_session.dart';

class DemoVoiceSession implements VoiceSession {
  @override
  Stream<VoiceMediaEvent> get events => const Stream.empty();

  @override
  bool get canSpeak => true;

  @override
  Future<void> connect(
    YapinVoiceTicket ticket, {
    required bool deafened,
    required String inputId,
    required String outputId,
  }) async {}

  @override
  Future<void> setAudioPreferences(VoiceAudioPreferences preferences) async {}

  @override
  Future<void> setMicrophone(bool enabled) async {}

  @override
  Future<void> setDeafened(bool deafened) async {}

  @override
  Future<void> setDevice({required bool input, required String id}) async {}

  @override
  Future<void> close() async {}
}
