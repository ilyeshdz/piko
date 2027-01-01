import 'package:flutter/widgets.dart';

import '../network/yapin_voice_api.dart';
import 'voice_audio_preferences.dart';

enum VoiceMediaStatus { reconnecting, connected, disconnected }

typedef VoiceDevice = ({String id, String label});
typedef VoiceDevices = ({
  List<VoiceDevice> microphones,
  List<VoiceDevice> speakers,
});

/// A renderable video publication owned by a call participant.
abstract interface class VoiceVideoTrack {
  /// Participant identity that publishes this track.
  String get participantId;

  /// Stable identifier for the underlying publication.
  String get trackId;

  /// Builds the live video surface for this track.
  Widget buildView({
    Key? key,
    BoxFit fit = BoxFit.contain,
    bool mirror = false,
  });
}

class VoiceMediaEvent {
  const VoiceMediaEvent({
    this.status,
    this.speakers,
    this.canSpeak,
    this.retry = false,
    this.message,
    this.screenShares,
  });

  final VoiceMediaStatus? status;
  final Set<String>? speakers;
  final bool? canSpeak;
  final bool retry;
  final String? message;

  /// Current screen-share video tracks keyed by participant identity.
  ///
  /// `null` leaves the previously reported tracks unchanged.
  final Map<String, VoiceVideoTrack>? screenShares;
}

abstract interface class VoiceSession {
  Stream<VoiceMediaEvent> get events;
  bool get canSpeak;
  bool get microphoneActive;
  bool get cameraActive;
  bool get screenShareActive;

  Future<void> connect(
    YapinVoiceTicket ticket, {
    required bool deafened,
    required bool microphoneEnabled,
    required String inputId,
    required String outputId,
  });
  Future<void> setAudioPreferences(VoiceAudioPreferences preferences);
  Future<void> setMicrophone(bool enabled);
  Future<void> setDeafened(bool deafened);
  Future<void> setCamera(bool enabled);
  Future<void> setScreenShare(bool enabled);
  Future<void> setDevice({required bool input, required String id});
  Future<void> close();
}

abstract interface class VoiceRepository {
  VoiceSession createVoiceSession();
  Future<YapinVoiceTicket> requestVoiceTicket(
    String channelId, {
    Uri? lostServer,
  });
  bool sendVoicePresence({
    required String serverId,
    required String? channelId,
    required bool muted,
    required bool deafened,
  });
}
