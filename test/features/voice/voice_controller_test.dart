import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/core/network/yapin_voice_api.dart';
import 'package:piko/core/realtime/realtime_models.dart';
import 'package:piko/core/repositories/workspace_repository.dart';
import 'package:piko/core/voice/voice_audio_preferences.dart';
import 'package:piko/core/voice/voice_session.dart';
import 'package:piko/features/settings/settings_controller.dart';
import 'package:piko/features/voice/voice_controller.dart';
import 'package:piko/features/voice/voice_settings.dart';
import 'package:piko/features/workspace/widgets/workspace_shell.dart';
import 'package:piko/features/workspace/workspace_controller.dart';
import 'package:piko/features/workspace/workspace_state.dart';
import 'package:piko/ui/piko_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = YapinChannel(
  id: 'lounge',
  serverId: 's1',
  kind: 'voice',
  name: 'Lounge',
);
const _server = YapinServer(id: 's1', name: 'Test', ownerId: 'me');

class _Workspace extends WorkspaceController {
  @override
  WorkspaceState build() => const WorkspaceState(
    currentUserId: 'me',
    activeServerId: 's1',
    servers: [_server],
    channels: [_channel],
  );
}

class _Repository extends DemoWorkspaceRepository {
  final session = _Session();
  final gateway = StreamController<RealtimeEvent>.broadcast();
  final reports = <(String?, bool, bool)>[];

  @override
  Future<void> dispose() async {
    await gateway.close();
    await session.close();
    await super.dispose();
  }

  @override
  Stream<RealtimeEvent> get liveEvents => gateway.stream;

  @override
  VoiceSession createVoiceSession() => session;

  @override
  bool sendVoicePresence({
    required String serverId,
    required String? channelId,
    required bool muted,
    required bool deafened,
  }) {
    reports.add((channelId, muted, deafened));
    return true;
  }
}

class _Session implements VoiceSession {
  final stream = StreamController<VoiceMediaEvent>.broadcast();
  final actions = <Object>[];
  final appliedAudio = <VoiceAudioPreferences>[];
  bool failMicrophone = false;
  Completer<void>? microphoneChange;
  Completer<void>? deviceChange;

  @override
  bool get canSpeak => true;
  @override
  Stream<VoiceMediaEvent> get events => stream.stream;
  @override
  Future<void> connect(
    YapinVoiceTicket ticket, {
    required bool deafened,
    required String inputId,
    required String outputId,
  }) async {
    actions.add(('connect', deafened, inputId, outputId));
  }

  @override
  Future<void> setAudioPreferences(VoiceAudioPreferences preferences) async =>
      appliedAudio.add(preferences);

  @override
  Future<void> setMicrophone(bool enabled) async {
    if (enabled && failMicrophone) throw StateError('permission denied');
    actions.add(('mic', enabled));
    await microphoneChange?.future;
  }

  @override
  Future<void> setDeafened(bool deafened) async =>
      actions.add(('deafen', deafened));

  @override
  Future<void> setDevice({required bool input, required String id}) async {
    actions.add(('device', input, id));
    await deviceChange?.future;
  }

  @override
  Future<void> close() async {
    if (stream.isClosed) return;
    actions.add('close');
    await stream.close();
  }
}

