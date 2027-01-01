import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart' as lk;

import '../../core/models/channel.dart';
import '../../core/network/yapin_http_client.dart';
import '../../core/platform/voice_audio_bridge.dart';
import '../../core/realtime/realtime_models.dart';
import '../../core/voice/livekit_voice_session.dart';
import '../../core/voice/voice_session.dart';
import '../settings/settings_controller.dart';
import '../workspace/workspace_controller.dart';
import '../workspace/workspace_state.dart';

enum VoicePhase { connecting, connected, reconnecting }

class VoiceCall {
  const VoiceCall({
    required this.serverId,
    required this.channelId,
    required this.label,
    required this.muted,
    required this.deafened,
    this.serverName,
    this.roomName,
    this.phase = VoicePhase.connecting,
    this.canSpeak = false,
    this.pushToTalk = false,
    this.talking = false,
    this.cameraActive = false,
    this.screenShareActive = false,
  });

  final String serverId;
  final String channelId;
  final String label;
  final String? serverName;
  final String? roomName;
  final bool muted;
  final bool deafened;
  final VoicePhase phase;
  final bool canSpeak;
  final bool pushToTalk;
  final bool talking;
  final bool cameraActive;
  final bool screenShareActive;

  bool get effectiveMuted =>
      muted || deafened || !canSpeak || (pushToTalk && !talking);
  bool get canChangeAudio => phase == VoicePhase.connected;
  bool get canToggleMedia => phase == VoicePhase.connected && canSpeak;

  VoiceCall copyWith({
    bool? muted,
    bool? deafened,
    String? serverName,
    String? roomName,
    VoicePhase? phase,
    bool? canSpeak,
    bool? pushToTalk,
    bool? talking,
    bool? cameraActive,
    bool? screenShareActive,
  }) => VoiceCall(
    serverId: serverId,
    channelId: channelId,
    label: label,
    serverName: serverName ?? this.serverName,
    roomName: roomName ?? this.roomName,
    muted: muted ?? this.muted,
    deafened: deafened ?? this.deafened,
    phase: phase ?? this.phase,
    canSpeak: canSpeak ?? this.canSpeak,
    pushToTalk: pushToTalk ?? this.pushToTalk,
    talking: talking ?? this.talking,
    cameraActive: cameraActive ?? this.cameraActive,
    screenShareActive: screenShareActive ?? this.screenShareActive,
  );
}

typedef VoiceDeviceChange = ({bool input, String id});

class VoiceState {
  const VoiceState({
    this.call,
    this.rosters = const {},
    this.speakers = const {},
    this.screenShares = const {},
    this.cameras = const {},
    this.pendingDevice,
    this.message,
  });

  final VoiceCall? call;
  final Map<String, List<RtVoiceMember>> rosters;
  final Set<String> speakers;
  final Map<String, VoiceVideoTrack> screenShares;
  final Map<String, VoiceVideoTrack> cameras;
  final VoiceDeviceChange? pendingDevice;
  final String? message;

  VoiceState withCall(VoiceCall? call, {String? message}) {
    final sameCall = call != null && call.channelId == this.call?.channelId;
    final connected = sameCall && call.phase == VoicePhase.connected;
    return VoiceState(
      call: call,
      rosters: rosters,
      speakers: connected ? speakers : const {},
      screenShares: connected ? screenShares : const {},
      cameras: connected ? cameras : const {},
      pendingDevice: sameCall ? pendingDevice : null,
      message: message,
    );
  }

  VoiceState withSpeakers(Set<String> speakers) =>
      setEquals(this.speakers, speakers)
      ? this
      : VoiceState(
          call: call,
          rosters: rosters,
          speakers: Set.unmodifiable(speakers),
          screenShares: screenShares,
          cameras: cameras,
          pendingDevice: pendingDevice,
          message: message,
        );

  VoiceState withScreenShares(Map<String, VoiceVideoTrack> screenShares) {
    if (this.screenShares.length == screenShares.length &&
        screenShares.entries.every(
          (entry) =>
              this.screenShares[entry.key]?.trackId == entry.value.trackId,
        )) {
      return this;
    }
    return VoiceState(
      call: call,
      rosters: rosters,
      speakers: speakers,
      screenShares: Map.unmodifiable(screenShares),
      cameras: cameras,
      pendingDevice: pendingDevice,
      message: message,
    );
  }

