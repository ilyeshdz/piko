import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piko/app/theme.dart';
import 'package:piko/core/models/channel.dart';
import 'package:piko/core/models/profile.dart';
import 'package:piko/core/models/server.dart';
import 'package:piko/core/network/yapin_voice_api.dart';
import 'package:piko/core/realtime/realtime_models.dart';
import 'package:piko/core/repositories/workspace_repository.dart';
import 'package:piko/core/voice/voice_audio_preferences.dart';
import 'package:piko/core/voice/voice_mic_test.dart';
import 'package:piko/core/voice/voice_session.dart';
import 'package:piko/features/settings/settings_controller.dart';
import 'package:piko/features/voice/voice_call_stage.dart';
import 'package:piko/features/voice/voice_camera_dialog.dart';
import 'package:piko/features/voice/voice_controller.dart';
import 'package:piko/features/voice/voice_mic_test_controller.dart';
import 'package:piko/features/voice/voice_screen_share_dialog.dart';
import 'package:piko/features/voice/voice_settings.dart';
import 'package:piko/features/workspace/widgets/profile_popover.dart';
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
    profiles: <String, YapinProfile>{
      'me': YapinProfile(id: 'me', username: 'tester', displayName: 'Tester'),
    },
  );
}

class _Repository extends DemoWorkspaceRepository {
  final session = _Session();
  final gateway = StreamController<RealtimeEvent>.broadcast();
  final reports = <(String?, bool, bool)>[];
  final sharingReports = <bool>[];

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
    bool sharing = false,
  }) {
    reports.add((channelId, muted, deafened));
    sharingReports.add(sharing);
    return true;
  }
}

class _Session implements VoiceSession {
  final stream = StreamController<VoiceMediaEvent>.broadcast();
  final actions = <Object>[];
  final appliedAudio = <VoiceAudioPreferences>[];
  bool failMicrophone = false;
  bool failMicrophoneStop = false;
  bool failCamera = false;
  bool failScreenShare = false;
  bool failDeafen = false;
  bool sessionCanSpeak = true;
  @override
  bool microphoneActive = false;
  @override
  bool cameraActive = false;
  @override
  bool screenShareActive = false;
  Completer<void>? microphoneChange;
  Completer<void>? cameraChange;
  Completer<void>? screenShareChange;
  Completer<void>? deviceChange;
  YapinVoiceTicket? ticket;
  VoiceScreenShareOptions? lastScreenShareOptions;
  List<VoiceScreenShareSource> availableSources =
      const <VoiceScreenShareSource>[
        VoiceScreenShareSource(
          id: 'screen-1',
          name: 'Built-in Retina Display',
          kind: VoiceScreenShareSourceKind.screen,
          width: 2880,
          height: 1800,
        ),
        VoiceScreenShareSource(
          id: 'win-1',
          name: 'Code Editor',
          appName: 'VS Code',
          kind: VoiceScreenShareSourceKind.window,
          width: 1920,
          height: 1080,
        ),
      ];

  @override
  bool get canSpeak => sessionCanSpeak;
  @override
  Stream<VoiceMediaEvent> get events => stream.stream;
  @override
  Future<void> connect(
    YapinVoiceTicket ticket, {
    required bool deafened,
    required bool microphoneEnabled,
    required String inputId,
    required String outputId,
  }) async {
    this.ticket = ticket;
    actions.add(('connect', deafened, microphoneEnabled, inputId, outputId));
    cameraActive = false;
    screenShareActive = false;
    microphoneActive = microphoneEnabled && !failMicrophone;
  }

  @override
  Future<void> setAudioPreferences(VoiceAudioPreferences preferences) async =>
      appliedAudio.add(preferences);

  @override
  Future<void> setMicrophone(bool enabled) async {
    if (enabled && failMicrophone) throw StateError('permission denied');
    if (!enabled && failMicrophoneStop) {
      throw StateError('microphone could not stop');
    }
    actions.add(('mic', enabled));
    await microphoneChange?.future;
    microphoneActive = enabled;
  }

