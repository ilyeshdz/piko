import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:livekit_client/livekit_client.dart' as lk;

import '../network/yapin_http_client.dart';
import '../network/yapin_voice_api.dart';
import '../platform/voice_audio_bridge.dart';
import 'voice_audio_preferences.dart';
import 'voice_capture_options.dart';
import 'voice_session.dart';
import 'yapin_voice_keys.dart';

class LiveKitVoiceSession implements VoiceSession {
  static Future<VoiceDevices> devices() async {
    final devices = await lk.Hardware.instance.enumerateDevices();
    List<VoiceDevice> list(String kind) {
      final result = <VoiceDevice>[];
      final ids = <String>{};
      for (final device in devices.where((device) => device.kind == kind)) {
        if (device.deviceId.isEmpty || !ids.add(device.deviceId)) continue;
        final label = device.label.trim();
        result.add((
          id: device.deviceId,
          label: label.isEmpty ? 'Device ${result.length + 1}' : label,
        ));
      }
      return result;
    }

    return (microphones: list('audioinput'), speakers: list('audiooutput'));
  }

  final _events = StreamController<VoiceMediaEvent>.broadcast();
  final _sentKeys = <String, (String, int)>{};
  final _receivedKeys = <String, String>{};
  final _lastKeyRequest = <String, DateTime>{};
  late final YapinVoiceKeys _exchange;
  Uint8List? _key;
  int _keyIndex = 0;
  lk.BaseKeyProvider? _keyProvider;
  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _listener;
  Timer? _rotateTimer;
  Timer? _activateTimer;
  bool _closed = false;
  bool _deafened = false;
  bool _listenOnly = false;
  bool _ready = false;
  String _inputId = '';
  Future<void>? _inputChange;
  bool _microphoneRequested = false;
  VoiceAudioPreferences _audioPreferences = const VoiceAudioPreferences();
  final _appliedVolumes = <lk.RemoteAudioTrack, double>{};
  Timer? _normalizationTick;

  @override
  Stream<VoiceMediaEvent> get events => _events.stream;

  @override
  bool get canSpeak =>
      !_listenOnly &&
      (_room?.localParticipant?.permissions.canPublish ?? false);