ProviderContainer _container(_Repository repo) {
  final container = ProviderContainer(
    overrides: [
      workspaceRepositoryProvider.overrideWithValue(repo),
      workspaceControllerProvider.overrideWith(_Workspace.new),
    ],
  );
  addTearDown(() async {
    container.dispose();
    await repo.dispose();
  });
  return container;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('joins, sends live presence, switches device and restores mute across deafen', () async {
    final repo = _Repository();
    final container = _container(repo);
    final controller = container.read(voiceControllerProvider.notifier);
    await controller.join(_channel);

    expect(
      container.read(voiceControllerProvider).call?.phase,
      VoicePhase.connected,
    );
    expect(repo.session.actions, [('connect', false, '', ''), ('mic', true)]);
    expect(repo.reports, [('lounge', true, false), ('lounge', false, false)]);

    await controller.toggleMicrophone();
    await controller.toggleDeafen();
    await controller.toggleDeafen();
    expect(container.read(voiceControllerProvider).call?.muted, isTrue);
    expect(repo.reports.last, ('lounge', true, false));

    await controller.toggleMicrophone();
    expect(
      container.read(voiceControllerProvider).call?.effectiveMuted,
      isFalse,
    );
    expect(
      await controller.selectDevice(input: true, id: 'alternate-mic'),
      isTrue,
    );
    expect(repo.session.actions.last, ('device', true, 'alternate-mic'));

    await controller.leave();
    expect(repo.reports.last, (null, true, false));
    expect(repo.session.actions.last, 'close');
    expect(container.read(voiceControllerProvider).call, isNull);
  });

  test('mic permission failure stays connected, reconnect preserves mute and duplicate session leaves', () async {
    final repo = _Repository()..session.failMicrophone = true;
    final container = _container(repo);
    final controller = container.read(voiceControllerProvider.notifier);
    await controller.join(_channel);

    expect(
      container.read(voiceControllerProvider).call?.effectiveMuted,
      isTrue,
    );
    expect(
      container.read(voiceControllerProvider).message,
      contains('still listen'),
    );

    repo.session.stream.add(
      const VoiceMediaEvent(status: VoiceMediaStatus.reconnecting),
    );
    await Future<void>.delayed(Duration.zero);
    expect(
      container.read(voiceControllerProvider).call?.phase,
      VoicePhase.reconnecting,
    );
    repo.session.stream.add(
      const VoiceMediaEvent(status: VoiceMediaStatus.connected),
    );
    await Future<void>.delayed(Duration.zero);
    expect(repo.reports.last, ('lounge', true, false));

    repo.gateway.add(const RtVoiceElsewhere());
    await Future<void>.delayed(Duration.zero);
    expect(container.read(voiceControllerProvider).call, isNull);
    expect(repo.reports.last.$1, isNull);
  });

  test(
    'join-muted preference keeps capture off until explicit unmute',
    () async {
      final repo = _Repository();
      final container = _container(repo);
      final settings = container.read(settingsControllerProvider.notifier);
      await Future<void>.delayed(Duration.zero);
      settings.setJoinVoiceMuted(true);
      final controller = container.read(voiceControllerProvider.notifier);

      await controller.join(_channel);

      expect(repo.session.actions, [('connect', false, '', '')]);
      expect(repo.reports.last, ('lounge', true, false));
      await controller.toggleMicrophone();
      expect(repo.session.actions.last, ('mic', true));
      await controller.leave();
    },
  );

  test('mute responds during slow device routing and device failures keep preferences', () async {
    final repo = _Repository();
    final container = _container(repo);
    final controller = container.read(voiceControllerProvider.notifier);
    await controller.join(_channel);
    repo.session.deviceChange = Completer<void>();
    repo.session.microphoneChange = Completer<void>();

    final switching = controller.selectDevice(input: true, id: 'alternate-mic');
    expect(container.read(voiceControllerProvider).pendingDevice, (
      input: true,
      id: 'alternate-mic',
    ));
    final muting = controller.toggleMicrophone();
    expect(repo.session.actions.last, ('mic', false));
    expect(
      container.read(voiceControllerProvider).call?.effectiveMuted,
      isTrue,
    );
    expect(repo.reports.last, ('lounge', true, false));

    repo.session.microphoneChange!.complete();
    await muting;
    expect(container.read(voiceControllerProvider).pendingDevice, isNotNull);
    repo.session.deviceChange!.completeError(StateError('device removed'));
    expect(await switching, isFalse);
    expect(container.read(voiceControllerProvider).pendingDevice, isNull);
    expect(container.read(settingsControllerProvider).voiceInputId, isEmpty);
  });

  test('speaker events keep call controls stable', () async {
    final repo = _Repository();
    final container = _container(repo);
    final controller = container.read(voiceControllerProvider.notifier);
    await controller.join(_channel);
    final call = container.read(voiceControllerProvider).call;
    repo.session.stream.add(const VoiceMediaEvent(speakers: {'peer'}));
    await Future<void>.delayed(Duration.zero);
    final state = container.read(voiceControllerProvider);
    expect(state.call, same(call));
    expect(state.speakers, {'peer'});
  });

  test(
    'push-to-talk starts muted and releases even while capture is starting',
    () async {
      final repo = _Repository();
      final container = _container(repo);
      final settings = container.read(settingsControllerProvider.notifier);
      await Future<void>.delayed(Duration.zero);
      settings.setVoiceAudio(const VoiceAudioPreferences(pushToTalk: true));
      final controller = container.read(voiceControllerProvider.notifier);
      await controller.join(_channel);
      expect(repo.session.actions, [('connect', false, '', '')]);
      expect(
        container.read(voiceControllerProvider).call?.effectiveMuted,
        isTrue,
      );

      repo.session.microphoneChange = Completer<void>();
      controller.setTalking(true);
      expect(repo.session.actions.last, ('mic', true));
      controller.setTalking(false);
      expect(repo.session.actions.last, ('mic', false));
      repo.session.microphoneChange!.complete();
      await Future<void>.delayed(Duration.zero);

      expect(
        container.read(voiceControllerProvider).call?.effectiveMuted,
        isTrue,
      );
      expect(repo.reports.last, ('lounge', true, false));
      await controller.leave();
    },
  );

  testWidgets(
    'voice settings apply new volume and processing options to an active session',
    (tester) async {
      final repo = _Repository();
      final container = _container(repo);
      final controller = container.read(voiceControllerProvider.notifier);
      unawaited(controller.join(_channel));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: PikoTheme.forPreset(PikoThemePreset.oled),
            home: const Scaffold(
              body: SingleChildScrollView(child: VoiceSettingsPane()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final volume = tester.widget<PikoSlider>(
        find.byWidgetPredicate(
          (widget) => widget is PikoSlider && widget.label == 'Output volume',
        ),
      );
      volume.onChanged!(140);
      await tester.pump();
      expect(repo.session.appliedAudio.last.outputVolume, 140);

      final processing = find.byType(PikoDropdown<VoiceProcessing>);
      await tester.ensureVisible(processing);
      await tester.pumpAndSettle();
      await tester.tap(processing);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Direct input').last);
      await tester.pumpAndSettle();
      final audio = repo.session.appliedAudio.last;
      expect(audio.processing, VoiceProcessing.direct);
      expect(audio.useEchoCancellation, isFalse);
      expect(audio.useNoiseSuppression, isFalse);
      expect(audio.useAutomaticGain, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('clicking the workspace voice channel joins and disconnects', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _Repository();
    final container = _container(repo);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: const WorkspaceShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lounge'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Voice connected'), findsOneWidget);
    expect(repo.reports.last, ('lounge', false, false));
    final disconnect = find.byWidgetPredicate(
      (widget) =>
          widget is PikoIconButton && widget.tooltip == 'Disconnect from voice',
    );
    await tester.tap(disconnect);
    await tester.pumpAndSettle();
    expect(find.text('Voice connected'), findsNothing);
    expect(repo.reports.last.$1, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