  VoiceState withCameras(Map<String, VoiceVideoTrack> cameras) {
    if (this.cameras.length == cameras.length &&
        cameras.entries.every(
          (entry) => this.cameras[entry.key]?.trackId == entry.value.trackId,
        )) {
      return this;
    }
    return VoiceState(
      call: call,
      rosters: rosters,
      speakers: speakers,
      screenShares: screenShares,
      cameras: Map.unmodifiable(cameras),
      pendingDevice: pendingDevice,
      message: message,
    );
  }

  VoiceState withPendingDevice(VoiceDeviceChange? change) => VoiceState(
    call: call,
    rosters: rosters,
    speakers: speakers,
    screenShares: screenShares,
    cameras: cameras,
    pendingDevice: change,
    message: message,
  );

  VoiceState withRoster(String serverId, List<RtVoiceMember> members) {
    final previous = rosters[serverId] ?? const <RtVoiceMember>[];
    if (previous.length == members.length &&
        Iterable<int>.generate(members.length).every(
          (i) => _memberStatus(previous[i]) == _memberStatus(members[i]),
        )) {
      return this;
    }
    final next = {...rosters};
    if (members.isEmpty) {
      next.remove(serverId);
    } else {
      next[serverId] = members;
    }
    return VoiceState(
      call: call,
      rosters: Map.unmodifiable(next),
      speakers: speakers,
      screenShares: screenShares,
      cameras: cameras,
      pendingDevice: pendingDevice,
      message: message,
    );
  }

  static (String, String, bool, bool, bool) _memberStatus(
    RtVoiceMember member,
  ) => (
    member.userId,
    member.channelId,
    member.muted,
    member.deafened,
    member.sharing,
  );
}

final voiceDevicesProvider =
    AsyncNotifierProvider<VoiceDevicesNotifier, VoiceDevices>(
      VoiceDevicesNotifier.new,
    );

class VoiceDevicesNotifier extends AsyncNotifier<VoiceDevices> {
  static const _empty = (
    microphones: <VoiceDevice>[],
    speakers: <VoiceDevice>[],
    defaultMicrophone: null,
    defaultSpeaker: null,
  );

  Timer? _debounce;
  bool _refreshing = false;

  @override
  Future<VoiceDevices> build() async {
    final repo = ref.watch(workspaceRepositoryProvider);
    if (repo == null || repo.isDemo) return _empty;

    void scheduleRefresh() {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 350), () {
        if (ref.mounted) unawaited(refresh());
      });
    }

    final hwSub = lk.Hardware.instance.onDeviceChange.stream.listen(
      (_) => scheduleRefresh(),
    );
    final nativeSub = VoiceAudioBridge.onDevicesChanged.listen(
      (_) => scheduleRefresh(),
    );
    ref.onDispose(() {
      _debounce?.cancel();
      unawaited(hwSub.cancel());
      unawaited(nativeSub.cancel());
    });
    return LiveKitVoiceSession.devices();
  }

  Future<void> refresh() async {
    if (_refreshing) return;
    final repo = ref.read(workspaceRepositoryProvider);
    if (repo == null || repo.isDemo) return;
    _refreshing = true;
    try {
      final next = await LiveKitVoiceSession.devices();
      if (!ref.mounted) return;
      final prev = state.value;
      if (prev == null || !_sameDevices(prev, next)) {
        state = AsyncData(next);
      }
    } on Object {
      // Keep the previously loaded list on transient enumeration errors.
    } finally {
      _refreshing = false;
    }
  }

  static bool _sameDevices(VoiceDevices a, VoiceDevices b) =>
      a.defaultMicrophone == b.defaultMicrophone &&
      a.defaultSpeaker == b.defaultSpeaker &&
      a.microphones.length == b.microphones.length &&
      a.speakers.length == b.speakers.length &&
      Iterable<int>.generate(a.microphones.length).every(
        (i) =>
            a.microphones[i].id == b.microphones[i].id &&
            a.microphones[i].label == b.microphones[i].label,
      ) &&
      Iterable<int>.generate(a.speakers.length).every(
        (i) =>
            a.speakers[i].id == b.speakers[i].id &&
            a.speakers[i].label == b.speakers[i].label,
      );
}

final voiceControllerProvider = NotifierProvider<VoiceController, VoiceState>(
  VoiceController.new,
);