  @override
  Future<void> connect(
    YapinVoiceTicket ticket, {
    required bool deafened,
    required String inputId,
    required String outputId,
  }) async {
    if (ticket.usesCloudflare || !ticket.encrypted) {
      throw const YapinApiException(
        'This voice server uses an unsupported media configuration.',
      );
    }
    _deafened = deafened;
    _inputId = inputId;
    if (inputId.isNotEmpty) {
      try {
        final inputs = await lk.Hardware.instance.audioInputs();
        if (_closed) return;
        if (!inputs.any((device) => device.deviceId == inputId)) {
          _inputId = '';
          _emit(
            const VoiceMediaEvent(
              message: 'The saved microphone is unavailable. Using the system input.',
            ),
          );
        }
      } on Object {
        // Device enumeration may be unavailable until capture is requested.
      }
    }
    if (_closed) return;
    _listenOnly = ticket.serverMuted || ticket.stage == 'listener';
    _exchange = await YapinVoiceKeys.generate();
    if (_closed) return;
    _key = YapinVoiceKeys.randomBytes(YapinVoiceKeys.keyLength);
    final options = rtc.KeyProviderOptions(
      sharedKey: false,
      ratchetSalt: Uint8List.fromList(lk.defaultRatchetSalt.codeUnits),
      uncryptedMagicBytes: Uint8List(0),
      ratchetWindowSize: 0,
      failureTolerance: 10,
      keyRingSize: YapinVoiceKeys.slotCount,
      discardFrameWhenCryptorNotReady: true,
      keyDerivationAlgorithm: rtc.KeyDerivationAlgorithm.kHKDF,
    );
    final nativeProvider = await rtc.frameCryptorFactory
        .createDefaultKeyProvider(options);
    if (_closed) {
      await nativeProvider.dispose();
      return;
    }
    final provider = _keyProvider = lk.BaseKeyProvider(nativeProvider, options);
    final room = _room = lk.Room(
      roomOptions: lk.RoomOptions(
        // Yapin encrypts the key envelope itself. The reliable data channel
        // carrying it must remain available before any media key is installed.
        // ignore: deprecated_member_use
        e2eeOptions: lk.E2EEOptions(keyProvider: provider),
        defaultAudioPublishOptions: const lk.AudioPublishOptions(
          encoding: lk.AudioEncoding.presetMusic,
          dtx: true,
          red: true,
        ),
      ),
    );
    _listener = room.createListener()
      ..on<lk.DataReceivedEvent>((event) => unawaited(_receiveKey(event)))
      ..on<lk.ParticipantConnectedEvent>(
        (event) => unawaited(_sendKey(event.participant)),
      )
      ..on<lk.ParticipantAttributesChanged>((event) {
        final participant = event.participant;
        if (participant is lk.RemoteParticipant) {
          unawaited(_refreshPeer(participant));
        }
      })
      ..on<lk.ParticipantDisconnectedEvent>((event) {
        final id = event.participant.identity;
        _sentKeys.remove(id);
        _receivedKeys.remove(id);
        _lastKeyRequest.remove(id);
        _rotateTimer?.cancel();
        _rotateTimer = Timer(const Duration(milliseconds: 500), _rotateKey);
      })
      ..on<lk.TrackPublishedEvent>(
        (event) => unawaited(_refreshPeer(event.participant)),
      )
      ..on<lk.TrackSubscribedEvent>((event) {
        final track = event.track;
        if (track is lk.RemoteAudioTrack) {
          track.mediaStreamTrack.enabled =
              !_deafened &&
              event.publication.encryptionType != lk.EncryptionType.kNone &&
              _hasPeerKey(event.participant);
          unawaited(
            _applyPlaybackVolume(
              event.participant,
              event.publication.source,
              track,
            ),
          );
        }
      })
      ..on<lk.TrackUnsubscribedEvent>((event) {
        final track = event.track;
        if (track is lk.RemoteAudioTrack) _appliedVolumes.remove(track);
      })
      ..on<lk.ActiveSpeakersChangedEvent>((event) {
        if (_audioPreferences.normalizeVoices) {
          _normalizationTick ??= Timer(const Duration(milliseconds: 350), () {
            _normalizationTick = null;
            unawaited(_updatePlaybackVolumes());
          });
        }
        _emit(
          VoiceMediaEvent(
            speakers: {for (final p in event.speakers) p.identity},
          ),
        );
      })
      ..on<lk.ReconnectingEvent>((_) {
        _emit(
          const VoiceMediaEvent(
            status: VoiceMediaStatus.reconnecting,
            speakers: {},
          ),
        );
      })
      ..on<lk.RoomReconnectedEvent>((_) => unawaited(_resume()))
      ..on<lk.RoomDisconnectedEvent>(_onDisconnected)
      ..on<lk.RoomMovedEvent>((_) {
        _emit(
          const VoiceMediaEvent(
            status: VoiceMediaStatus.disconnected,
            message: 'A moderator moved the call. Select a voice channel to join again.',
          ),
        );
      })
      ..on<lk.ParticipantPermissionsUpdatedEvent>((event) {
        if (event.participant is lk.LocalParticipant) {
          _emit(VoiceMediaEvent(canSpeak: canSpeak));
        }
      })
      ..on<lk.TrackE2EEStateEvent>((event) {
        final peer = event.participant;
        if (peer is lk.RemoteParticipant &&
            (event.state == lk.E2EEState.kMissingKey ||
                event.state == lk.E2EEState.kDecryptionFailed)) {
          _requestKey(peer);
        }
      });
    await room.connect(
      ticket.url.toString(),
      ticket.token,
      connectOptions: const lk.ConnectOptions(
        autoSubscribe: false,
        singlePeerConnection: true,
      ),
    );
    if (_closed) return;
    final local = room.localParticipant!;
    await provider.setRawKey(
      _key!,
      participantId: local.identity,
      keyIndex: _keyIndex,
    );
    if (_closed) return;
    await local.setAttributes({
      'e2ee': _exchange.publicKey,
      if (_deafened) 'deafened': '1',
    });
    if (_closed) return;
    if (outputId.isNotEmpty) {
      try {
        await setDevice(input: false, id: outputId);
      } on Object {
        _emit(
          const VoiceMediaEvent(
            message:
                'The saved speakers are unavailable. Using the system output.',
          ),
        );
      }
    }
    if (_closed) return;
    _ready = true;
    for (final peer in room.remoteParticipants.values) {
      unawaited(_refreshPeer(peer));
    }
  }