  @override
  Future<void> setDeafened(bool deafened) async {
    if (deafened && failDeafen) throw StateError('deafen failed');
    actions.add(('deafen', deafened));
  }

  @override
  Future<void> setCamera(bool enabled) async {
    if (enabled && failCamera) throw StateError('camera denied');
    actions.add(('camera', enabled));
    await cameraChange?.future;
    cameraActive = enabled;
  }

  int listSourcesCalls = 0;

  @override
  Future<List<VoiceScreenShareSource>> listScreenShareSources() async {
    listSourcesCalls++;
    return availableSources;
  }

  @override
  Future<void> setScreenShare(
    bool enabled, {
    VoiceScreenShareOptions? options,
  }) async {
    if (enabled && failScreenShare) throw StateError('screen share denied');
    lastScreenShareOptions = options;
    actions.add(('screen', enabled));
    await screenShareChange?.future;
    screenShareActive = enabled;
  }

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
    expect(repo.session.actions, [('connect', false, true, '', '')]);
    expect(repo.reports, [('lounge', false, false)]);

    await controller.toggleMicrophone();
    await controller.toggleDeafen();
    await controller.toggleDeafen();
    expect(container.read(voiceControllerProvider).call?.muted, isTrue);
    expect(repo.session.actions, [
      ('connect', false, true, '', ''),
      ('mic', false),
      ('deafen', true),
      ('deafen', false),
    ]);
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

      expect(repo.session.actions, [('connect', false, false, '', '')]);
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
    await Future<void>.delayed(Duration.zero);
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
      await Future<void>.delayed(Duration.zero);
      expect(repo.session.actions, [('connect', false, false, '', '')]);
      expect(
        container.read(voiceControllerProvider).call?.effectiveMuted,
        isTrue,
      );

