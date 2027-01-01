import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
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
  static Future<void>? _platformReady;

  static Future<void> _preparePlatform() {
    return _platformReady ??= () async {
      try {
        await lk.LiveKitClient.initialize();
      } on Object {
        // Native WebRTC initializes lazily when explicit setup is unavailable.
      }
      try {
        await lk.AudioManager.instance.setMicrophoneMuteMode(
          lk.MicrophoneMuteMode.inputMixer,
        );
      } on Object {
        // Mute mode is only configurable on some platforms and SDK builds.
      }
    }();
  }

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
  final _screenShareCache = <String, _LiveKitVideoTrack>{};
  Map<String, VoiceVideoTrack> _screenShares = const <String, VoiceVideoTrack>{};

  @override
  Stream<VoiceMediaEvent> get events => _events.stream;

  @override
  bool get canSpeak =>
      !_listenOnly &&
      (_room?.localParticipant?.permissions.canPublish ?? false);

  @override
  bool get microphoneActive {
    final local = _room?.localParticipant;
    return !_closed && local != null && local.isMicrophoneEnabled();
  }

  @override
  bool get cameraActive {
    final local = _room?.localParticipant;
    return !_closed && local != null && local.isCameraEnabled();
  }

  @override
  bool get screenShareActive {
    final local = _room?.localParticipant;
    return !_closed && local != null && local.isScreenShareEnabled();
  }

  Future<lk.LocalAudioTrack> _createInputTrack() async {
    final options = voiceCaptureOptions(_audioPreferences, inputId: _inputId);
    try {
      return await lk.LocalAudioTrack.create(options);
    } on Object {
      if (_inputId.isEmpty) rethrow;
      _inputId = '';
      final track = await lk.LocalAudioTrack.create(
        voiceCaptureOptions(_audioPreferences, inputId: ''),
      );
      _emit(
        const VoiceMediaEvent(
          message:
              'The saved microphone could not be used. Using the system input.',
        ),
      );
      return track;
    }
  }

  @override
  Future<void> connect(
    YapinVoiceTicket ticket, {
    required bool deafened,
    required bool microphoneEnabled,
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
    _listenOnly = ticket.serverMuted || ticket.stage == 'listener';
    _microphoneRequested = microphoneEnabled && !_listenOnly;
    _resetScreenShares();

    final platformReady = _preparePlatform();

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
    // Warm DNS/TLS while the key exchange and microphone capture prepare.
    unawaited(
      room
          .prepareConnection(ticket.url.toString(), ticket.token)
          .catchError((Object _) {}),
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
        _syncScreenShares();
      })
      ..on<lk.TrackPublishedEvent>((event) {
        unawaited(_refreshPeer(event.participant));
        _syncScreenShares();
      })
      ..on<lk.TrackUnpublishedEvent>((event) => _syncScreenShares())
      ..on<lk.LocalTrackPublishedEvent>((event) => _syncScreenShares())
      ..on<lk.LocalTrackUnpublishedEvent>((event) => _syncScreenShares())
      ..on<lk.TrackMutedEvent>((event) => _syncScreenShares())
      ..on<lk.TrackUnmutedEvent>((event) => _syncScreenShares())
      ..on<lk.TrackSubscribedEvent>((event) {
        final track = event.track;
        if (track is lk.RemoteAudioTrack) {
          final allowed =
              event.publication.encryptionType != lk.EncryptionType.kNone &&
              _hasPeerKey(event.participant);
          track.mediaStreamTrack.enabled = allowed && !_deafened;
          unawaited(
            _applyPlaybackVolume(
              event.participant,
              event.publication.source,
              track,
            ),
          );
        }
        _syncScreenShares();
      })
      ..on<lk.TrackUnsubscribedEvent>((event) {
        final track = event.track;
        if (track is lk.RemoteAudioTrack) _appliedVolumes.remove(track);
        _syncScreenShares();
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
        _resetScreenShares();
        _emit(
          const VoiceMediaEvent(
            status: VoiceMediaStatus.reconnecting,
            speakers: {},
            screenShares: {},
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

    // Start capture concurrently with the signaling connection. The track is
    // only published after the room and E2EE key are ready.
    lk.LocalAudioTrack? prewarmedTrack;
    final Future<void>? microphoneFuture;
    if (_microphoneRequested) {
      microphoneFuture = () async {
        await platformReady;
        if (_closed || !_microphoneRequested) return;
        try {
          final track = await _createInputTrack();
          if (_closed || !_microphoneRequested) {
            try {
              await track.dispose();
            } on Object {
              // The native track is already gone.
            }
            return;
          }
          prewarmedTrack = track;
        } on Object {
          // The controller converts a missing active track into a warning.
        }
      }();
    } else {
      microphoneFuture = null;
    }

    Future<void> disposePrewarmed() async {
      await microphoneFuture;
      final track = prewarmedTrack;
      prewarmedTrack = null;
      if (track != null) {
        try {
          await track.dispose();
        } on Object {
          // The native track is already gone.
        }
      }
    }

    final lk.LocalParticipant local;
    try {
      await room.connect(
        ticket.url.toString(),
        ticket.token,
        connectOptions: const lk.ConnectOptions(
          autoSubscribe: false,
          singlePeerConnection: true,
        ),
      );
      await platformReady;
      if (_closed) {
        await disposePrewarmed();
        return;
      }
      local = room.localParticipant!;
      await provider.setRawKey(
        _key!,
        participantId: local.identity,
        keyIndex: _keyIndex,
      );
      if (_closed) {
        await disposePrewarmed();
        return;
      }
      await local.setAttributes({
        'e2ee': _exchange.publicKey,
        if (_deafened) 'deafened': '1',
      });
      if (_closed) {
        await disposePrewarmed();
        return;
      }
      if (outputId.isNotEmpty) {
        try {
          await setDevice(input: false, id: outputId);
        } on Object {
          _emit(
            const VoiceMediaEvent(
              message: 'The saved speakers are unavailable. Using the system output.',
            ),
          );
        }
      }
      if (_closed) {
        await disposePrewarmed();
        return;
      }

      await room.startAudio();
      if (_closed) {
        await disposePrewarmed();
        return;
      }

      await microphoneFuture;
      final track = prewarmedTrack;
      prewarmedTrack = null;
      if (track == null) {
        if (_microphoneRequested) _microphoneRequested = false;
      } else if (!_microphoneRequested || _deafened || !canSpeak) {
        await track.dispose();
      } else {
        try {
          await local.publishAudioTrack(track);
        } on Object {
          _microphoneRequested = false;
          try {
            await track.dispose();
          } on Object {
            // The failed publish path may already own cleanup.
          }
        }
        if (!_closed) {
          final publication = local.getTrackPublicationBySource(
            lk.TrackSource.microphone,
          );
          if (publication != null &&
              (!_microphoneRequested || _deafened || !canSpeak)) {
            publication.track?.mediaStreamTrack.enabled = false;
            try {
              await local.setMicrophoneEnabled(
                false,
                audioCaptureOptions: voiceCaptureOptions(
                  _audioPreferences,
                  inputId: _inputId,
                ),
              );
            } on Object {
              // The local track is still gated even if signaling is interrupted.
            }
          }
        }
      }
    } catch (_) {
      await disposePrewarmed();
      rethrow;
    }
    if (_closed) return;

    _ready = true;
    for (final peer in room.remoteParticipants.values) {
      unawaited(_refreshPeer(peer));
    }
    await _waitForRemoteAudio(room);
  }

  Future<void> _waitForRemoteAudio(lk.Room room) async {
    final deadline = DateTime.now().add(const Duration(milliseconds: 1500));
    while (!_closed) {
      final ready = room.remoteParticipants.values.every((peer) {
        return peer.audioTrackPublications.every((publication) {
          if (publication.encryptionType == lk.EncryptionType.kNone) {
            return true;
          }
          return publication.subscribed && publication.track != null;
        });
      });
      if (ready || !DateTime.now().isBefore(deadline)) return;
      await Future<void>.delayed(const Duration(milliseconds: 40));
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
    for (final publication in peer.trackPublications.values) {
      if (publication.kind != lk.TrackType.AUDIO &&
          publication.kind != lk.TrackType.VIDEO) {
        continue;
      }
      final allowed =
          _hasPeerKey(peer) &&
          publication.encryptionType != lk.EncryptionType.kNone;
      try {
        if (allowed && !publication.subscribed) {
          await publication.subscribe();
        } else if (!allowed && publication.subscribed) {
          await publication.unsubscribe();
        }
      } on Object {
        // LiveKit restores subscriptions after reconnect.
      }
      if (_closed) return;
      final track = publication.track;
      if (track is lk.RemoteAudioTrack) {
        final audible = allowed && !_deafened;
        if (track.mediaStreamTrack.enabled != audible) {
          track.mediaStreamTrack.enabled = audible;
        }
        unawaited(_applyPlaybackVolume(peer, publication.source, track));
      }
    }
    _syncScreenShares();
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
      _syncScreenShares();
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
    Object? lastError;
    for (var attempt = 0; attempt < 4; attempt++) {
      if (_closed) return;
      final local = _room?.localParticipant;
      if (local == null) return;
      final desired = _microphoneRequested;
      if (desired && !canSpeak) {
        if (_microphoneRequested != desired) continue;
        throw const YapinApiException(
          'You do not have permission to use your microphone here.',
        );
      }
      final options = voiceCaptureOptions(_audioPreferences, inputId: _inputId);
      final publication = local.getTrackPublicationBySource(
        lk.TrackSource.microphone,
      );
      if (!desired) {
        if (publication == null) return;
        try {
          await local.setMicrophoneEnabled(false, audioCaptureOptions: options);
        } on Object catch (error) {
          if (_microphoneRequested != desired) continue;
          throw YapinApiException(
            'The microphone could not be muted.',
            details: error.toString(),
          );
        }
        if (_closed) return;
        if (_microphoneRequested != desired) continue;
        if (local.isMicrophoneEnabled()) {
          throw const YapinApiException('The microphone could not be muted.');
        }
        return;
      }

      try {
        if (publication == null) {
          final track = await _createInputTrack();
          if (_closed) {
            await track.dispose();
            return;
          }
          if (!_microphoneRequested || !canSpeak) {
            await track.dispose();
            continue;
          }
          await local.publishAudioTrack(track);
        } else {
          await local.setMicrophoneEnabled(true, audioCaptureOptions: options);
        }
      } on Object catch (error) {
        lastError = error;
        if (_closed) return;
        if (_microphoneRequested != desired) continue;
        throw YapinApiException(
          'The microphone could not be started.',
          details: error.toString(),
        );
      }
      if (_closed) return;
      if (_microphoneRequested != desired) continue;
      if (!local.isMicrophoneEnabled()) {
        throw const YapinApiException('The microphone did not start.');
      }
      return;
    }
    if (_closed) return;
    throw YapinApiException(
      'The microphone could not be started.',
      details: lastError?.toString(),
    );
  }

  @override
  Future<void> setCamera(bool enabled) async {
    final local = _room?.localParticipant;
    if (_closed || local == null) return;
    if (enabled && !canSpeak) {
      throw const YapinApiException(
        'You do not have permission to use your camera here.',
      );
    }
    try {
      await local.setCameraEnabled(enabled);
    } on Object catch (error) {
      throw YapinApiException(
        enabled
            ? 'Could not start your camera.'
            : 'Could not turn off your camera.',
        details: error.toString(),
      );
    }
    if (_closed) return;
    if (local.isCameraEnabled() != enabled) {
      throw YapinApiException(
        enabled ? 'The camera did not start.' : 'The camera did not stop.',
      );
    }
  }

  @override
  Future<void> setScreenShare(bool enabled) async {
    final local = _room?.localParticipant;
    if (_closed || local == null) return;
    if (enabled && !canSpeak) {
      throw const YapinApiException(
        'You do not have permission to share your screen here.',
      );
    }
    try {
      await local.setScreenShareEnabled(enabled, captureScreenAudio: false);
    } on Object catch (error) {
      throw YapinApiException(
        enabled
            ? 'Could not start sharing your screen. Check screen-recording permission.'
            : 'Could not stop sharing your screen.',
        details: error.toString(),
      );
    }
    if (_closed) return;
    if (local.isScreenShareEnabled() != enabled) {
      throw YapinApiException(
        enabled
            ? 'The screen share did not start.'
            : 'The screen share did not stop.',
      );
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

  void _resetScreenShares() {
    _screenShareCache.clear();
    _screenShares = const <String, VoiceVideoTrack>{};
  }

  void _syncScreenShares() {
    if (_closed) return;
    final room = _room;
    if (room == null) {
      if (_screenShares.isNotEmpty) {
        _resetScreenShares();
        _emit(const VoiceMediaEvent(screenShares: {}));
      }
      return;
    }

    final next = <String, VoiceVideoTrack>{};
    final activeIds = <String>{};

    void register(
      String participantId,
      String trackId,
      lk.VideoTrack track,
    ) {
      activeIds.add(trackId);
      final existing = _screenShareCache[trackId];
      if (existing != null &&
          existing.participantId == participantId &&
          identical(existing.track, track)) {
        next[participantId] = existing;
        return;
      }
      final wrapped = _LiveKitVideoTrack(
        participantId: participantId,
        trackId: trackId,
        track: track,
      );
      _screenShareCache[trackId] = wrapped;
      next[participantId] = wrapped;
    }

    final local = room.localParticipant;
    if (local != null) {
      final publication = local.getTrackPublicationBySource(
        lk.TrackSource.screenShareVideo,
      );
      final track = publication?.track;
      if (publication != null &&
          !publication.muted &&
          track is lk.LocalVideoTrack) {
        final trackId = publication.sid.isNotEmpty
            ? publication.sid
            : (track.sid ?? '${local.identity}:screen');
        register(local.identity, trackId, track);
      }
    }

    for (final peer in room.remoteParticipants.values) {
      if (!_hasPeerKey(peer)) continue;
      for (final publication in peer.videoTrackPublications) {
        if (publication.source != lk.TrackSource.screenShareVideo) continue;
        if (publication.muted || !publication.subscribed) continue;
        if (publication.encryptionType == lk.EncryptionType.kNone) continue;
        final track = publication.track;
        if (track is! lk.RemoteVideoTrack) continue;
        final trackId = publication.sid.isNotEmpty
            ? publication.sid
            : (track.sid ?? '${peer.identity}:screen');
        register(peer.identity, trackId, track);
        break;
      }
    }

    _screenShareCache.removeWhere((id, _) => !activeIds.contains(id));

    if (_screenShares.length == next.length &&
        next.entries.every(
          (entry) => _screenShares[entry.key]?.trackId == entry.value.trackId,
        )) {
      return;
    }

    _screenShares = Map<String, VoiceVideoTrack>.unmodifiable(next);
    _emit(VoiceMediaEvent(screenShares: _screenShares));
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _rotateTimer?.cancel();
    _activateTimer?.cancel();
    _normalizationTick?.cancel();
    _appliedVolumes.clear();
    _resetScreenShares();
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

class _LiveKitVideoTrack implements VoiceVideoTrack {
  const _LiveKitVideoTrack({
    required this.participantId,
    required this.trackId,
    required this.track,
  });

  @override
  final String participantId;

  @override
  final String trackId;

  final lk.VideoTrack track;

  @override
  Widget buildView({
    Key? key,
    BoxFit fit = BoxFit.contain,
    bool mirror = false,
  }) {
    return lk.VideoTrackRenderer(
      track,
      key: key,
      fit: fit == BoxFit.cover
          ? lk.VideoViewFit.cover
          : lk.VideoViewFit.contain,
      mirrorMode: mirror
          ? lk.VideoViewMirrorMode.mirror
          : lk.VideoViewMirrorMode.off,
    );
  }
}