class VoiceController extends Notifier<VoiceState> {
  VoiceSession? _session;
  StreamSubscription<VoiceMediaEvent>? _sessionEvents;
  VoiceRepository? _repo;
  Timer? _retry;
  Timer? _presenceRetry;
  Future<void> _cleanup = Future.value();
  Future<void> _preferenceUpdates = Future.value();
  bool _talkHeld = false;
  int _generation = 0;
  int _retries = 0;
  Uri? _lastServer;
  String? _announcedServer;
  final _pendingClear = <String>{};
  bool _appliedMicrophone = false;
  bool _appliedDeafened = false;
  bool _audioSyncActive = false;
  bool _audioSyncPending = false;
  int _audioSyncGeneration = 0;
  final _audioWaiters = <Completer<void>>[];
  int _cameraRevision = 0;
  int _screenShareRevision = 0;
  final _deviceLoopActive = <bool, bool>{};
  final _queuedDevice = <bool, (String id, Completer<bool> result)>{};
  final _activeDeviceCompleter = <bool, Completer<bool>>{};

  @override
  VoiceState build() {
    final workspace = ref.watch(workspaceRepositoryProvider);
    final repo = workspace is VoiceRepository
        ? workspace as VoiceRepository
        : null;
    _repo = repo;
    final realtime = workspace?.liveEvents.listen((event) {
      if (ref.mounted) _onRealtime(event);
    });
    ref.listen(workspaceControllerProvider, (previous, next) {
      if (previous?.connectionState == RealtimeConnectionState.connected &&
          next.connectionState != RealtimeConnectionState.connected &&
          state.rosters.isNotEmpty) {
        final current = state;
        state = VoiceState(
          call: current.call,
          speakers: current.speakers,
          screenShares: current.screenShares,
          cameras: current.cameras,
          pendingDevice: current.pendingDevice,
          message: current.message,
        );
      }
      final call = state.call;
      if (call == null) return;
      final channel = _channelIn(next, call.channelId);
      if (channel == null || !_canJoin(next, channel)) {
        unawaited(
          leave(message: 'You no longer have access to this voice channel.'),
        );
      } else if (call.canSpeak &&
          !next.hasChannelPermission(channel, 'speak')) {
        _speakPermission(false);
      } else if (!call.canSpeak &&
          (_session?.canSpeak ?? false) &&
          next.hasChannelPermission(channel, 'speak')) {
        _speakPermission(true);
      }
    });
    ref.listen(settingsControllerProvider.select((state) => state.voiceAudio), (
      _,
      audio,
    ) {
      final session = _session;
      if (session != null) {
        _preferenceUpdates = _preferenceUpdates.then((_) async {
          if (!ref.mounted || _session != session) return;
          try {
            await session.setAudioPreferences(audio);
          } on Object {
            if (ref.mounted && _session == session) {
              state = state.withCall(
                state.call,
                message: 'Could not apply the new audio settings.',
              );
            }
          }
        });
      }
      if (!audio.pushToTalk) _talkHeld = false;
      _syncPushToTalk();
    });
    ref.onDispose(() {
      ++_generation;
      _presenceRetry?.cancel();
      _retry?.cancel();
      unawaited(realtime?.cancel());
      final announced = _announcedServer;
      if (announced != null) {
        repo?.sendVoicePresence(
          serverId: announced,
          channelId: null,
          muted: true,
          deafened: false,
        );
      }
      _announcedServer = null;
      _pendingClear.clear();
      _lastServer = null;
      unawaited(_closeSession());
    });
    return const VoiceState();
  }

  YapinChannel? _channelIn(WorkspaceState workspace, String id) =>
      workspace.channels.where((channel) => channel.id == id).firstOrNull;

  bool _canJoin(WorkspaceState workspace, YapinChannel channel) =>
      channel.isVoice &&
      channel.serverId != null &&
      workspace.canViewChannel(channel) &&
      workspace.hasChannelPermission(channel, 'connect');

  bool _canSpeak(VoiceSession session, VoiceCall call) {
    final workspace = ref.read(workspaceControllerProvider);
    final channel = _channelIn(workspace, call.channelId);
    return session.canSpeak &&
        channel != null &&
        workspace.hasChannelPermission(channel, 'speak');
  }

  bool _current(int generation) => ref.mounted && generation == _generation;

