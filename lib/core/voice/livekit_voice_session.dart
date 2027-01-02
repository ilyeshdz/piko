import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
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

  static Future<void> preparePlatform() => _preparePlatform();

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
    await _preparePlatform();
    final devices = await lk.Hardware.instance.enumerateDevices();
    List<VoiceDevice> list(String kind) {
      final result = <VoiceDevice>[];
      final ids = <String>{};
      for (final device in devices.where((device) => device.kind == kind)) {
        if (device.deviceId.isEmpty ||
            device.deviceId == 'default' ||
            device.deviceId == 'communications' ||
            !ids.add(device.deviceId)) {
          continue;
        }
        final label = device.label.trim();
        result.add((
          id: device.deviceId,
          label: label.isEmpty ? 'Device ${result.length + 1}' : label,
        ));
      }
      return result;
    }

    return (
      microphones: list('audioinput'),
      speakers: list('audiooutput'),
      defaultMicrophone: null,
      defaultSpeaker: null,
    );
  }

  static String _ownerIdentity(String identity) =>
      identity.endsWith(':screen') && identity.length > 7
      ? identity.substring(0, identity.length - 7)
      : identity;

  final _events = StreamController<VoiceMediaEvent>.broadcast();
  final _sentKeys = <String, (String, int)>{};
  final _receivedKeys = <String, String>{};
  final _receivedRawKeys = <String, (Uint8List, int)>{};
  final _lastKeyRequest = <String, DateTime>{};
  final _fallbackReceiverCryptors = <String, rtc.FrameCryptor>{};
  final _fallbackCryptorOwners = <String, String>{};
  late final YapinVoiceKeys _exchange;
  Uint8List? _key;
  int _keyIndex = 0;
  lk.BaseKeyProvider? _keyProvider;
  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _listener;
  StreamSubscription<List<lk.MediaDevice>>? _hwDeviceSub;
  Timer? _deviceChangeTimer;
  Timer? _rotateTimer;
  Timer? _activateTimer;
  bool _closed = false;
  bool _deafened = false;
  bool _listenOnly = false;
  bool _ready = false;
  bool _localMuteTransition = false;
  String _configuredInputId = '';
  String _configuredOutputId = '';
  String _inputId = '';
  String _outputId = '';
  bool _usingFallbackInput = false;
  bool _usingFallbackOutput = false;
  Future<void>? _inputChange;
  Future<void>? _micTransition;
  bool _microphoneRequested = false;
  VoiceAudioPreferences _audioPreferences = const VoiceAudioPreferences();
  final _appliedVolumes = <lk.RemoteAudioTrack, double>{};
  Timer? _normalizationTick;
  final _screenShareCache = <String, _LiveKitVideoTrack>{};
  Map<String, VoiceVideoTrack> _screenShares = const <String, VoiceVideoTrack>{};
  final _cameraCache = <String, _LiveKitVideoTrack>{};
  Map<String, VoiceVideoTrack> _cameras = const <String, VoiceVideoTrack>{};
  List<String> _lastWatchedIds = const <String>[];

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
      _usingFallbackInput = true;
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
    _configuredInputId = inputId;
    _configuredOutputId = outputId;
    _inputId = inputId;
    _outputId = outputId;
    _usingFallbackInput = false;
    _usingFallbackOutput = false;
    _listenOnly = ticket.serverMuted || ticket.stage == 'listener';
    _microphoneRequested = microphoneEnabled && !_listenOnly;
    _resetScreenShares();
    _lastWatchedIds = const <String>[];

    final platformReady = _preparePlatform();
    await platformReady;
    if (_closed) return;

    final exchangeFuture = YapinVoiceKeys.generate();
    try {
      final available = await devices();
      if (_closed) return;
      if (_configuredInputId.isNotEmpty &&
          !available.microphones.any((d) => d.id == _configuredInputId)) {
        _inputId = '';
        _usingFallbackInput = true;
        _emit(
          const VoiceMediaEvent(
            message:
                'The saved microphone is unavailable. Using the system input.',
          ),
        );
      }
      if (_configuredOutputId.isNotEmpty &&
          !available.speakers.any((d) => d.id == _configuredOutputId)) {
        _outputId = '';
        _usingFallbackOutput = true;
        _emit(
          const VoiceMediaEvent(
            message:
                'The saved speakers are unavailable. Using the system output.',
          ),
        );
      }
    } on Object {
      // Device enumeration may fail transiently before permissions settle.
    }
    if (_closed) return;

    _exchange = await exchangeFuture;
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
        adaptiveStream: true,
        dynacast: true,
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
    _hwDeviceSub = lk.Hardware.instance.onDeviceChange.stream.listen(
      (_) => _scheduleDeviceReconcile(),
    );
    _listener = room.createListener()
      ..on<lk.DataReceivedEvent>((event) => unawaited(_receiveKey(event)))
      ..on<lk.ParticipantConnectedEvent>(
        (event) => unawaited(_refreshPeer(event.participant)),
      )
      ..on<lk.ParticipantAttributesChanged>((event) {
        final participant = event.participant;
        if (participant is lk.RemoteParticipant) {
          unawaited(_refreshPeer(participant));
        }
      })
      ..on<lk.ParticipantDisconnectedEvent>((event) {
        final id = event.participant.identity;
        for (final pub in event.participant.audioTrackPublications) {
          final track = pub.track;
          if (track is lk.RemoteAudioTrack) {
            _appliedVolumes.remove(track);
          }
        }
        _sentKeys.remove(id);
        _receivedKeys.remove(id);
        _receivedRawKeys.remove(id);
        _lastKeyRequest.remove(id);
        unawaited(_disposeFallbackCryptorsForOwner(id));
        _rotateTimer?.cancel();
        _rotateTimer = Timer(const Duration(milliseconds: 500), _rotateKey);
        _syncScreenShares();
      })
      ..on<lk.TrackPublishedEvent>((event) {
        unawaited(_refreshPeer(event.participant));
        _syncScreenShares();
      })
      ..on<lk.TrackUnpublishedEvent>((event) => _syncScreenShares())
      ..on<lk.LocalTrackPublishedEvent>((event) {
        if (event.publication.source == lk.TrackSource.screenShareVideo) {
          _emit(VoiceMediaEvent(screenShareActive: screenShareActive));
        } else if (event.publication.source == lk.TrackSource.camera) {
          _emit(VoiceMediaEvent(cameraActive: cameraActive));
        }
        _syncScreenShares();
      })
      ..on<lk.LocalTrackUnpublishedEvent>((event) {
        final source = event.publication.source;
        if (source == lk.TrackSource.screenShareVideo) {
          _emit(VoiceMediaEvent(screenShareActive: screenShareActive));
        } else if (source == lk.TrackSource.camera) {
          _emit(VoiceMediaEvent(cameraActive: cameraActive));
        } else if (source == lk.TrackSource.microphone &&
            !_closed &&
            _ready &&
            _microphoneRequested &&
            !_deafened &&
            !_localMuteTransition &&
            canSpeak) {
          unawaited(_healDroppedMicrophone());
        }
        _syncScreenShares();
      })
      ..on<lk.TrackMutedEvent>((event) => _syncScreenShares())
      ..on<lk.TrackUnmutedEvent>((event) => _syncScreenShares())
      ..on<lk.TrackSubscribedEvent>((event) {
        final track = event.track;
        if (event.publication.encryptionType != lk.EncryptionType.kNone &&
            event.track.receiver != null &&
            !event.publication.mimeType.contains('/')) {
          // livekit_client's E2EEManager throws RangeError when mimeType is
          // empty on early TrackSubscribedEvent; attach the receiver cryptor directly.
          unawaited(
            _ensureFallbackReceiverCryptor(
              event.participant,
              event.publication,
              event.track.receiver!,
            ),
          );
        }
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
        } else if (track is lk.RemoteVideoTrack) {
          unawaited(event.publication.enable().catchError((Object _) {}));
          unawaited(
            event.publication
                .setVideoQuality(lk.VideoQuality.HIGH)
                .catchError((Object _) {}),
          );
        }
        _syncScreenShares();
      })
      ..on<lk.TrackUnsubscribedEvent>((event) {
        final track = event.track;
        if (track is lk.RemoteAudioTrack) _appliedVolumes.remove(track);
        unawaited(_disposeFallbackCryptor(event.publication.sid));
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
        _lastWatchedIds = const <String>[];
        unawaited(_disposeAllFallbackCryptors());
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
            message:
                'A moderator moved the call. Select a voice channel to join again.',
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
      // Exchange E2EE keys and start subscribing to remote audio immediately
      // so peers are audible while output routing and mic publish finish.
      for (final peer in room.remoteParticipants.values) {
        unawaited(_refreshPeer(peer));
      }
      // Always apply the output device (including '' for system default) so
      // FlutterWebRTCPlugin's initial outputDevices[0] pick is replaced.
      try {
        await _applyDevice(input: false, id: _outputId);
      } on Object {
        if (_outputId.isNotEmpty) {
          _outputId = '';
          _usingFallbackOutput = true;
          await _applyDevice(input: false, id: '').catchError((Object _) {});
          _emit(
            const VoiceMediaEvent(
              message:
                  'The saved speakers are unavailable. Using the system output.',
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
            try {
              await publication.mute(stopOnMute: false);
            } on Object {
              publication.track?.mediaStreamTrack.enabled = false;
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
    await _waitForRemoteAudio(room);
    _syncScreenShares();
  }

  void _scheduleDeviceReconcile() {
    if (_closed || !_ready) return;
    _deviceChangeTimer?.cancel();
    _deviceChangeTimer = Timer(
      const Duration(milliseconds: 250),
      () => unawaited(_reconcileDevices()),
    );
  }

  Future<void> _reconcileDevices() async {
    if (_closed || !_ready) return;
    final VoiceDevices available;
    try {
      available = await devices();
    } on Object {
      return;
    }
    if (_closed || !_ready) return;

    if (_configuredInputId.isNotEmpty) {
      final present = available.microphones.any(
        (d) => d.id == _configuredInputId,
      );
      if (present && _usingFallbackInput) {
        try {
          await _applyDevice(input: true, id: _configuredInputId);
          _usingFallbackInput = false;
          _emit(const VoiceMediaEvent(message: 'Restored your saved microphone.'));
        } on Object {
          // Keep using the fallback until the device accepts routing.
        }
      } else if (!present && !_usingFallbackInput) {
        _usingFallbackInput = true;
        await _applyDevice(input: true, id: '').catchError((Object _) {});
        _emit(
          const VoiceMediaEvent(
            message:
                'Your microphone was disconnected. Switched to system default.',
          ),
        );
      }
    }

    if (_configuredOutputId.isNotEmpty) {
      final present = available.speakers.any(
        (d) => d.id == _configuredOutputId,
      );
      if (present && _usingFallbackOutput) {
        try {
          await _applyDevice(input: false, id: _configuredOutputId);
          _usingFallbackOutput = false;
          _emit(const VoiceMediaEvent(message: 'Restored your saved speakers.'));
        } on Object {
          // Keep using the fallback until the device accepts routing.
        }
      } else if (!present && !_usingFallbackOutput) {
        _usingFallbackOutput = true;
        await _applyDevice(input: false, id: '').catchError((Object _) {});
        _emit(
          const VoiceMediaEvent(
            message:
                'Your speakers were disconnected. Switched to system default.',
          ),
        );
      }
    }
  }

  Future<void> _healDroppedMicrophone() async {
    try {
      await setMicrophone(true);
    } on Object {
      if (_closed) return;
      _microphoneRequested = false;
      _emit(
        const VoiceMediaEvent(
          microphoneActive: false,
          message: 'Your microphone disconnected. Unmute to try again.',
        ),
      );
    }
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

  String _keyParticipantId(lk.RemoteParticipant peer) {
    if (_receivedKeys.containsKey(peer.identity)) return peer.identity;
    final owner = _ownerIdentity(peer.identity);
    if (_receivedKeys.containsKey(owner)) return owner;
    return peer.identity;
  }

  bool _hasPeerKey(lk.RemoteParticipant peer) {
    final owner = _ownerIdentity(peer.identity);
    final received = _receivedKeys[peer.identity] ?? _receivedKeys[owner];
    if (received == null) return false;
    final advertised = peer.attributes['e2ee'] ??
        _room?.remoteParticipants[owner]?.attributes['e2ee'];
    return advertised == null || advertised == received;
  }

  Future<void> _ensureFallbackReceiverCryptor(
    lk.RemoteParticipant peer,
    lk.RemoteTrackPublication publication,
    rtc.RTCRtpReceiver receiver,
  ) async {
    final provider = _keyProvider;
    if (_closed || provider == null) return;
    final sid = publication.sid;
    await _disposeFallbackCryptor(sid);
    if (_closed) return;
    final keyId = _keyParticipantId(peer);
    try {
      final cryptor = await rtc.frameCryptorFactory
          .createFrameCryptorForRtpReceiver(
            participantId: keyId,
            receiver: receiver,
            algorithm: rtc.Algorithm.kAesGcm,
            keyProvider: provider.keyProvider,
          );
      if (_closed) {
        await cryptor.dispose();
        return;
      }
      _fallbackReceiverCryptors[sid] = cryptor;
      _fallbackCryptorOwners[sid] = keyId;
      await cryptor.setEnabled(true);
      await cryptor.setKeyIndex(provider.getLatestIndex(keyId));
      cryptor.onFrameCryptorStateChanged = (_, state) {
        if (state == rtc.FrameCryptorState.FrameCryptorStateMissingKey ||
            state == rtc.FrameCryptorState.FrameCryptorStateDecryptionFailed) {
          _requestKey(peer);
        }
      };
    } on Object {
      // If LiveKit's own cryptor attached concurrently or track ended, ignore.
    }
  }

  Future<void> _disposeFallbackCryptor(String sid) async {
    _fallbackCryptorOwners.remove(sid);
    final cryptor = _fallbackReceiverCryptors.remove(sid);
    if (cryptor == null) return;
    try {
      await cryptor.setEnabled(false);
    } on Object {
      // Already stopped.
    }
    try {
      await cryptor.dispose();
    } on Object {
      // Already disposed.
    }
  }

  Future<void> _disposeFallbackCryptorsForOwner(String identity) async {
    final owner = _ownerIdentity(identity);
    final sids = [
      for (final entry in _fallbackCryptorOwners.entries)
        if (entry.value == identity || entry.value == owner) entry.key,
    ];
    for (final sid in sids) {
      await _disposeFallbackCryptor(sid);
    }
  }

  Future<void> _disposeAllFallbackCryptors() async {
    final sids = _fallbackReceiverCryptors.keys.toList();
    for (final sid in sids) {
      await _disposeFallbackCryptor(sid);
    }
  }

  Future<void> _refreshPeer(lk.RemoteParticipant peer) async {
    final owner = _ownerIdentity(peer.identity);
    if (owner != peer.identity && !_receivedKeys.containsKey(peer.identity)) {
      final ownerKey = _receivedRawKeys[owner];
      final provider = _keyProvider;
      if (ownerKey != null && provider != null && !_closed) {
        try {
          await provider.setRawKey(
            ownerKey.$1,
            participantId: peer.identity,
            keyIndex: ownerKey.$2,
          );
        } on Object {
          // Companion may still send its own key envelope directly.
        }
      }
    }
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
        if (allowed && publication.kind == lk.TrackType.VIDEO) {
          await publication.enable();
          await publication.setVideoQuality(lk.VideoQuality.HIGH);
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
      _receivedRawKeys[peer.identity] = (envelope.key, envelope.index);
      final owner = _ownerIdentity(peer.identity);
      if (owner == peer.identity) {
        final companionId = '${peer.identity}:screen';
        final companion = _room?.remoteParticipants[companionId];
        if (companion != null && !_receivedKeys.containsKey(companionId)) {
          try {
            await _keyProvider!.setRawKey(
              envelope.key,
              participantId: companionId,
              keyIndex: envelope.index,
            );
          } on Object {
            // Companion may send its own distinct key envelope.
          }
          if (!_closed && _room?.remoteParticipants[companionId] == companion) {
            unawaited(_updateSubscriptions(companion));
          }
        }
      }
      for (final entry in _fallbackCryptorOwners.entries) {
        if (entry.value == peer.identity || entry.value == owner) {
          final cryptor = _fallbackReceiverCryptors[entry.key];
          if (cryptor != null) {
            unawaited(
              cryptor.setKeyIndex(envelope.index).catchError((Object _) => false),
            );
          }
        }
      }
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
    } on Object {
      if (_closed) return;
      _emit(
        const VoiceMediaEvent(
          status: VoiceMediaStatus.disconnected,
          retry: true,
          message: 'Voice encryption could not be refreshed.',
        ),
      );
      return;
    }
    if (_closed || index != _keyIndex) return;
    try {
      await room.e2eeManager?.setKeyIndex(index, participantIdentity: identity);
    } on Object {
      // A sender cryptor may already be closing while a track unpublishes.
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
    final previous = _micTransition;
    if (previous != null) {
      // Serialize mute/unmute transitions so rapid taps coalesce onto the
      // latest intent without racing livekit_client or macOS AVAudioEngine.
      await previous;
      if (_closed || _microphoneRequested != enabled) return;
    }
    final transition = _applyMicrophoneIntent();
    _micTransition = transition;
    try {
      await transition;
    } finally {
      if (identical(_micTransition, transition)) _micTransition = null;
    }
  }

  Future<void> _applyMicrophoneIntent() async {
    Object? lastError;
    for (var attempt = 0; attempt < 6; attempt++) {
      if (_closed) return;
      final desired = _microphoneRequested;
      if (desired) {
        final inputChange = _inputChange;
        if (inputChange != null) {
          // Opening the microphone must use the route that the device switch settled on.
          await inputChange.catchError((Object _) {});
          if (_closed || _microphoneRequested != desired) continue;
        }
      }
      final local = _room?.localParticipant;
      if (local == null) return;
      if (desired && !canSpeak) {
        if (_microphoneRequested != desired) continue;
        throw const YapinApiException(
          'You do not have permission to use your microphone here.',
        );
      }
      final publication = local.getTrackPublicationBySource(
        lk.TrackSource.microphone,
      );
      if (!desired) {
        if (publication == null || !local.isMicrophoneEnabled()) return;
        _localMuteTransition = true;
        try {
          await publication.mute(stopOnMute: false);
        } on Object {
          // Ensure the local track is still gated even if signaling failed,
          // without tearing down capture or stalling the next unmute.
          publication.track?.mediaStreamTrack.enabled = false;
        } finally {
          _localMuteTransition = false;
        }
        if (_closed || _microphoneRequested != desired) continue;
        return;
      }

      if (publication != null && local.isMicrophoneEnabled()) return;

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
          track.mediaStreamTrack.enabled = true;
        } else {
          await publication.unmute(stopOnMute: false);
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
        // A rapid toggle or transient track state can lag one tick; retry
        // before surfacing an error toast.
        if (attempt < 5) {
          await Future<void>.delayed(const Duration(milliseconds: 25));
          continue;
        }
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

  List<VoiceScreenShareSource> _parseDesktopSources(
    List<Map<String, Object?>> items,
  ) {
    final screens = <VoiceScreenShareSource>[];
    final windows = <VoiceScreenShareSource>[];
    for (final item in items) {
      if (item['skip'] == true) continue;
      final id = item['id'];
      final kindRaw = item['kind'];
      if (id is! String || id.isEmpty) continue;
      final kind = kindRaw == 'screen'
          ? VoiceScreenShareSourceKind.screen
          : VoiceScreenShareSourceKind.window;
      final nameRaw = item['name'] as String?;
      final trimmedName = nameRaw?.trim() ?? '';
      final appNameRaw = item['appName'] as String?;
      final appName = appNameRaw != null && appNameRaw.trim().isNotEmpty
          ? appNameRaw.trim()
          : null;
      final thumbRaw = item['thumbnail'];
      final iconRaw = item['appIcon'];
      final widthRaw = item['width'];
      final heightRaw = item['height'];
      final source = VoiceScreenShareSource(
        id: id,
        name: trimmedName.isNotEmpty
            ? trimmedName
            : (kind == VoiceScreenShareSourceKind.screen
                  ? 'Screen ${screens.length + 1}'
                  : (appName ?? 'Application')),
        kind: kind,
        appName: appName,
        thumbnailBytes: thumbRaw is Uint8List && thumbRaw.isNotEmpty
            ? thumbRaw
            : null,
        appIconBytes: iconRaw is Uint8List && iconRaw.isNotEmpty
            ? iconRaw
            : null,
        width: widthRaw is num && widthRaw > 0 ? widthRaw.toInt() : null,
        height: heightRaw is num && heightRaw > 0 ? heightRaw.toInt() : null,
        isMainDisplay: item['isMain'] == true,
      );
      if (kind == VoiceScreenShareSourceKind.screen) {
        screens.add(source);
      } else {
        windows.add(source);
      }
    }
    return <VoiceScreenShareSource>[...screens, ...windows];
  }

  @override
  Future<List<VoiceScreenShareSource>> listScreenShareSources() async {
    await _preparePlatform();
    if (VoiceAudioBridge.isMacOS) {
      final nativeSources = await VoiceAudioBridge.listDesktopSources();
      if (nativeSources != null) {
        return _parseDesktopSources(nativeSources);
      }
      try {
        await rtc.Helper.requestCapturePermission();
      } on Object {
        // Permission check may throw on headless hosts; proceed to enumerate.
      }
    }
    final raw = await rtc.desktopCapturer.getSources(
      types: [rtc.SourceType.Screen, rtc.SourceType.Window],
    );
    final payload = <Map<String, Object?>>[];
    for (final source in raw) {
      Uint8List? thumb = source.thumbnail;
      if (thumb == null || thumb.isEmpty) {
        try {
          final fetched = await rtc.WebRTC.invokeMethod(
            'getDesktopSourceThumbnail',
            <String, dynamic>{
              'sourceId': source.id,
              'thumbnailSize': <String, int>{'width': 320, 'height': 180},
            },
          );
          if (fetched is Uint8List && fetched.isNotEmpty) {
            thumb = fetched;
          }
        } on Object {
          // A window may close or disallow thumbnail capture mid-refresh.
        }
      }
      payload.add(<String, Object?>{
        'id': source.id,
        'name': source.name,
        'kind': source.type == rtc.SourceType.Screen ? 'screen' : 'window',
        'thumbnail': ?thumb,
      });
    }

    final enriched = VoiceAudioBridge.isMacOS
        ? await VoiceAudioBridge.enrichDesktopSources(payload)
        : null;
    return _parseDesktopSources(enriched ?? payload);
  }

  @override
  Future<void> setScreenShare(
    bool enabled, {
    VoiceScreenShareOptions? options,
  }) async {
    final local = _room?.localParticipant;
    if (_closed || local == null) return;
    if (enabled && !canSpeak) {
      throw const YapinApiException(
        'You do not have permission to share your screen here.',
      );
    }
    if (!enabled) {
      try {
        await local.setScreenShareEnabled(false, captureScreenAudio: false);
      } on Object catch (error) {
        throw YapinApiException(
          'Could not stop sharing your screen.',
          details: error.toString(),
        );
      }
      _syncScreenShares();
      if (_closed) return;
      if (local.isScreenShareEnabled()) {
        throw const YapinApiException('The screen share did not stop.');
      }
      return;
    }

    if (local.isScreenShareEnabled()) {
      await local.setScreenShareEnabled(false, captureScreenAudio: false);
      if (_closed) return;
    }

    if (options == null) {
      try {
        await local.setScreenShareEnabled(true, captureScreenAudio: false);
      } on Object catch (error) {
        throw YapinApiException(
          'Could not start sharing your screen. Check screen-recording permission.',
          details: error.toString(),
        );
      }
      _syncScreenShares();
      if (_closed) return;
      if (!local.isScreenShareEnabled()) {
        throw const YapinApiException('The screen share did not start.');
      }
      return;
    }

    final fps = normalizeVoiceScreenShareFps(options.fps);
    final maxBitrate = options.resolution.maxBitrateForFps(fps);
    final targetWidth = options.resolution.maxWidth ?? options.sourceWidth ?? 1920;
    final targetHeight =
        options.resolution.maxHeight ?? options.sourceHeight ?? 1080;
    String? effectiveSourceId = options.sourceId;
    if (VoiceAudioBridge.isMacOS) {
      if (options.sourceKind == VoiceScreenShareSourceKind.screen &&
          options.isMainDisplay) {
        // Bypass RTCDesktopMediaList completely for the main display so
        // FlutterRTCDesktopCapturer uses FlutterScreenCaptureKitCapturer directly.
        effectiveSourceId = null;
      } else if (effectiveSourceId != null && effectiveSourceId.isNotEmpty) {
        // Since the picker lists sources natively on macOS 14+, prime only
        // the selected source type once so getSourceById can locate it.
        final type = options.sourceKind == VoiceScreenShareSourceKind.screen
            ? rtc.SourceType.Screen
            : rtc.SourceType.Window;
        try {
          await rtc.desktopCapturer.getSources(types: [type]);
        } on Object {
          // Proceeding lets createScreenShareTrack surface a clean error.
        }
        if (_closed) return;
      }
    }
    final captureOptions = lk.ScreenShareCaptureOptions(
      sourceId: effectiveSourceId,
      maxFrameRate: fps.toDouble(),
      captureScreenAudio: false,
      params: lk.VideoParameters(
        dimensions: lk.VideoDimensions(targetWidth, targetHeight),
        encoding: lk.VideoEncoding(
          maxBitrate: maxBitrate,
          maxFramerate: fps,
        ),
      ),
    );

    lk.LocalVideoTrack? track;
    try {
      track = await lk.LocalVideoTrack.createScreenShareTrack(captureOptions);
      if (_closed) {
        await track.dispose();
        return;
      }
      final motion = options.mode == VoiceScreenShareMode.motion;
      final publishOptions = lk.VideoPublishOptions(
        videoCodec: motion ? 'h264' : 'vp8',
        simulcast: motion,
        degradationPreference: motion
            ? lk.DegradationPreference.maintainFramerate
            : lk.DegradationPreference.maintainResolution,
        screenShareEncoding: lk.VideoEncoding(
          maxBitrate: maxBitrate,
          maxFramerate: fps,
        ),
      );
      final pub = await local.publishVideoTrack(
        track,
        publishOptions: publishOptions,
      );
      track = null;
      if (_closed) return;

      if (options.resolution != VoiceScreenShareResolution.source &&
          options.sourceWidth != null &&
          options.sourceHeight != null &&
          options.sourceWidth! > 0 &&
          options.sourceHeight! > 0) {
        final rawScale = math.max(
          1.0,
          math.max(
            options.sourceWidth! / targetWidth,
            options.sourceHeight! / targetHeight,
          ),
        );
        final sender = pub.track?.sender;
        if (rawScale > 1.05 && sender != null) {
          final evenScale = _evenScaleDownBy(
            options.sourceWidth!,
            options.sourceHeight!,
            rawScale,
          );
          try {
            final params = sender.parameters;
            final encodings = params.encodings;
            if (encodings != null && encodings.isNotEmpty) {
              for (final encoding in encodings) {
                if (encoding.scaleResolutionDownBy == null ||
                    encoding.scaleResolutionDownBy! < evenScale) {
                  encoding.scaleResolutionDownBy = evenScale;
                }
              }
              await sender.setParameters(params);
            }
          } on Object {
            // Encoder implementations vary in runtime scale adjustment support.
          }
        }
      }
    } on Object catch (error) {
      if (track != null) {
        try {
          await track.dispose();
        } on Object {
          // Track already cleaned up.
        }
      }
      throw YapinApiException(
        'Could not start sharing your screen. Check screen-recording permission.',
        details: error.toString(),
      );
    }

    _syncScreenShares();
    if (_closed) return;
    if (!local.isScreenShareEnabled()) {
      throw const YapinApiException('The screen share did not start.');
    }
  }

  double _evenScaleDownBy(int sourceW, int sourceH, double targetScale) {
    final targetW = (sourceW / targetScale).round();
    for (var delta = 0; delta <= 16; delta++) {
      final scale = sourceW / math.max(2, targetW + delta);
      final w = sourceW ~/ scale;
      final h = sourceH ~/ scale;
      if (w % 2 == 0 && h % 2 == 0) return scale;
    }
    return targetScale;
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
    if (input) {
      _configuredInputId = id;
      _usingFallbackInput = false;
    } else {
      _configuredOutputId = id;
      _usingFallbackOutput = false;
    }
    await _applyDevice(input: input, id: id);
  }

  Future<void> _applyDevice({required bool input, required String id}) async {
    final room = _room;
    if (_closed || room == null) return;
    final kind = input ? 'audioinput' : 'audiooutput';
    if (input) {
      final change = _routeDevice(room, id, kind: kind, input: true).then((_) {
        if (_closed) return;
        _inputId = id;
        final track = room.localParticipant
            ?.getTrackPublicationBySource(lk.TrackSource.microphone)
            ?.track;
        if (track is lk.LocalAudioTrack) {
          track.currentOptions = track.currentOptions.copyWith(
            deviceId: id.isEmpty ? null : id,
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
      await _routeDevice(room, id, kind: kind, input: false);
      if (!_closed) _outputId = id;
    }
  }

  Future<void> _routeDevice(
    lk.Room room,
    String id, {
    required String kind,
    required bool input,
  }) async {
    if (_closed) return;
    if (VoiceAudioBridge.isMacOS) {
      // flutter_webrtc 1.8.0 executes selectAudioInput/selectAudioOutput
      // synchronously on the macOS main thread, blocking Flutter's UI thread.
      // Windows, Linux, and Web use the standard LiveKit room API below.
      try {
        await VoiceAudioBridge.switchDevice(input: input, id: id);
      } on Object catch (error) {
        throw YapinApiException(
          'That audio device is unavailable.',
          details: error.toString(),
        );
      }
      return;
    }
    lk.MediaDevice? device;
    if (id.isEmpty) {
      final devices = await lk.Hardware.instance.enumerateDevices(type: kind);
      if (_closed) return;
      device =
          devices.where((d) => d.deviceId == 'default').firstOrNull ??
          devices.firstOrNull;
    } else {
      device = lk.MediaDevice(id, '', kind, null);
    }
    if (device == null) {
      throw const YapinApiException('That audio device is unavailable.');
    }
    if (input) {
      await room.setAudioInputDevice(device);
    } else {
      await room.setAudioOutputDevice(device);
    }
  }

  void _resetScreenShares() {
    _screenShareCache.clear();
    _screenShares = const <String, VoiceVideoTrack>{};
    _cameraCache.clear();
    _cameras = const <String, VoiceVideoTrack>{};
  }

  void _syncScreenShares() {
    if (_closed) return;
    final room = _room;
    if (room == null) {
      if (_screenShares.isNotEmpty || _cameras.isNotEmpty) {
        _resetScreenShares();
        _emit(const VoiceMediaEvent(screenShares: {}, cameras: {}));
      }
      return;
    }

    final nextScreens = <String, VoiceVideoTrack>{};
    final activeScreenIds = <String>{};
    final nextCameras = <String, VoiceVideoTrack>{};
    final activeCameraIds = <String>{};
    final remoteOwners = <String>[];

    void registerTrack(
      Map<String, _LiveKitVideoTrack> cache,
      Map<String, VoiceVideoTrack> target,
      Set<String> activeIds,
      String participantId,
      String trackId,
      lk.VideoTrack track,
    ) {
      activeIds.add(trackId);
      final existing = cache[trackId];
      if (existing != null &&
          existing.participantId == participantId &&
          identical(existing.track, track)) {
        target[participantId] = existing;
        return;
      }
      final wrapped = _LiveKitVideoTrack(
        participantId: participantId,
        trackId: trackId,
        track: track,
      );
      cache[trackId] = wrapped;
      target[participantId] = wrapped;
    }

    final local = room.localParticipant;
    if (local != null) {
      final screenPub = local.getTrackPublicationBySource(
        lk.TrackSource.screenShareVideo,
      );
      final screenTrack = screenPub?.track;
      if (screenPub != null &&
          !screenPub.muted &&
          screenTrack is lk.LocalVideoTrack) {
        final trackId = screenPub.sid.isNotEmpty
            ? screenPub.sid
            : (screenTrack.sid ?? '${local.identity}:screen');
        registerTrack(
          _screenShareCache,
          nextScreens,
          activeScreenIds,
          local.identity,
          trackId,
          screenTrack,
        );
      }

      final cameraPub = local.getTrackPublicationBySource(
        lk.TrackSource.camera,
      );
      final cameraTrack = cameraPub?.track;
      if (cameraPub != null &&
          !cameraPub.muted &&
          cameraTrack is lk.LocalVideoTrack) {
        final trackId = cameraPub.sid.isNotEmpty
            ? cameraPub.sid
            : (cameraTrack.sid ?? '${local.identity}:camera');
        registerTrack(
          _cameraCache,
          nextCameras,
          activeCameraIds,
          local.identity,
          trackId,
          cameraTrack,
        );
      }
    }

    for (final peer in room.remoteParticipants.values) {
      if (!_hasPeerKey(peer)) continue;
      final ownerId = _ownerIdentity(peer.identity);
      if (ownerId == local?.identity) continue;
      for (final publication in peer.videoTrackPublications) {
        if (publication.muted || !publication.subscribed) continue;
        if (publication.encryptionType == lk.EncryptionType.kNone) continue;
        final track = publication.track;
        if (track is! lk.RemoteVideoTrack) continue;
        if (publication.source == lk.TrackSource.screenShareVideo) {
          final trackId = publication.sid.isNotEmpty
              ? publication.sid
              : (track.sid ?? '$ownerId:screen');
          registerTrack(
            _screenShareCache,
            nextScreens,
            activeScreenIds,
            ownerId,
            trackId,
            track,
          );
          if (!remoteOwners.contains(ownerId)) remoteOwners.add(ownerId);
        } else if (publication.source == lk.TrackSource.camera) {
          final trackId = publication.sid.isNotEmpty
              ? publication.sid
              : (track.sid ?? '$ownerId:camera');
          registerTrack(
            _cameraCache,
            nextCameras,
            activeCameraIds,
            ownerId,
            trackId,
            track,
          );
        }
      }
    }

    _screenShareCache.removeWhere((id, _) => !activeScreenIds.contains(id));
    _cameraCache.removeWhere((id, _) => !activeCameraIds.contains(id));

    final watched = remoteOwners.take(8).toList();
    if (_ready &&
        local != null &&
        (watched.length != _lastWatchedIds.length ||
            Iterable<int>.generate(
              watched.length,
            ).any((i) => watched[i] != _lastWatchedIds[i]))) {
      _lastWatchedIds = watched;
      unawaited(
        local
            .publishData(
              utf8.encode(
                jsonEncode(<String, Object>{'t': 'watch', 'w': watched}),
              ),
              reliable: true,
            )
            .catchError((Object _) {}),
      );
    }

    final screensChanged =
        _screenShares.length != nextScreens.length ||
        nextScreens.entries.any(
          (entry) => _screenShares[entry.key]?.trackId != entry.value.trackId,
        );
    final camerasChanged =
        _cameras.length != nextCameras.length ||
        nextCameras.entries.any(
          (entry) => _cameras[entry.key]?.trackId != entry.value.trackId,
        );

    if (!screensChanged && !camerasChanged) return;

    if (screensChanged) {
      _screenShares = Map<String, VoiceVideoTrack>.unmodifiable(nextScreens);
    }
    if (camerasChanged) {
      _cameras = Map<String, VoiceVideoTrack>.unmodifiable(nextCameras);
    }
    _emit(
      VoiceMediaEvent(
        screenShares: screensChanged ? _screenShares : null,
        cameras: camerasChanged ? _cameras : null,
      ),
    );
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _deviceChangeTimer?.cancel();
    _rotateTimer?.cancel();
    _activateTimer?.cancel();
    _normalizationTick?.cancel();
    _appliedVolumes.clear();
    _receivedRawKeys.clear();
    _resetScreenShares();
    _lastWatchedIds = const <String>[];
    await _hwDeviceSub?.cancel();
    await _disposeAllFallbackCryptors();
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
    WidgetBuilder? placeholderBuilder,
  }) {
    return _LiveKitVideoSurface(
      key: key,
      track: track,
      fit: fit,
      mirror: mirror,
      placeholderBuilder: placeholderBuilder,
    );
  }
}

class _LiveKitVideoSurface extends StatefulWidget {
  const _LiveKitVideoSurface({
    super.key,
    required this.track,
    required this.fit,
    required this.mirror,
    this.placeholderBuilder,
  });

  final lk.VideoTrack track;
  final BoxFit fit;
  final bool mirror;
  final WidgetBuilder? placeholderBuilder;

  @override
  State<_LiveKitVideoSurface> createState() => _LiveKitVideoSurfaceState();
}

class _LiveKitVideoSurfaceState extends State<_LiveKitVideoSurface> {
  rtc.RTCVideoRenderer? _renderer;
  VoidCallback? _trackListener;
  // ignore: invalid_use_of_internal_member
  late dynamic _viewRegistration;
  rtc.MediaStream? _boundStream;
  String? _boundTrackId;
  bool _disposed = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    // ignore: invalid_use_of_internal_member
    _viewRegistration = widget.track.addViewRegistration();
    unawaited(_initRenderer());
  }

  Future<void> _initRenderer() async {
    final generation = ++_generation;
    final renderer = rtc.RTCVideoRenderer();
    await renderer.initialize();
    if (_disposed || generation != _generation) {
      await renderer.dispose();
      return;
    }
    _renderer = renderer;
    await _attachTrack(generation, renderer, widget.track);
    if (mounted) setState(() {});
  }

  void _detachTrackListener(lk.VideoTrack track) {
    final listener = _trackListener;
    _trackListener = null;
    if (listener != null) {
      track.removeListener(listener);
    }
  }

  Future<void> _attachTrack(
    int generation,
    rtc.RTCVideoRenderer renderer,
    lk.VideoTrack track,
  ) async {
    _detachTrackListener(track);
    _boundStream = track.mediaStream;
    _boundTrackId = track.mediaStreamTrack.id;
    try {
      await renderer.setSrcObject(
        stream: _boundStream,
        trackId: _boundTrackId,
      );
    } on Object {
      // Fallback if the underlying stream is already tearing down.
    }
    if (_disposed || generation != _generation) return;
    void onTrackChanged() {
      if (_disposed || generation != _generation) return;
      final stream = track.mediaStream;
      final trackId = track.mediaStreamTrack.id;
      if (identical(stream, _boundStream) && trackId == _boundTrackId) return;
      _boundStream = stream;
      _boundTrackId = trackId;
      unawaited(
        renderer
            .setSrcObject(stream: stream, trackId: trackId)
            .catchError((Object _) {}),
      );
    }

    _trackListener = onTrackChanged;
    track.addListener(onTrackChanged);
  }

  @override
  void didUpdateWidget(covariant _LiveKitVideoSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.track, widget.track)) {
      _detachTrackListener(oldWidget.track);
      // ignore: invalid_use_of_internal_member
      oldWidget.track.removeViewRegistration(_viewRegistration);
      // ignore: invalid_use_of_internal_member
      _viewRegistration = widget.track.addViewRegistration();
      final renderer = _renderer;
      if (renderer != null) {
        final generation = ++_generation;
        unawaited(_attachTrack(generation, renderer, widget.track));
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    ++_generation;
    _detachTrackListener(widget.track);
    // ignore: invalid_use_of_internal_member
    widget.track.removeViewRegistration(_viewRegistration);
    final renderer = _renderer;
    _renderer = null;
    if (renderer != null) {
      unawaited(
        renderer
            .setSrcObject(stream: null)
            .catchError((Object _) {})
            .then((_) => renderer.dispose().catchError((Object _) {})),
      );
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) {
        // ignore: invalid_use_of_internal_member
        widget.track.onVideoViewBuild?.call();
      }
    });

    final renderer = _renderer;
    if (renderer == null) {
      return widget.placeholderBuilder?.call(context) ??
          const SizedBox.shrink();
    }

    final objectFit = widget.fit == BoxFit.cover
        ? rtc.RTCVideoViewObjectFit.RTCVideoViewObjectFitCover
        : rtc.RTCVideoViewObjectFit.RTCVideoViewObjectFitContain;

    return KeyedSubtree(
      // ignore: invalid_use_of_internal_member
      key: _viewRegistration.key as Key,
      child: ValueListenableBuilder<rtc.RTCVideoValue>(
        valueListenable: renderer,
        builder: (context, value, _) {
          final hasFrame =
              value.renderVideo && value.width > 0 && value.height > 0;
          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              rtc.RTCVideoView(
                renderer,
                objectFit: objectFit,
                mirror: widget.mirror,
                filterQuality: FilterQuality.medium,
              ),
              if (!hasFrame)
                widget.placeholderBuilder?.call(context) ??
                    const SizedBox.shrink(),
            ],
          );
        },
      ),
    );
  }
}
