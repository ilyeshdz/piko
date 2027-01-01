import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/voice/voice_audio_preferences.dart';
import '../../core/voice/voice_mic_test.dart';
import '../settings/settings_controller.dart';
import 'voice_controller.dart';

enum MicTestPhase { idle, starting, active }

typedef MicTestState = ({MicTestPhase phase, double level, String? error});

final voiceMicTestRunnerProvider = Provider<VoiceMicTestRunner>(
  (ref) => NativeVoiceMicTestRunner(),
);

final voiceMicTestControllerProvider =
    NotifierProvider.autoDispose<VoiceMicTestController, MicTestState>(
      VoiceMicTestController.new,
    );

class VoiceMicTestController extends Notifier<MicTestState> {
  late VoiceMicTestRunner _runner;
  StreamSubscription<double>? _levelSub;
  int _revision = 0;

  @override
  MicTestState build() {
    _runner = ref.watch(voiceMicTestRunnerProvider);
    ref.listen(voiceControllerProvider.select((state) => state.call != null), (
      _,
      inCall,
    ) {
      if (inCall) unawaited(stop());
    });
    ref.listen(
      settingsControllerProvider.select((state) => state.voiceAudio),
      (previous, next) {
        if (state.phase != MicTestPhase.active || previous == next) return;
        unawaited(
          _runner.update(preferences: next).catchError((Object _) {}),
        );
      },
    );
    ref.listen(
      settingsControllerProvider.select(
        (state) => (state.voiceInputId, state.voiceOutputId),
      ),
      (previous, next) {
        if (state.phase != MicTestPhase.active || previous == next) return;
        unawaited(_restartForDevice(next.$1, next.$2));
      },
    );
    ref.onDispose(() {
      ++_revision;
      unawaited(_levelSub?.cancel());
      unawaited(_runner.stop().catchError((Object _) {}));
    });
    return (phase: MicTestPhase.idle, level: 0, error: null);
  }

  Future<void> start() async {
    if (state.phase != MicTestPhase.idle ||
        ref.read(voiceControllerProvider).call != null) {
      return;
    }
    final settings = ref.read(settingsControllerProvider);
    await _startWith(
      inputId: settings.voiceInputId,
      outputId: settings.voiceOutputId,
      preferences: settings.voiceAudio,
    );
  }

  Future<void> _restartForDevice(String inputId, String outputId) async {
    final settings = ref.read(settingsControllerProvider);
    await _startWith(
      inputId: inputId,
      outputId: outputId,
      preferences: settings.voiceAudio,
    );
  }

  Future<void> _startWith({
    required String inputId,
    required String outputId,
    required VoiceAudioPreferences preferences,
  }) async {
    final revision = ++_revision;
    await _levelSub?.cancel();
    _levelSub = null;
    state = (phase: MicTestPhase.starting, level: 0, error: null);
    _levelSub = _runner.levels.listen((level) {
      if (ref.mounted &&
          revision == _revision &&
          state.phase == MicTestPhase.active) {
        state = (
          phase: MicTestPhase.active,
          level: level.clamp(0.0, 1.0),
          error: null,
        );
      }
    });
    try {
      await _runner.start(
        inputId: inputId,
        outputId: outputId,
        preferences: preferences,
      );
      if (!ref.mounted || revision != _revision) return;
      state = (phase: MicTestPhase.active, level: 0, error: null);
    } on PlatformException catch (error) {
      if (!ref.mounted || revision != _revision) return;
      await _levelSub?.cancel();
      _levelSub = null;
      await _runner.stop().catchError((Object _) {});
      if (!ref.mounted || revision != _revision) return;
      final message = error.code == 'mic_permission_denied'
          ? (error.message ??
                'Allow microphone access for Piko in macOS System Settings → Privacy & Security → Microphone.')
          : (error.message ??
                'Could not start the microphone test. Check the device and microphone permission.');
      state = (phase: MicTestPhase.idle, level: 0, error: message);
    } on Object {
      if (!ref.mounted || revision != _revision) return;
      await _levelSub?.cancel();
      _levelSub = null;
      await _runner.stop().catchError((Object _) {});
      if (!ref.mounted || revision != _revision) return;
      state = (
        phase: MicTestPhase.idle,
        level: 0,
        error:
            'Could not start the microphone test. Check the device and microphone permission.',
      );
    }
  }

  Future<void> stop() async {
    if (state.phase == MicTestPhase.idle && _levelSub == null) return;
    final revision = ++_revision;
    await _levelSub?.cancel();
    _levelSub = null;
    try {
      await _runner.stop();
    } on Object {
      // The audio engine may already have released a disconnected device.
    }
    if (!ref.mounted || revision != _revision) return;
    state = (phase: MicTestPhase.idle, level: 0, error: null);
  }
}