  Future<void> join(YapinChannel channel) async {
    final repo = _repo;
    if (repo == null) {
      state = state.withCall(
        state.call,
        message: 'Voice is unavailable in this session.',
      );
      return;
    }
    final workspace = ref.read(workspaceControllerProvider);
    if (!_canJoin(workspace, channel)) {
      state = state.withCall(
        state.call,
        message: 'You cannot join this voice channel.',
      );
      return;
    }
    if (state.call?.channelId == channel.id) return;
    final generation = ++_generation;
    _retry?.cancel();
    _clearPresence();
    _lastServer = null;
    _talkHeld = false;
    _retries = 0;
    final settings = ref.read(settingsControllerProvider);
    final server = workspace.servers
        .where((server) => server.id == channel.serverId)
        .firstOrNull;
    state = state.withCall(
      VoiceCall(
        serverId: channel.serverId!,
        channelId: channel.id,
        label: channel.resolveTitle(
          workspace.currentUserId,
          workspace.profiles,
        ),
        serverName: server?.name,
        muted: settings.joinVoiceMuted || settings.micMuted,
        deafened: settings.deafened,
        pushToTalk: settings.voiceAudio.pushToTalk,
      ),
    );
    await _closeSession();
    if (!_current(generation)) return;
    await _connect(repo, generation);
  }

  Future<void> _connect(VoiceRepository repo, int generation) async {
    final call = state.call;
    if (call == null) return;
    final settings = ref.read(settingsControllerProvider);
    try {
      final ticket = await repo.requestVoiceTicket(
        call.channelId,
        lostServer: _lastServer,
      );
      if (!_current(generation)) return;
      _lastServer = ticket.url;
      final current = state.call;
      if (current != null && ticket.roomName != null) {
        state = state.withCall(
          current.copyWith(roomName: ticket.roomName),
          message: state.message,
        );
      }
      final session = _session = repo.createVoiceSession();
      _sessionEvents = session.events.listen((event) {
        if (_current(generation) && _session == session) {
          _onMedia(session, event, generation);
        }
      });
      await session.setAudioPreferences(settings.voiceAudio);
      if (!_current(generation) || _session != session) return;

      final activeCall = state.call!;
      final pushToTalk = settings.voiceAudio.pushToTalk;
      final talking = pushToTalk && _talkHeld;
      final workspace = ref.read(workspaceControllerProvider);
      final channel = _channelIn(workspace, call.channelId);
      final workspaceCanSpeak =
          channel != null && workspace.hasChannelPermission(channel, 'speak');
      final wantsMicrophone =
          workspaceCanSpeak &&
          !activeCall.muted &&
          !activeCall.deafened &&
          (!pushToTalk || talking);
      await session.connect(
        ticket,
        deafened: activeCall.deafened,
        microphoneEnabled: wantsMicrophone,
        inputId: settings.voiceInputId,
        outputId: settings.voiceOutputId,
      );
      if (!_current(generation) || _session != session) return;

      final connectedCall = state.call!;
      final allowed = _canSpeak(session, connectedCall);
      final microphoneActive = session.microphoneActive;
      final microphoneFailed = wantsMicrophone && allowed && !microphoneActive;
      final updated = connectedCall.copyWith(
        canSpeak: allowed,
        muted: allowed
            ? (wantsMicrophone ? !microphoneActive : connectedCall.muted)
            : true,
        phase: VoicePhase.connected,
        pushToTalk: ref.read(settingsControllerProvider).voiceAudio.pushToTalk,
        talking: pushToTalk && _talkHeld,
        cameraActive: session.cameraActive,
        screenShareActive: session.screenShareActive,
      );
      _appliedMicrophone = microphoneActive;
      _appliedDeafened = updated.deafened;
      _retries = 0;
      state = state.withCall(
        updated,
        message: microphoneFailed
            ? 'Could not start your microphone. You can still listen.'
            : state.message,
      );
      _publishPresence();
      unawaited(_scheduleAudioSync(generation));
    } on Object catch (error) {
      if (!_current(generation)) return;
      if (call.phase == VoicePhase.reconnecting &&
          (error is! YapinApiException ||
              !{401, 403, 404}.contains(error.statusCode))) {
        _scheduleReconnect(generation);
      } else {
        await leave(
          message: error is YapinApiException
              ? error.message
              : 'Could not connect to voice.',
        );
      }
    }
  }