  void _emit(VoiceMediaEvent event) {
    if (!_closed) _events.add(event);
  }

  void _onDisconnected(lk.RoomDisconnectedEvent event) {
    if (!_ready) return;
    final (retry, message) = switch (event.reason) {
      lk.DisconnectReason.duplicateIdentity => (
        false,
        'You joined voice on another device.',
      ),
      lk.DisconnectReason.participantRemoved => (
        false,
        'A moderator removed you from voice.',
      ),
      lk.DisconnectReason.roomClosed ||
      lk.DisconnectReason.roomDeleted => (false, 'The voice room closed.'),
      lk.DisconnectReason.clientInitiated => (false, null),
      _ => (true, 'The voice connection dropped.'),
    };
    _emit(
      VoiceMediaEvent(
        status: VoiceMediaStatus.disconnected,
        retry: retry,
        message: message,
      ),
    );
  }

  bool _hasPeerKey(lk.RemoteParticipant peer) {
    final received = _receivedKeys[peer.identity];
    final advertised = peer.attributes['e2ee'];
    return received != null && (advertised == null || advertised == received);
  }

  Future<void> _refreshPeer(lk.RemoteParticipant peer) async {
    await _updateSubscriptions(peer);
    await _sendKey(peer);
  }

  Future<void> _updateSubscriptions(lk.RemoteParticipant peer) async {
    if (_closed) return;
    for (final publication in peer.audioTrackPublications) {
      final allowed =
          _hasPeerKey(peer) &&
          publication.encryptionType != lk.EncryptionType.kNone;
      final track = publication.track?.mediaStreamTrack;
      final audible = allowed && !_deafened;
      if (track != null && track.enabled != audible) track.enabled = audible;
      try {
        if (audible && !publication.subscribed) await publication.subscribe();
        if (!allowed && publication.subscribed) await publication.unsubscribe();
      } on Object {
        // LiveKit restores subscriptions after reconnect.
      }
      if (_closed) return;
    }
  }

  Future<void> _receiveKey(lk.DataReceivedEvent event) async {
    if (_closed ||
        event.topic != YapinVoiceKeys.topic ||
        event.data.length > 1024) {
      return;
    }
    final peer = event.participant;
    final local = _room?.localParticipant;
    if (peer == null || local == null) return;
    try {
      final advertisedKey = peer.attributes['e2ee'];
      final envelope = await _exchange.unwrapInBackground(
        event.data,
        from: peer.identity,
        to: local.identity,
        advertisedKey: advertisedKey,
      );
      if (_closed ||
          _room?.remoteParticipants[peer.identity] != peer ||
          (peer.attributes['e2ee'] != null &&
              peer.attributes['e2ee'] != envelope.peerKey)) {
        return;
      }
      await _keyProvider!.setRawKey(
        envelope.key,
        participantId: peer.identity,
        keyIndex: envelope.index,
      );
      if (_closed || _room?.remoteParticipants[peer.identity] != peer) return;
      _receivedKeys[peer.identity] = envelope.peerKey;
      if (envelope.resend) _sentKeys.remove(peer.identity);
      await _updateSubscriptions(peer);
      await _sendKey(peer, fallbackKey: envelope.peerKey);
    } on Object {
      // Invalid or stale peer envelopes never install a usable media key.
    }
  }

