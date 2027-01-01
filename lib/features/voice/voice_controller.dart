import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/channel.dart';
import '../../core/network/yapin_http_client.dart';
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
    this.phase = VoicePhase.connecting,
    this.canSpeak = false,
    this.busy = false,
    this.pushToTalk = false,
    this.talking = false,
  });

  final String serverId;
  final String channelId;
  final String label;
  final bool muted;
  final bool deafened;
  final VoicePhase phase;
  final bool canSpeak;
  final bool busy;
  final bool pushToTalk;
  final bool talking;

  bool get effectiveMuted =>
      muted || deafened || !canSpeak || (pushToTalk && !talking);
  bool get canChangeAudio => phase == VoicePhase.connected && !busy;

  VoiceCall copyWith({
    bool? muted,
    bool? deafened,
    VoicePhase? phase,
    bool? canSpeak,
    bool? busy,
    bool? pushToTalk,
    bool? talking,
  }) => VoiceCall(
    serverId: serverId,
    channelId: channelId,
    label: label,
    muted: muted ?? this.muted,
    deafened: deafened ?? this.deafened,
    phase: phase ?? this.phase,
    canSpeak: canSpeak ?? this.canSpeak,
    busy: busy ?? this.busy,
    pushToTalk: pushToTalk ?? this.pushToTalk,
    talking: talking ?? this.talking,
  );
}

typedef VoiceDeviceChange = ({bool input, String id});

class VoiceState {
  const VoiceState({
    this.call,
    this.rosters = const {},
    this.speakers = const {},
    this.pendingDevice,
    this.message,
  });

  final VoiceCall? call;
  final Map<String, List<RtVoiceMember>> rosters;
  final Set<String> speakers;
  final VoiceDeviceChange? pendingDevice;
  final String? message;