  void _onMedia(VoiceSession session, VoiceMediaEvent event, int generation) {
    final call = state.call;
    if (call == null) return;
    if (event.status == VoiceMediaStatus.disconnected) {
      if (event.retry) {
        _scheduleReconnect(generation);
      } else {
        unawaited(leave(message: event.message));
      }
      return;
    }
    final phase = switch (event.status) {
      VoiceMediaStatus.connected => VoicePhase.connected,
      VoiceMediaStatus.reconnecting => VoicePhase.reconnecting,
      _ => call.phase,
    };
    final next = phase == call.phase ? call : call.copyWith(phase: phase);
    if (!identical(next, call) || event.message != null) {
      state = state.withCall(next, message: event.message ?? state.message);
    }
    final speakers = event.speakers;
    if (speakers != null && phase == VoicePhase.connected) {
      final updated = state.withSpeakers(speakers);
      if (!identical(updated, state)) state = updated;
    }
    final screenShares = event.screenShares;
    if (screenShares != null) {
      final updated = phase == VoicePhase.connected
          ? state.withScreenShares(screenShares)
          : state.withScreenShares(const {});
      if (!identical(updated, state)) state = updated;
    }
    final cameras = event.cameras;
    if (cameras != null) {
      final updated = phase == VoicePhase.connected
          ? state.withCameras(cameras)
          : state.withCameras(const {});
      if (!identical(updated, state)) state = updated;
    }
    if (event.microphoneActive != null ||
        event.cameraActive != null ||
        event.screenShareActive != null) {
      final current = state.call;
      if (current != null) {
        final micActive = event.microphoneActive;
        final nextMuted = micActive == null
            ? current.muted
            : (micActive ? false : (current.pushToTalk ? current.muted : true));
        if (micActive == false) _appliedMicrophone = false;
        if (micActive == true) _appliedMicrophone = true;
        final updated = current.copyWith(
          muted: nextMuted,
          cameraActive: event.cameraActive ?? current.cameraActive,
          screenShareActive:
              event.screenShareActive ?? current.screenShareActive,
        );
        state = state.withCall(updated, message: state.message);
        if (micActive != null || event.screenShareActive != null) {
          _publishPresence();
        }
      }
    }
    if (event.canSpeak != null) _speakPermission(_canSpeak(session, next));
    if (event.status == VoiceMediaStatus.connected) {
      _publishPresence();
      unawaited(_scheduleAudioSync(generation));
    }
  }

  void _speakPermission(bool allowed) {
    final call = state.call;
    if (call == null || call.canSpeak == allowed) return;
    state = state.withCall(
      call.copyWith(
        canSpeak: allowed,
        muted: allowed ? call.muted : true,
        cameraActive: allowed ? call.cameraActive : false,
        screenShareActive: allowed ? call.screenShareActive : false,
      ),
      message: state.message,
    );
    _publishPresence();
    final session = _session;
    if (!allowed && session != null) {
      ++_cameraRevision;
      ++_screenShareRevision;
      unawaited(session.setCamera(false).catchError((Object _) {}));
      unawaited(session.setScreenShare(false).catchError((Object _) {}));
    }
    unawaited(_scheduleAudioSync(_generation));
  }

  void _scheduleReconnect(int generation) {
    final call = state.call;
    final repo = _repo;
    if (call == null || repo == null) return;
    if (_retries >= 5) {
      unawaited(leave(message: 'Could not reconnect to voice.'));
      return;
    }
    final delay = Duration(seconds: 1 << _retries++);
    state = state.withCall(
      call.copyWith(
        phase: VoicePhase.reconnecting,
        cameraActive: false,
        screenShareActive: false,
      ),
      message: state.message,
    );
    state = state.withPendingDevice(null);
    final cleanup = _closeSession();
    _retry?.cancel();
    _retry = Timer(delay, () async {
      await cleanup;
      if (!_current(generation)) return;
      await _connect(repo, generation);
    });
  }

  void setTalking(bool held) {
    final call = state.call;
    if (call == null || !call.pushToTalk) return;
    _talkHeld = held;
    _syncPushToTalk();
  }

