import 'package:flutter/widgets.dart';

import '../network/yapin_voice_api.dart';
import 'voice_audio_preferences.dart';
import 'voice_screen_share_options.dart';

export 'voice_screen_share_options.dart';

enum VoiceMediaStatus { reconnecting, connected, disconnected }

typedef VoiceDevice = ({String id, String label});
typedef VoiceDevices = ({
  List<VoiceDevice> microphones,
  List<VoiceDevice> speakers,
  String? defaultMicrophone,
  String? defaultSpeaker,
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
    WidgetBuilder? placeholderBuilder,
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
    this.cameras,
    this.microphoneActive,
    this.cameraActive,
    this.screenShareActive,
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

  /// Current camera video tracks keyed by participant identity.
  ///
  /// `null` leaves the previously reported tracks unchanged.
  final Map<String, VoiceVideoTrack>? cameras;

  /// Authoritative local track state when changed outside a direct toggle.
  final bool? microphoneActive;
  final bool? cameraActive;
  final bool? screenShareActive;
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
  Future<List<VoiceScreenShareSource>> listScreenShareSources();
  Future<void> setScreenShare(
    bool enabled, {
    VoiceScreenShareOptions? options,
  });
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
    bool sharing = false,
  });
}