      repo.session.microphoneChange = Completer<void>();
      controller.setTalking(true);
      expect(repo.session.actions.last, ('mic', true));
      controller.setTalking(false);
      repo.session.microphoneChange!.complete();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(repo.session.actions, [
        ('connect', false, false, '', ''),
        ('mic', true),
        ('mic', false),
      ]);
      expect(
        container.read(voiceControllerProvider).call?.effectiveMuted,
        isTrue,
      );
      expect(repo.reports.last, ('lounge', true, false));
      await controller.leave();
    },
  );

  test(
    'unmute failure rolls back to muted and keeps the call connected',
    () async {
      final repo = _Repository();
      final container = _container(repo);
      final controller = container.read(voiceControllerProvider.notifier);
      await controller.join(_channel);
      await controller.toggleMicrophone();
      expect(repo.session.microphoneActive, isFalse);

      repo.session.failMicrophone = true;
      await controller.toggleMicrophone();

      final state = container.read(voiceControllerProvider);
      expect(state.call?.phase, VoicePhase.connected);
      expect(state.call?.muted, isTrue);
      expect(state.call?.effectiveMuted, isTrue);
      expect(state.message, contains('still listen'));
      expect(repo.session.microphoneActive, isFalse);
      expect(
        repo.session.actions.where((action) => action == ('mic', true)),
        isEmpty,
      );
      expect(repo.reports.last, ('lounge', true, false));
    },
  );

  test('failing to stop the microphone disconnects the call', () async {
    final repo = _Repository();
    final container = _container(repo);
    final controller = container.read(voiceControllerProvider.notifier);
    await controller.join(_channel);

    repo.session.failMicrophoneStop = true;
    await controller.toggleMicrophone();

    final state = container.read(voiceControllerProvider);
    expect(state.call, isNull);
    expect(state.message, contains('could not be stopped'));
    expect(repo.reports.last.$1, isNull);
    expect(repo.session.actions.last, 'close');
  });

  test('rapid mute toggles converge on the latest intent', () async {
    final repo = _Repository();
    final container = _container(repo);
    final controller = container.read(voiceControllerProvider.notifier);
    await controller.join(_channel);

    repo.session.microphoneChange = Completer<void>();
    final first = controller.toggleMicrophone();
    final second = controller.toggleMicrophone();
    final third = controller.toggleMicrophone();
    expect(container.read(voiceControllerProvider).call?.muted, isTrue);
    expect(repo.session.microphoneActive, isTrue);

    repo.session.microphoneChange!.complete();
    await Future.wait(<Future<void>>[first, second, third]);

    expect(container.read(voiceControllerProvider).call?.muted, isTrue);
    expect(repo.session.microphoneActive, isFalse);
    expect(repo.session.actions, [
      ('connect', false, true, '', ''),
      ('mic', false),
    ]);
    expect(repo.reports.last, ('lounge', true, false));
  });

  test(
    'deafen failure rolls back while keeping the call and microphone',
    () async {
      final repo = _Repository();
      final container = _container(repo);
      final controller = container.read(voiceControllerProvider.notifier);
      await controller.join(_channel);
      await Future<void>.delayed(Duration.zero);

      repo.session.failDeafen = true;
      await controller.toggleDeafen();

      final state = container.read(voiceControllerProvider);
      expect(state.call?.deafened, isFalse);
      expect(state.message, contains('Could not change'));
      expect(repo.session.microphoneActive, isTrue);
      expect(repo.session.actions, [
        ('connect', false, true, '', ''),
        ('mic', false),
        ('mic', true),
      ]);
      expect(repo.reports.last, ('lounge', false, false));
    },
  );

  test('camera and screen share toggle, fail visibly, and gate on speak permission', () async {
    final repo = _Repository();
    final container = _container(repo);
    final controller = container.read(voiceControllerProvider.notifier);
    await controller.join(_channel);

    repo.session.failCamera = true;
    await controller.toggleCamera();
    var state = container.read(voiceControllerProvider);
    expect(state.call?.cameraActive, isFalse);
    expect(state.message, 'Could not start your camera.');

    repo.session.failCamera = false;
    await controller.toggleCamera();
    state = container.read(voiceControllerProvider);
    expect(state.call?.cameraActive, isTrue);
    expect(repo.session.cameraActive, isTrue);

    repo.session.failScreenShare = true;
    await controller.toggleScreenShare();
    state = container.read(voiceControllerProvider);
    expect(state.call?.screenShareActive, isFalse);
    expect(state.message, 'Could not start sharing your screen.');

    repo.session.failScreenShare = false;
    await controller.toggleScreenShare();
    state = container.read(voiceControllerProvider);
    expect(state.call?.screenShareActive, isTrue);
    expect(repo.session.screenShareActive, isTrue);
    await controller.toggleScreenShare();
    expect(
      container.read(voiceControllerProvider).call?.screenShareActive,
      isFalse,
    );
    await controller.leave();

    final listeningRepo = _Repository();
    listeningRepo.session.sessionCanSpeak = false;
    final listening = _container(listeningRepo);
    final listeningCtrl = listening.read(voiceControllerProvider.notifier);
    await listeningCtrl.join(_channel);
    final listeningCall = listening.read(voiceControllerProvider).call;
    expect(listeningCall?.canSpeak, isFalse);
    expect(listeningCall?.canToggleMedia, isFalse);
    expect(listeningCall?.effectiveMuted, isTrue);
    final actionCount = listeningRepo.session.actions.length;
    await listeningCtrl.toggleCamera();
    await listeningCtrl.toggleScreenShare();
    await listeningCtrl.toggleMicrophone();
    expect(listeningRepo.session.actions.length, actionCount);
  });

  test('decodes the room name from an unverified voice token payload', () {
    String token(Map<String, Object?> payload) {
      final encoded = base64Url
          .encode(utf8.encode(jsonEncode(payload)))
          .replaceAll('=', '');
      return 'eyJhbGciOiJub25lIn0.$encoded.signature';
    }

    expect(
      YapinVoiceTicket.decodeRoomName(token({'room': 'cuttlefish-goby-6x45'})),
      'cuttlefish-goby-6x45',
    );
    expect(
      YapinVoiceTicket.decodeRoomName(
        token({
          'video': {'room': 'nested-room'},
        }),
      ),
      'nested-room',
    );
    expect(YapinVoiceTicket.decodeRoomName('not-a-token'), isNull);
    expect(YapinVoiceTicket.decodeRoomName(token({'room': '   '})), isNull);
  });

  testWidgets(
    'voice call stage shows the more menu, controls, and profile popovers',
    (tester) async {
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

      expect(find.byType(VoiceCallStage), findsOneWidget);
      expect(find.text('In voice chat'), findsOneWidget);
      expect(find.text('Lounge/Test'), findsOneWidget);

      await tester.tap(find.text('Tester (tester)'), buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      expect(find.text('View profile'), findsOneWidget);
      await tester.tap(find.text('View profile'));
      await tester.pumpAndSettle();
      expect(find.byType(MemberProfilePopover), findsOneWidget);
      await tester.tapAt(const Offset(8, 8));
      await tester.pumpAndSettle();
      expect(find.byType(MemberProfilePopover), findsNothing);

      final more = find.byWidgetPredicate(
        (widget) =>
            widget is PikoIconButton && widget.tooltip == 'More voice options',
      );
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(find.text('Grid view'), findsOneWidget);
      expect(find.text('Show my own camera'), findsOneWidget);
      expect(find.text('Show my screen share'), findsOneWidget);
      expect(find.text('Show screen share previews'), findsOneWidget);
      expect(find.text('Show non-video participants'), findsOneWidget);
      expect(find.text('Prioritize speakers'), findsOneWidget);
      expect(find.text('Voice settings'), findsOneWidget);

      await tester.tap(find.text('Grid view'));
      await tester.pumpAndSettle();
      expect(find.text('Grid view'), findsNothing);

      final camera = find.byWidgetPredicate(
        (widget) =>
            widget is PikoIconButton && widget.tooltip == 'Turn on camera',
      );
      await tester.tap(camera);
      await tester.pumpAndSettle();
      expect(find.byType(VoiceCameraDialog), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(VoiceCameraDialog),
          matching: find.text('Turn on camera'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(VoiceCameraDialog), findsNothing);
      expect(
        container.read(voiceControllerProvider).call?.cameraActive,
        isTrue,
      );
      expect(repo.session.cameraActive, isTrue);

      expect(
        find.bySemanticsLabel('Switch input device'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Switch output device'),
        findsOneWidget,
      );

      final share = find.byWidgetPredicate(
        (widget) =>
            widget is PikoIconButton && widget.tooltip == 'Share your screen',
      );
      await tester.tap(share);
      await tester.pumpAndSettle();
      expect(find.byType(VoiceScreenShareDialog), findsOneWidget);
      expect(find.text('Screens (1)'), findsOneWidget);
      expect(find.text('Applications (1)'), findsOneWidget);

      await tester.tap(find.text('Applications (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Code Editor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Smooth motion'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1080p'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('60 fps'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Go live'));
      await tester.pumpAndSettle();

      expect(find.byType(VoiceScreenShareDialog), findsNothing);
      expect(
        container.read(voiceControllerProvider).call?.screenShareActive,
        isTrue,
      );
      expect(repo.session.lastScreenShareOptions?.sourceId, 'win-1');
      expect(
        repo.session.lastScreenShareOptions?.mode,
        VoiceScreenShareMode.motion,
      );
      expect(
        repo.session.lastScreenShareOptions?.resolution,
        VoiceScreenShareResolution.r1080p,
      );
      expect(repo.session.lastScreenShareOptions?.fps, 60);
      expect(
        container.read(settingsControllerProvider).voiceScreenShare,
        const VoiceScreenSharePreferences(
          mode: VoiceScreenShareMode.motion,
          resolution: VoiceScreenShareResolution.r1080p,
          fps: 60,
        ),
      );
      expect(repo.sharingReports.last, isTrue);

      await tester.tap(
        find.descendant(
          of: find.byType(VoiceCallStage),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is PikoIconButton &&
                widget.tooltip == 'Disconnect from voice',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(VoiceCallStage), findsNothing);
      expect(find.text('Join voice'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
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
    expect(find.text('In voice chat'), findsOneWidget);
    expect(find.text('Lounge/Test'), findsOneWidget);
    expect(repo.reports.last, ('lounge', false, false));
    final disconnect = find.descendant(
      of: find.byType(VoiceCallStage),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is PikoIconButton &&
            widget.tooltip == 'Disconnect from voice',
      ),
    );
    await tester.tap(disconnect);
    await tester.pumpAndSettle();
    expect(find.text('In voice chat'), findsNothing);
    expect(find.text('Join voice'), findsOneWidget);
    expect(repo.reports.last.$1, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('screen-share tracks update state and clear on reconnect and leave', () async {
    final repo = _Repository();
    final container = _container(repo);
    final controller = container.read(voiceControllerProvider.notifier);
    await controller.join(_channel);

    const track = _FakeVideoTrack(
      participantId: 'peer-1',
      trackId: 'screen-track-1',
      label: 'Peer screen',
    );
    repo.session.stream.add(
      const VoiceMediaEvent(screenShares: {'peer-1': track}),
    );
    await Future<void>.delayed(Duration.zero);

    expect(
      container.read(voiceControllerProvider).screenShares['peer-1']?.trackId,
      'screen-track-1',
    );

    repo.session.stream.add(
      const VoiceMediaEvent(status: VoiceMediaStatus.reconnecting),
    );
    await Future<void>.delayed(Duration.zero);
    expect(container.read(voiceControllerProvider).screenShares, isEmpty);

    repo.session.stream.add(
      const VoiceMediaEvent(
        status: VoiceMediaStatus.connected,
        screenShares: {'peer-1': track},
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(
      container.read(voiceControllerProvider).screenShares['peer-1']?.trackId,
      'screen-track-1',
    );

    await controller.leave();
    expect(container.read(voiceControllerProvider).screenShares, isEmpty);
  });

  testWidgets('voice call stage renders live remote screen-share track', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _Repository();
    final container = _container(repo);
    final controller = container.read(voiceControllerProvider.notifier);
    unawaited(controller.join(_channel));
    const track = _FakeVideoTrack(
      participantId: 'peer-1',
      trackId: 'screen-track-1',
      label: 'LIVE SCREEN SHARE',
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                final call = ref.watch(voiceControllerProvider).call;
                if (call == null) return const SizedBox.shrink();
                return VoiceCallStage(
                  state: ref.watch(workspaceControllerProvider),
                  channel: _channel,
                  call: call,
                  onOpenMember: (_, _) {},
                  onOpenSettings: () {},
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    repo.gateway.add(
      const RtVoiceRoster(
        serverId: 's1',
        members: [
          RtVoiceMember(
            userId: 'peer-1',
            channelId: 'lounge',
            muted: false,
            deafened: false,
            sharing: true,
          ),
        ],
      ),
    );
    repo.session.stream.add(
      const VoiceMediaEvent(screenShares: {'peer-1': track}),
    );
    await tester.pumpAndSettle();

    expect(find.text('LIVE SCREEN SHARE'), findsOneWidget);
    expect(find.byKey(const ValueKey('screen:screen-track-1')), findsOneWidget);

    repo.session.stream.add(const VoiceMediaEvent(screenShares: {}));
    await tester.pumpAndSettle();
    expect(find.text('LIVE SCREEN SHARE'), findsNothing);
    expect(find.text('Screen share'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('rapid device selections coalesce onto the latest device and work outside calls', () async {
    final repo = _Repository();
    final container = _container(repo);
    final controller = container.read(voiceControllerProvider.notifier);

    expect(await controller.selectDevice(input: true, id: 'mic-outside'), isTrue);
    expect(container.read(settingsControllerProvider).voiceInputId, 'mic-outside');

    await controller.join(_channel);
    repo.session.deviceChange = Completer<void>();
    final first = controller.selectDevice(input: true, id: 'mic-1');
    final second = controller.selectDevice(input: true, id: 'mic-2');
    expect(await first, isFalse);

    repo.session.deviceChange!.complete();
    expect(await second, isTrue);
    expect(container.read(settingsControllerProvider).voiceInputId, 'mic-2');
    expect(
      repo.session.actions.where((a) => a == ('device', true, 'mic-2')),
      isNotEmpty,
    );
  });

  test('external screen share stop and mic drop update call state without disconnecting', () async {
    final repo = _Repository();
    final container = _container(repo);
    final controller = container.read(voiceControllerProvider.notifier);
    await controller.join(_channel);

    await controller.toggleScreenShare(
      options: const VoiceScreenShareOptions(
        sourceId: 'screen-1',
        mode: VoiceScreenShareMode.detail,
        resolution: VoiceScreenShareResolution.r720p,
        fps: 30,
      ),
    );
    expect(container.read(voiceControllerProvider).call?.screenShareActive, isTrue);
    expect(repo.sharingReports.last, isTrue);

    repo.session.stream.add(const VoiceMediaEvent(screenShareActive: false));
    await Future<void>.delayed(Duration.zero);
    expect(container.read(voiceControllerProvider).call?.screenShareActive, isFalse);
    expect(repo.sharingReports.last, isFalse);

    repo.session.stream.add(
      const VoiceMediaEvent(
        microphoneActive: false,
        message: 'Your microphone disconnected. Unmute to try again.',
      ),
    );
    await Future<void>.delayed(Duration.zero);
    final state = container.read(voiceControllerProvider);
    expect(state.call, isNotNull);
    expect(state.call?.phase, VoicePhase.connected);
    expect(state.call?.muted, isTrue);
    expect(state.message, contains('microphone disconnected'));
  });

  test('live mic test streams levels, updates loopback, restarts on device change, and stops on call join', () async {
    final repo = _Repository();
    final runner = _FakeMicTestRunner();
    final container = ProviderContainer(
      overrides: [
        workspaceRepositoryProvider.overrideWithValue(repo),
        workspaceControllerProvider.overrideWith(_Workspace.new),
        voiceMicTestRunnerProvider.overrideWithValue(runner),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await repo.dispose();
      await runner.dispose();
    });

    final micSub = container.listen(voiceMicTestControllerProvider, (_, _) {});
    addTearDown(micSub.close);
    final micTest = container.read(voiceMicTestControllerProvider.notifier);
    final settings = container.read(settingsControllerProvider.notifier);
    await micTest.start();

    expect(
      container.read(voiceMicTestControllerProvider).phase,
      MicTestPhase.active,
    );
    expect(runner.startCount, 1);

    runner.emitLevel(0.62);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(voiceMicTestControllerProvider).level, 0.62);

    settings.setVoiceAudio(const VoiceAudioPreferences(playTestBack: false));
    await Future<void>.delayed(Duration.zero);
    expect(runner.lastUpdated?.playTestBack, isFalse);

    settings.setVoiceDevice(input: true, id: 'usb-mic');
    await Future<void>.delayed(Duration.zero);
    expect(runner.startCount, 2);
    expect(runner.lastInputId, 'usb-mic');

    await container.read(voiceControllerProvider.notifier).join(_channel);
    await Future<void>.delayed(Duration.zero);
    expect(
      container.read(voiceMicTestControllerProvider).phase,
      MicTestPhase.idle,
    );
    expect(runner.stopCount, greaterThanOrEqualTo(1));
  });

  testWidgets('clicking a screen-share preview chip switches the active stream', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _Repository();
    final container = ProviderContainer(
      overrides: [
        workspaceRepositoryProvider.overrideWithValue(repo),
        workspaceControllerProvider.overrideWith(_MultiPeerWorkspace.new),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await repo.dispose();
    });

    unawaited(container.read(voiceControllerProvider.notifier).join(_channel));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: PikoTheme.forPreset(PikoThemePreset.oled),
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                final call = ref.watch(voiceControllerProvider).call;
                if (call == null) return const SizedBox.shrink();
                return VoiceCallStage(
                  state: ref.watch(workspaceControllerProvider),
                  channel: _channel,
                  call: call,
                  onOpenMember: (_, _) {},
                  onOpenSettings: () {},
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    repo.gateway.add(
      const RtVoiceRoster(
        serverId: 's1',
        members: [
          RtVoiceMember(
            userId: 'peer-1',
            channelId: 'lounge',
            muted: false,
            deafened: false,
            sharing: true,
          ),
          RtVoiceMember(
            userId: 'peer-2',
            channelId: 'lounge',
            muted: false,
            deafened: false,
            sharing: true,
          ),
        ],
      ),
    );
    repo.session.stream.add(
      const VoiceMediaEvent(
        screenShares: {
          'peer-1': _FakeVideoTrack(
            participantId: 'peer-1',
            trackId: 'screen-peer-1',
            label: 'STREAM ONE',
          ),
          'peer-2': _FakeVideoTrack(
            participantId: 'peer-2',
            trackId: 'screen-peer-2',
            label: 'STREAM TWO',
          ),
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('screen:screen-peer-1')), findsOneWidget);
    final chip = find.bySemanticsLabel('Watch Bob screen share');
    expect(chip, findsOneWidget);
    await tester.tap(chip);
    await tester.pumpAndSettle();

    final aliceBox = tester.getSize(
      find.byKey(const ValueKey('screen:screen-peer-1')),
    );
    final bobBox = tester.getSize(
      find.byKey(const ValueKey('screen:screen-peer-2')),
    );
    expect(bobBox.width, greaterThan(aliceBox.width));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test(
    'repeated voice join/leave and rapid mute/unmute leave clean state',
    () async {
      final repo = _MultiSessionRepository();
      final container = ProviderContainer(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(repo),
          workspaceControllerProvider.overrideWith(_MultiPeerWorkspace.new),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await repo.dispose();
      });

      final ctrl = container.read(voiceControllerProvider.notifier);
      for (var cycle = 0; cycle < 3; cycle++) {
        await ctrl.join(_channel);
        await Future<void>.delayed(Duration.zero);
        expect(container.read(voiceControllerProvider).call?.channelId, 'lounge');

        // Rapid mute/unmute toggling should coalesce cleanly.
        await Future.wait(<Future<void>>[
          ctrl.toggleMicrophone(),
          ctrl.toggleMicrophone(),
          ctrl.toggleMicrophone(),
        ]);
        await ctrl.leave();
        await Future<void>.delayed(Duration.zero);

        final state = container.read(voiceControllerProvider);
        expect(state.call, isNull);
        expect(state.speakers, isEmpty);
        expect(state.screenShares, isEmpty);
        expect(state.cameras, isEmpty);
        expect(repo.sessions.last.actions, contains('close'));
      }
      expect(repo.sessions, hasLength(3));
    },
  );

  testWidgets(
    'VoiceScreenShareDialog loads once without polling, refreshes manually, and forwards main display metadata',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repo = _Repository();
      repo.session.availableSources = const <VoiceScreenShareSource>[
        VoiceScreenShareSource(
          id: 'disp-1',
          name: 'Built-in Retina Display',
          kind: VoiceScreenShareSourceKind.screen,
          width: 2940,
          height: 1846,
          isMainDisplay: true,
        ),
        VoiceScreenShareSource(
          id: 'win-1',
          name: 'Code Editor',
          appName: 'VS Code',
          kind: VoiceScreenShareSourceKind.window,
          width: 1920,
          height: 1080,
        ),
      ];
      final container = ProviderContainer(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(repo),
          workspaceControllerProvider.overrideWith(_MultiPeerWorkspace.new),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await repo.dispose();
      });

      await container.read(voiceControllerProvider.notifier).join(_channel);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: PikoTheme.forPreset(PikoThemePreset.oled),
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => PikoButton(
                  label: 'Open share picker',
                  onPressed: () =>
                      unawaited(handleVoiceScreenShareAction(context, ref)),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open share picker'));
      await tester.pumpAndSettle();
      expect(find.byType(VoiceScreenShareDialog), findsOneWidget);
      expect(repo.session.listSourcesCalls, 1);

      // Must NOT auto-poll every 3 seconds (old RTCDesktopMediaList leak).
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(repo.session.listSourcesCalls, 1);

      // Manual refresh reloads sources on demand.
      await tester.tap(find.bySemanticsLabel('Refresh sources'));
      await tester.pumpAndSettle();
      expect(repo.session.listSourcesCalls, 2);

      // Selecting the main display forwards sourceKind & isMainDisplay.
      await tester.tap(find.text('Built-in Retina Display'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Go live'));
      await tester.pumpAndSettle();

      expect(find.byType(VoiceScreenShareDialog), findsNothing);
      final opts = repo.session.lastScreenShareOptions;
      expect(opts?.sourceId, 'disp-1');
      expect(opts?.sourceKind, VoiceScreenShareSourceKind.screen);
      expect(opts?.isMainDisplay, isTrue);
    },
  );
}

class _MultiSessionRepository extends _Repository {
  final sessions = <_Session>[];

  @override
  VoiceSession createVoiceSession() {
    final created = _Session();
    sessions.add(created);
    return created;
  }

  @override
  Future<void> dispose() async {
    for (final created in sessions) {
      await created.close();
    }
    await super.dispose();
  }
}

class _MultiPeerWorkspace extends WorkspaceController {
  @override
  WorkspaceState build() => const WorkspaceState(
    currentUserId: 'me',
    activeServerId: 's1',
    servers: [_server],
    channels: [_channel],
    profiles: <String, YapinProfile>{
      'me': YapinProfile(id: 'me', username: 'tester', displayName: 'Tester'),
      'peer-1': YapinProfile(id: 'peer-1', username: 'alice', displayName: 'Alice'),
      'peer-2': YapinProfile(id: 'peer-2', username: 'bob', displayName: 'Bob'),
    },
  );
}

class _FakeMicTestRunner implements VoiceMicTestRunner {
  final _levels = StreamController<double>.broadcast();
  int startCount = 0;
  int stopCount = 0;
  String? lastInputId;
  VoiceAudioPreferences? lastUpdated;

  void emitLevel(double level) => _levels.add(level);

  Future<void> dispose() => _levels.close();

  @override
  Stream<double> get levels => _levels.stream;

  @override
  Future<void> start({
    required String inputId,
    required String outputId,
    required VoiceAudioPreferences preferences,
  }) async {
    startCount++;
    lastInputId = inputId;
  }

  @override
  Future<void> update({required VoiceAudioPreferences preferences}) async {
    lastUpdated = preferences;
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }
}

class _FakeVideoTrack implements VoiceVideoTrack {
  const _FakeVideoTrack({
    required this.participantId,
    required this.trackId,
    required this.label,
  });

  @override
  final String participantId;

  @override
  final String trackId;

  final String label;

  @override
  Widget buildView({
    Key? key,
    BoxFit fit = BoxFit.contain,
    bool mirror = false,
    WidgetBuilder? placeholderBuilder,
  }) {
    return ColoredBox(
      key: key,
      color: const Color(0xFF102030),
      child: Center(child: Text(label)),
    );
  }
}