  void _syncPushToTalk() {
    final call = state.call;
    if (call == null) return;
    final enabled = ref.read(settingsControllerProvider).voiceAudio.pushToTalk;
    final talking = enabled && _talkHeld;
    if (enabled == call.pushToTalk && talking == call.talking) return;
    state = state.withCall(
      call.copyWith(pushToTalk: enabled, talking: talking),
      message: state.message,
    );
    _publishPresence();
    if (call.phase == VoicePhase.connected && _session != null) {
      unawaited(_scheduleAudioSync(_generation));
    }
  }

  Future<void> toggleMicrophone() {
    final call = state.call;
    if (call == null || !call.canChangeAudio || !call.canSpeak) {
      return Future<void>.value();
    }
    final next = call.deafened
        ? call.copyWith(deafened: false, muted: false)
        : call.copyWith(muted: !call.muted);
    state = state.withCall(next, message: state.message);
    _publishPresence();
    return _scheduleAudioSync(_generation);
  }

  Future<void> toggleDeafen() {
    final call = state.call;
    if (call == null || !call.canChangeAudio) {
      return Future<void>.value();
    }
    state = state.withCall(
      call.copyWith(deafened: !call.deafened),
      message: state.message,
    );
    _publishPresence();
    return _scheduleAudioSync(_generation);
  }

  Future<void> _scheduleAudioSync(int generation) {
    _audioSyncGeneration = generation;
    final waiter = Completer<void>();
    _audioWaiters.add(waiter);
    if (_audioSyncActive) {
      _audioSyncPending = true;
      return waiter.future;
    }
    _audioSyncActive = true;
    unawaited(() async {
      try {
        while (ref.mounted) {
          _audioSyncPending = false;
          final currentGeneration = _audioSyncGeneration;
          try {
            await _reconcileAudio(currentGeneration);
          } on Object {
            break;
          }
          if (!_audioSyncPending || !ref.mounted) break;
        }
      } finally {
        _audioSyncActive = false;
        final waiters = List<Completer<void>>.from(_audioWaiters);
        _audioWaiters.clear();
        for (final waiter in waiters) {
          if (!waiter.isCompleted) waiter.complete();
        }
      }
    }());
    return waiter.future;
  }

  Future<void> _reconcileAudio(int generation) async {
    while (_current(generation)) {
      final session = _session;
      final call = state.call;
      if (session == null ||
          call == null ||
          call.phase != VoicePhase.connected) {
        return;
      }
      final targetMicrophone =
          call.canSpeak &&
          !call.muted &&
          !call.deafened &&
          (!call.pushToTalk || call.talking);
      final targetDeafened = call.deafened;
      final changeMicrophone = targetMicrophone != _appliedMicrophone;
      final changeDeafen = targetDeafened != _appliedDeafened;
      if (!changeMicrophone && !changeDeafen) return;

      Object? microphoneError;
      Object? deafenError;
      Future<void>? microphoneFuture;
      Future<void>? deafenFuture;
      if (changeMicrophone) {
        microphoneFuture = session.setMicrophone(targetMicrophone).catchError((
          Object error,
        ) {
          microphoneError = error;
        });
      }
      if (changeDeafen) {
        deafenFuture = session.setDeafened(targetDeafened).catchError((
          Object error,
        ) {
          deafenError = error;
        });
      }
      await Future.wait([?microphoneFuture, ?deafenFuture]);
      if (!_current(generation) || _session != session) return;

      if (changeMicrophone) {
        if (microphoneError == null) {
          _appliedMicrophone = targetMicrophone;
          if (state.message?.startsWith('Could not start your microphone') ==
                  true ||
              state.message?.startsWith('Your microphone disconnected') ==
                  true) {
            state = state.withCall(state.call, message: null);
          }
        } else if (!targetMicrophone) {
          await leave(
            message:
                'Voice disconnected because the microphone could not be stopped.',
          );
          return;
        } else {
          final current = state.call;
          final stillWantsMicrophone =
              current != null &&
              current.canSpeak &&
              !current.muted &&
              !current.deafened &&
              (!current.pushToTalk || current.talking);
          if (stillWantsMicrophone) {
            state = state.withCall(
              current.copyWith(muted: true),
              message: 'Could not start your microphone. You can still listen.',
            );
            _publishPresence();
          }
        }
      }
      if (changeDeafen) {
        if (deafenError == null) {
          _appliedDeafened = targetDeafened;
        } else {
          final current = state.call;
          if (current != null) {
            state = state.withCall(
              current.copyWith(deafened: _appliedDeafened),
              message: 'Could not change your microphone or speaker state.',
            );
            _publishPresence();
          }
        }
      }
    }
  }