  Future<void> _sendKey(
    lk.RemoteParticipant peer, {
    String? fallbackKey,
    bool request = false,
  }) async {
    final local = _room?.localParticipant;
    final peerKey = peer.attributes['e2ee'] ?? fallbackKey;
    final key = _key;
    if (_closed || local == null || peerKey == null || key == null) return;
    final version = (peerKey, _keyIndex);
    if (!request && _sentKeys[peer.identity] == version) return;
    _sentKeys[peer.identity] = version;
    try {
      final data = await _exchange.wrapInBackground(
        key: key,
        index: version.$2,
        from: local.identity,
        to: peer.identity,
        peerKey: peerKey,
        resend: request,
      );
      if (_closed ||
          _sentKeys[peer.identity] != version ||
          _room?.remoteParticipants[peer.identity] != peer) {
        return;
      }
      await local.publishData(
        data,
        reliable: true,
        destinationIdentities: [peer.identity],
        topic: YapinVoiceKeys.topic,
      );
    } on Object {
      if (_sentKeys[peer.identity] == version) _sentKeys.remove(peer.identity);
    }
  }

  void _requestKey(lk.RemoteParticipant peer) {
    final now = DateTime.now();
    final last = _lastKeyRequest[peer.identity];
    if (last != null && now.difference(last) < const Duration(seconds: 5)) {
      return;
    }
    _lastKeyRequest[peer.identity] = now;
    unawaited(_sendKey(peer, request: true));
  }

  void _rotateKey() {
    final room = _room;
    final local = room?.localParticipant;
    if (_closed || room == null || local == null) return;
    final key = _key = YapinVoiceKeys.randomBytes(YapinVoiceKeys.keyLength);
    final index = _keyIndex = (_keyIndex + 1) % YapinVoiceKeys.slotCount;
    for (final peer in room.remoteParticipants.values) {
      unawaited(_sendKey(peer));
    }
    _activateTimer?.cancel();
    _activateTimer = Timer(const Duration(milliseconds: 1500), () {
      unawaited(_installLocalKey(room, local.identity, key, index));
    });
  }

  Future<void> _installLocalKey(
    lk.Room room,
    String identity,
    Uint8List key,
    int index,
  ) async {
    try {
      await _keyProvider!.setRawKey(
        key,
        participantId: identity,
        keyIndex: index,
      );
      if (_closed || index != _keyIndex) return;
      await room.e2eeManager?.setKeyIndex(index, participantIdentity: identity);
    } on Object {
      if (_closed) return;
      _emit(
        const VoiceMediaEvent(
          status: VoiceMediaStatus.disconnected,
          message: 'Voice encryption could not be refreshed.',
        ),
      );
    }
  }

  Future<void> _resume() async {
    final room = _room;
    if (_closed || room == null) return;
    try {
      await room.localParticipant?.setAttributes({
        'e2ee': _exchange.publicKey,
        'deafened': _deafened ? '1' : '',
      });
      if (_closed) return;
      _lastKeyRequest.clear();
      for (final peer in room.remoteParticipants.values) {
        _requestKey(peer);
        unawaited(_updateSubscriptions(peer));
      }
      _emit(
        VoiceMediaEvent(status: VoiceMediaStatus.connected, canSpeak: canSpeak),
      );
    } on Object {
      _emit(
        const VoiceMediaEvent(
          status: VoiceMediaStatus.disconnected,
          retry: true,
          message: 'The encrypted voice session could not be resumed.',
        ),
      );
    }
  }