  VoiceState withCall(VoiceCall? call, {String? message}) {
    final sameCall = call != null && call.channelId == this.call?.channelId;
    return VoiceState(
      call: call,
      rosters: rosters,
      speakers: sameCall && call.phase == VoicePhase.connected
          ? speakers
          : const {},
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
          pendingDevice: pendingDevice,
          message: message,
        );

  VoiceState withPendingDevice(VoiceDeviceChange? change) => VoiceState(
    call: call,
    rosters: rosters,
    speakers: speakers,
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

final voiceDevicesProvider = FutureProvider.autoDispose<VoiceDevices>((ref) {
  final repo = ref.watch(workspaceRepositoryProvider);
  if (repo == null || repo.isDemo) {
    return (
      microphones: const <VoiceDevice>[],
      speakers: const <VoiceDevice>[],
    );
  }
  return LiveKitVoiceSession.devices();
});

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
    state = state.withCall(
      VoiceCall(
        serverId: channel.serverId!,
        channelId: channel.id,
        label: channel.resolveTitle(
          workspace.currentUserId,
          workspace.profiles,
        ),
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
      final session = _session = repo.createVoiceSession();
      _sessionEvents = session.events.listen((event) {
        if (_current(generation) && _session == session) {
          _onMedia(session, event, generation);
        }
      });
      await session.setAudioPreferences(settings.voiceAudio);
      if (!_current(generation) || _session != session) return;
      await session.connect(
        ticket,
        deafened: call.deafened,
        inputId: settings.voiceInputId,
        outputId: settings.voiceOutputId,
      );
      if (!_current(generation) || _session != session) return;

      final allowed = _canSpeak(session, call);
      final active = state.call!.copyWith(
        canSpeak: allowed,
        muted: allowed ? call.muted : true,
        phase: VoicePhase.connected,
        pushToTalk: ref.read(settingsControllerProvider).voiceAudio.pushToTalk,
      );
      final startMicrophone = !active.effectiveMuted;
      _retries = 0;
      state = state.withCall(
        active.copyWith(
          muted: active.muted || startMicrophone,
          busy: startMicrophone,
        ),
        message: state.message,
      );
      _publishPresence();
      if (!startMicrophone) {
        _syncPushToTalk();
        return;
      }

      var started = false;
      try {
        await session.setMicrophone(true);
        started = true;
      } on Object {
        // The user can stay in the call and retry the microphone.
      }
      if (!_current(generation) || _session != session) return;

      final current = state.call!;
      state = state.withCall(
        current.copyWith(muted: !started || !current.canSpeak, busy: false),
        message: started
            ? state.message
            : 'Could not start your microphone. You can still listen.',
      );
      _publishPresence();
      _syncPushToTalk();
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
    if (event.canSpeak != null) _speakPermission(_canSpeak(session, next));
    if (event.status == VoiceMediaStatus.connected) _publishPresence();
  }

  void _speakPermission(bool allowed) {
    final call = state.call;
    if (call == null || call.canSpeak == allowed) return;
    final session = _session;
    state = state.withCall(
      call.copyWith(canSpeak: allowed, muted: allowed ? call.muted : true),
      message: state.message,
    );
    _publishPresence();
    if (!allowed && session != null) {
      unawaited(
        session.setMicrophone(false).catchError((Object _) {
          if (ref.mounted && session == _session) {
            unawaited(
              leave(
                message: 'Voice disconnected because the microphone could not be stopped.',
              ),
            );
          }
        }),
      );
    }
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
      call.copyWith(phase: VoicePhase.reconnecting, busy: false),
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
    // A key-up can arrive while WebRTC is still bringing up the microphone.
    if (!held && call.busy && !call.muted && !call.deafened) {
      final session = _session;
      if (session != null) {
        unawaited(session.setMicrophone(false).catchError((Object _) {}));
      }
    }
    _syncPushToTalk();
  }

  void _syncPushToTalk() {
    final call = state.call;
    if (call == null || !call.canChangeAudio) return;
    final enabled = ref.read(settingsControllerProvider).voiceAudio.pushToTalk;
    final talking = enabled && _talkHeld;
    if (enabled == call.pushToTalk && talking == call.talking) return;
    unawaited(
      _changeAudio(call, call.copyWith(pushToTalk: enabled, talking: talking)),
    );
  }

  Future<void> toggleMicrophone() async {
    final call = state.call;
    if (call == null || !call.canChangeAudio || !call.canSpeak) return;
    final next = call.deafened
        ? call.copyWith(deafened: false, muted: false)
        : call.copyWith(muted: !call.muted);
    await _changeAudio(call, next);
  }

  Future<void> toggleDeafen() async {
    final call = state.call;
    if (call == null || !call.canChangeAudio) return;
    await _changeAudio(call, call.copyWith(deafened: !call.deafened));
  }

  Future<void> _changeAudio(VoiceCall previous, VoiceCall next) async {
    final session = _session;
    final generation = _generation;
    if (session == null) return;
    final muting = next.effectiveMuted && !previous.effectiveMuted;
    final deafening = next.deafened && !previous.deafened;
    state = state.withCall(
      previous.copyWith(
        busy: true,
        muted: muting ? next.muted : previous.muted,
        deafened: previous.deafened || deafening,
        pushToTalk: next.effectiveMuted ? next.pushToTalk : previous.pushToTalk,
        talking: next.effectiveMuted ? next.talking : previous.talking,
      ),
    );
    try {
      final microphone = previous.effectiveMuted != next.effectiveMuted
          ? session.setMicrophone(!next.effectiveMuted)
          : null;
      final deafen = previous.deafened != next.deafened
          ? session.setDeafened(next.deafened)
          : null;
      if (muting || deafening) _publishPresence();
      await Future.wait([?microphone, ?deafen]);
      if (!_current(generation) || _session != session) return;
      final current = state.call!;
      final released = next.pushToTalk && !_talkHeld;
      if ((!current.canSpeak || released) && !next.effectiveMuted) {
        await session.setMicrophone(false);
        if (!_current(generation) || _session != session) return;
      }
      state = state.withCall(
        state.call!.copyWith(
          busy: false,
          muted: next.muted || !current.canSpeak,
          deafened: next.deafened,
          pushToTalk: next.pushToTalk,
          talking: next.talking && !released,
        ),
      );
    } on Object {
      if (!_current(generation) || _session != session) return;
      if (next.effectiveMuted && !previous.effectiveMuted) {
        await leave(
          message:
              'Voice disconnected because the microphone could not be stopped.',
        );
        return;
      }
      state = state.withCall(
        state.call!.copyWith(
          busy: false,
          muted: previous.muted,
          deafened: previous.deafened,
          pushToTalk: previous.pushToTalk,
          talking: previous.talking,
        ),
        message: 'Could not change your microphone or speaker state.',
      );
    }
    _publishPresence();
    if (state.message == null) _syncPushToTalk();
  }

  Future<bool> selectDevice({required bool input, required String id}) async {
    final session = _session;
    final call = state.call;
    if (state.pendingDevice != null || (call != null && !call.canChangeAudio)) {
      return false;
    }
    if (session != null) {
      state = state.withPendingDevice((input: input, id: id));
      try {
        await session.setDevice(input: input, id: id);
      } on Object {
        return false;
      } finally {
        if (ref.mounted && _session == session) {
          state = state.withPendingDevice(null);
        }
      }
      if (!ref.mounted || _session != session) return false;
    }
    ref
        .read(settingsControllerProvider.notifier)
        .setVoiceDevice(input: input, id: id);
    return true;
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