  Future<void> toggleCamera() async {
    final call = state.call;
    final session = _session;
    if (call == null || session == null || !call.canToggleMedia) return;
    final target = !call.cameraActive;
    final generation = _generation;
    final revision = ++_cameraRevision;
    state = state.withCall(
      call.copyWith(cameraActive: target),
      message: state.message,
    );
    try {
      await session.setCamera(target);
      if (!_current(generation) ||
          _session != session ||
          revision != _cameraRevision) {
        return;
      }
      final current = state.call;
      if (current == null) return;
      final actual = session.cameraActive;
      if (current.cameraActive != actual) {
        state = state.withCall(
          current.copyWith(cameraActive: actual),
          message: actual == target
              ? state.message
              : (target
                    ? 'Could not start your camera.'
                    : 'Could not turn off your camera.'),
        );
      } else if (state.message?.contains('camera') == true) {
        state = state.withCall(current, message: null);
      }
    } on Object catch (error) {
      if (!_current(generation) ||
          _session != session ||
          revision != _cameraRevision) {
        return;
      }
      final current = state.call;
      if (current == null) return;
      state = state.withCall(
        current.copyWith(cameraActive: session.cameraActive),
        message: error is YapinApiException
            ? error.message
            : (target
                  ? 'Could not start your camera.'
                  : 'Could not turn off your camera.'),
      );
    }
  }

  Future<List<VoiceScreenShareSource>> listScreenShareSources() async {
    final session = _session;
    if (session == null) return const <VoiceScreenShareSource>[];
    return session.listScreenShareSources();
  }

  Future<void> startScreenShare(VoiceScreenShareOptions options) =>
      toggleScreenShare(options: options);

  Future<void> stopScreenShare() {
    final call = state.call;
    if (call == null || !call.screenShareActive) return Future<void>.value();
    return toggleScreenShare();
  }

  Future<void> toggleScreenShare({VoiceScreenShareOptions? options}) async {
    final call = state.call;
    final session = _session;
    if (call == null || session == null || !call.canToggleMedia) return;
    final target = options != null ? true : !call.screenShareActive;
    final generation = _generation;
    final revision = ++_screenShareRevision;
    state = state.withCall(
      call.copyWith(screenShareActive: target),
      message: state.message,
    );
    _publishPresence();
    try {
      await session.setScreenShare(target, options: options);
      if (!_current(generation) ||
          _session != session ||
          revision != _screenShareRevision) {
        return;
      }
      final current = state.call;
      if (current == null) return;
      final actual = session.screenShareActive;
      if (current.screenShareActive != actual) {
        state = state.withCall(
          current.copyWith(screenShareActive: actual),
          message: actual == target
              ? state.message
              : (target
                    ? 'Could not start sharing your screen.'
                    : 'Could not stop sharing your screen.'),
        );
      } else if (state.message?.contains('screen') == true) {
        state = state.withCall(current, message: null);
      }
      _publishPresence();
    } on Object catch (error) {
      if (!_current(generation) ||
          _session != session ||
          revision != _screenShareRevision) {
        return;
      }
      final current = state.call;
      if (current == null) return;
      state = state.withCall(
        current.copyWith(screenShareActive: session.screenShareActive),
        message: error is YapinApiException
            ? error.message
            : (target
                  ? 'Could not start sharing your screen.'
                  : 'Could not stop sharing your screen.'),
      );
      _publishPresence();
    }
  }

  Future<bool> selectDevice({required bool input, required String id}) {
    final call = state.call;
    if (call != null && !call.canChangeAudio) {
      return Future<bool>.value(false);
    }
    final previous = _queuedDevice.remove(input);
    if (previous != null && !previous.$2.isCompleted) {
      previous.$2.complete(false);
    }
    final activeCompleter = _activeDeviceCompleter.remove(input);
    if (activeCompleter != null && !activeCompleter.isCompleted) {
      activeCompleter.complete(false);
    }
    final completer = Completer<bool>();
    _queuedDevice[input] = (id, completer);
    if (_session != null) {
      state = state.withPendingDevice((input: input, id: id));
    }
    if (_deviceLoopActive[input] != true) {
      _deviceLoopActive[input] = true;
      unawaited(_drainDeviceQueue(input));
    }
    return completer.future;
  }