  @override
  Future<void> setAudioPreferences(VoiceAudioPreferences preferences) async {
    if (_closed) return;
    final previous = _audioPreferences;
    _audioPreferences = preferences;
    if (previous.inputVolume != preferences.inputVolume) {
      await VoiceAudioBridge.setInputGain(preferences.inputVolume / 100);
    }
    if (_closed) return;
    if (previous.outputVolume != preferences.outputVolume ||
        previous.normalizeVoices != preferences.normalizeVoices) {
      await _updatePlaybackVolumes(smooth: false);
    }
    if (_closed) return;
    final track = _room?.localParticipant
        ?.getTrackPublicationBySource(lk.TrackSource.microphone)
        ?.track;
    if (track is! lk.LocalAudioTrack) return;
    final options = voiceCaptureOptions(preferences, inputId: _inputId);
    final processingChanged =
        previous.useAutomaticGain != preferences.useAutomaticGain ||
        previous.useEchoCancellation != preferences.useEchoCancellation ||
        previous.useNoiseSuppression != preferences.useNoiseSuppression;
    track.currentOptions = options;
    if (processingChanged &&
        (!track.muted || (previous.pushToTalk && track.isActive))) {
      try {
        // The SDK exposes this hook to update capture without a track restart.
        // ignore: experimental_member_use
        await track.setAudioProcessingOptions(options.processing);
      } on Object {
        _emit(
          const VoiceMediaEvent(
            message: 'Mute and unmute to apply the new microphone processing.',
          ),
        );
      }
    }
  }

  Future<void> _updatePlaybackVolumes({bool smooth = true}) async {
    final room = _room;
    if (_closed || room == null) return;
    await Future.wait([
      for (final peer in room.remoteParticipants.values)
        for (final publication in peer.audioTrackPublications)
          if (publication.track case final lk.RemoteAudioTrack track)
            _applyPlaybackVolume(
              peer,
              publication.source,
              track,
              smooth: smooth,
            ),
    ]);
  }

  Future<void> _applyPlaybackVolume(
    lk.RemoteParticipant peer,
    lk.TrackSource source,
    lk.RemoteAudioTrack track, {
    bool smooth = false,
  }) async {
    if (_closed) return;
    final base = _audioPreferences.outputVolume / 100;
    final level = peer.audioLevel;
    final previous = _appliedVolumes[track];
    final normalize =
        _audioPreferences.normalizeVoices &&
        source == lk.TrackSource.microphone;
    final boost = normalize && level >= 0.015
        ? (0.12 / level).clamp(1.0, 2.0)
        : 1.0;
    final target = (base * boost).clamp(0.0, 2.0);
    final next = smooth && normalize && previous != null && base > 0
        ? (previous + (target - previous) * 0.4)
        : target;
    if (previous != null && (previous - next).abs() < 0.025 && next != 0) {
      return;
    }
    if (previous == next) return;
    _appliedVolumes[track] = next;
    try {
      await rtc.Helper.setVolume(next, track.mediaStreamTrack);
    } on Object {
      if (_appliedVolumes[track] == next) _appliedVolumes.remove(track);
    }
  }

  @override
  Future<void> setMicrophone(bool enabled) async {
    _microphoneRequested = enabled;
    final inputChange = _inputChange;
    if (enabled && inputChange != null) {
      // Opening the microphone must use the route that the device switch settled on.
      await inputChange.catchError((Object _) {});
    }
    final local = _room?.localParticipant;
    if (_closed || local == null || (enabled && !canSpeak)) return;
    if (!enabled) {
      local
              .getTrackPublicationBySource(lk.TrackSource.microphone)
              ?.track
              ?.mediaStreamTrack
              .enabled =
          false;
    }
    final options = voiceCaptureOptions(_audioPreferences, inputId: _inputId);
    if (enabled &&
        _audioPreferences.pushToTalk &&
        local.getTrackPublicationBySource(lk.TrackSource.microphone) == null) {
      if (!_microphoneRequested) return;
      final track = await lk.LocalAudioTrack.create(options);
      if (_closed || !_microphoneRequested || !canSpeak) {
        await track.dispose();
        return;
      }
      try {
        await local.publishAudioTrack(track);
      } on Object {
        await track.dispose();
        rethrow;
      }
      if (!_microphoneRequested) {
        track.mediaStreamTrack.enabled = false;
        await local.setMicrophoneEnabled(false, audioCaptureOptions: options);
        return;
      }
    } else {
      if (enabled && !_microphoneRequested) return;
      await local.setMicrophoneEnabled(enabled, audioCaptureOptions: options);
    }
    if (enabled && !_closed && !local.isMicrophoneEnabled()) {
      throw const YapinApiException('The microphone did not start.');
    }
  }

