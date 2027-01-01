import 'package:livekit_client/livekit_client.dart' as lk;

import 'voice_audio_preferences.dart';

lk.AudioCaptureOptions voiceCaptureOptions(
  VoiceAudioPreferences preferences, {
  required String inputId,
}) => lk.AudioCaptureOptions(
  deviceId: inputId.isEmpty ? null : inputId,
  echoCancellation: preferences.useEchoCancellation,
  noiseSuppression: preferences.useNoiseSuppression,
  autoGainControl: preferences.useAutomaticGain,
  voiceIsolation: preferences.useNoiseSuppression,
  typingNoiseDetection: preferences.useNoiseSuppression,
  // Keep capture warm while muted so unmute is immediate and silent.
  stopAudioCaptureOnMute: false,
);