  Future<void> _drainDeviceQueue(bool input) async {
    try {
      while (ref.mounted) {
        final next = _queuedDevice.remove(input);
        if (next == null) break;
        final (id, completer) = next;
        _activeDeviceCompleter[input] = completer;
        final session = _session;
        var ok = true;
        if (session != null) {
          state = state.withPendingDevice((input: input, id: id));
          try {
            await session.setDevice(input: input, id: id);
          } on Object {
            ok = false;
          }
          if (!ref.mounted || _session != session) {
            if (identical(_activeDeviceCompleter[input], completer)) {
              _activeDeviceCompleter.remove(input);
            }
            if (!completer.isCompleted) completer.complete(false);
            continue;
          }
        } else {
          final workspace = ref.read(workspaceRepositoryProvider);
          if (workspace != null && !workspace.isDemo) {
            await VoiceAudioBridge.switchDevice(
              input: input,
              id: id,
            ).catchError((Object _) => false);
          }
        }
        if (identical(_activeDeviceCompleter[input], completer)) {
          _activeDeviceCompleter.remove(input);
        }
        if (ok && ref.mounted && !completer.isCompleted) {
          ref
              .read(settingsControllerProvider.notifier)
              .setVoiceDevice(input: input, id: id);
          final keyword = input ? 'microphone' : 'speaker';
          if (state.message?.toLowerCase().contains(keyword) == true) {
            state = state.withCall(state.call, message: null);
          }
        }
        if (!completer.isCompleted) completer.complete(ok);
      }
    } finally {
      _activeDeviceCompleter.remove(input);
      _deviceLoopActive[input] = false;
      if (ref.mounted && _queuedDevice.isEmpty) {
        state = state.withPendingDevice(null);
      }
    }
  }

  Future<void> leave({String? message}) async {
    ++_generation;
    _retry?.cancel();
    _lastServer = null;
    _talkHeld = false;
    _clearPresence();
    state = state.withCall(null, message: message);
    await _closeSession();
  }

  Future<void> _closeSession() {
    final session = _session;
    final eventsClosed = _sessionEvents?.cancel();
    _session = null;
    _sessionEvents = null;
    _appliedMicrophone = false;
    _appliedDeafened = false;
    return _cleanup = _cleanup.then((_) async {
      await eventsClosed;
      try {
        await session?.close();
      } on Object {
        // A failed native disconnect must not prevent the next call.
      }
    });
  }

  void _onRealtime(RealtimeEvent event) {
    switch (event) {
      case RtVoiceRoster():
        state = state.withRoster(event.serverId, event.members);
      case RtVoiceElsewhere():
        if (state.call != null) {
          unawaited(leave(message: 'You joined voice on another device.'));
        }
      case RtSubscribed():
        if (event.ok.any((topic) => topic.startsWith('server:'))) {
          _publishPresence();
        }
      case RtRevoked():
        for (final topic in event.topics.where(
          (topic) => topic.startsWith('server:'),
        )) {
          state = state.withRoster(topic.substring(7), const []);
        }
      default:
        break;
    }
  }

  void _clearPresence() {
    _presenceRetry?.cancel();
    final server = _announcedServer;
    if (server == null) return;
    _pendingClear.add(server);
    _announcedServer = null;
    _publishPendingClears();
  }

  void _publishPendingClears() {
    final repo = _repo;
    if (repo == null) return;
    _pendingClear.removeWhere(
      (server) => repo.sendVoicePresence(
        serverId: server,
        channelId: null,
        muted: true,
        deafened: false,
      ),
    );
  }

  void _publishPresence() {
    _presenceRetry?.cancel();
    _publishPendingClears();
    final repo = _repo;
    final call = state.call;
    if (repo == null || call == null || call.phase != VoicePhase.connected) {
      return;
    }
    if (repo.sendVoicePresence(
      serverId: call.serverId,
      channelId: call.channelId,
      muted: call.effectiveMuted,
      deafened: call.deafened,
      sharing: call.screenShareActive,
    )) {
      _announcedServer = call.serverId;
    } else {
      _presenceRetry = Timer(
        const Duration(milliseconds: 1500),
        _publishPresence,
      );
    }
  }
}