  @override
  Future<void> setDeafened(bool deafened) async {
    final room = _room;
    if (_closed || room == null) return;
    _deafened = deafened;
    if (deafened) {
      for (final peer in room.remoteParticipants.values) {
        for (final publication in peer.audioTrackPublications) {
          publication.track?.mediaStreamTrack.enabled = false;
        }
      }
    }
    await Future.wait(room.remoteParticipants.values.map(_updateSubscriptions));
    if (_closed || _deafened != deafened) return;
    final attributes = room.localParticipant?.setAttributes({
      'deafened': deafened ? '1' : '',
    });
    unawaited(
      attributes?.catchError((Object _) {
        // Playback is gated locally even while signaling is interrupted.
      }),
    );
  }

  @override
  Future<void> setDevice({required bool input, required String id}) async {
    final room = _room;
    if (_closed || room == null) return;
    final kind = input ? 'audioinput' : 'audiooutput';
    lk.MediaDevice? device;
    if (id.isEmpty) {
      final devices = await lk.Hardware.instance.enumerateDevices(type: kind);
      if (_closed) return;
      device =
          devices.where((device) => device.deviceId == 'default').firstOrNull ??
          devices.firstOrNull;
    } else {
      device = lk.MediaDevice(id, '', kind, null);
    }
    if (device == null) {
      throw const YapinApiException('That audio device is unavailable.');
    }
    if (input) {
      final selected = device;
      final change = _routeDevice(room, selected, input: true).then((_) {
        if (_closed) return;
        _inputId = id;
        final track = room.localParticipant
            ?.getTrackPublicationBySource(lk.TrackSource.microphone)
            ?.track;
        if (track is lk.LocalAudioTrack) {
          // The desktop audio device changed without replacing this track.
          // Keep the new route when the SDK restarts capture after unmute.
          track.currentOptions = track.currentOptions.copyWith(
            deviceId: selected.deviceId,
          );
        }
      });
      _inputChange = change;
      try {
        await change;
      } finally {
        if (identical(_inputChange, change)) _inputChange = null;
      }
    } else {
      await _routeDevice(room, device, input: false);
    }
  }

  Future<void> _routeDevice(
    lk.Room room,
    lk.MediaDevice device, {
    required bool input,
  }) async {
    if (await VoiceAudioBridge.switchDevice(
      input: input,
      id: device.deviceId,
    )) {
      if (input) {
        lk.Hardware.instance.selectedAudioInput = device;
      } else {
        lk.Hardware.instance.selectedAudioOutput = device;
      }
    } else if (!_closed) {
      if (input) {
        await room.setAudioInputDevice(device);
      } else {
        await room.setAudioOutputDevice(device);
      }
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _rotateTimer?.cancel();
    _activateTimer?.cancel();
    _normalizationTick?.cancel();
    _appliedVolumes.clear();
    try {
      await _listener?.dispose();
      await _room?.disconnect();
    } finally {
      try {
        await _room?.dispose();
      } finally {
        await _keyProvider?.keyProvider.dispose();
        try {
          if (_audioPreferences.inputVolume != 100) {
            await VoiceAudioBridge.setInputGain(1);
          }
        } finally {
          await _events.close();
        }
      }
    }
  }
}
