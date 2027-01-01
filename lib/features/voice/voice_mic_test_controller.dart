import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform/voice_audio_bridge.dart';
import '../../core/voice/voice_mic_test.dart';
import '../settings/settings_controller.dart';
import 'voice_controller.dart';

enum MicTestPhase { idle, starting, recording, playing }

typedef MicTestState = ({MicTestPhase phase, double level, String? error});

final voiceMicTestControllerProvider =
    NotifierProvider.autoDispose<VoiceMicTestController, MicTestState>(
      VoiceMicTestController.new,
    );

class VoiceMicTestController extends Notifier<MicTestState> {
  VoiceMicTest? _test;
  Timer? _timer;
  int _revision = 0;
  bool _hasPlayback = false;

  @override
  MicTestState build() {
    ref.listen(voiceControllerProvider.select((state) => state.call != null), (
      _,
      inCall,
    ) {
      if (inCall) unawaited(cancel());
    });
    ref.onDispose(() {
      ++_revision;
      _timer?.cancel();
      unawaited(_test?.close().catchError((Object _) {}));
      if (_hasPlayback) {
        unawaited(VoiceAudioBridge.stopTestSample().catchError((Object _) {}));
      }
    });
    return (phase: MicTestPhase.idle, level: 0, error: null);
  }

  Future<void> start() async {
    if (state.phase != MicTestPhase.idle ||
        ref.read(voiceControllerProvider).call != null) {
      return;
    }
    final revision = ++_revision;
    final settings = ref.read(settingsControllerProvider);
    final test = _test = VoiceMicTest();
    state = (phase: MicTestPhase.starting, level: 0, error: null);
    try {
      await test.start(
        settings.voiceAudio,
        inputId: settings.voiceInputId,
        onLevel: (level) {
          if (ref.mounted &&
              revision == _revision &&
              state.phase == MicTestPhase.recording) {
            state = (phase: MicTestPhase.recording, level: level, error: null);
          }
        },
      );
      if (!ref.mounted || revision != _revision) return;
      state = (phase: MicTestPhase.recording, level: 0, error: null);
      _timer = Timer(VoiceMicTest.sampleDuration, () => unawaited(finish()));
    } on Object {
      if (!ref.mounted || revision != _revision) return;
      await _releaseCapture();
      if (!ref.mounted || revision != _revision) return;
      state = (
        phase: MicTestPhase.idle,
        level: 0,
        error: 'Could not start the microphone test. Check the device and microphone permission.',
      );
    }
  }

  Future<void> finish() async {
    if (state.phase != MicTestPhase.recording) return;
    final revision = _revision;
    final test = _test;
    state = (phase: MicTestPhase.starting, level: state.level, error: null);
    await _releaseCapture();
    if (!ref.mounted || revision != _revision) return;
    final wav = test?.takeWav();
    if (wav == null) {
      state = (
        phase: MicTestPhase.idle,
        level: 0,
        error: 'No microphone audio was received. Select another input and try again.',
      );
      return;
    }
    if (!ref.read(settingsControllerProvider).voiceAudio.playTestBack) {
      state = (phase: MicTestPhase.idle, level: 0, error: null);
      return;
    }
    try {
      _hasPlayback = true;
      state = (phase: MicTestPhase.playing, level: state.level, error: null);
      await VoiceAudioBridge.playTestSample(wav);
      if (!ref.mounted || revision != _revision) return;
      final durationMs = (wav.length - 44) ~/ 48;
      _timer = Timer(
        Duration(milliseconds: durationMs),
        () => unawaited(cancel()),
      );
    } on Object {
      if (!ref.mounted || revision != _revision) return;
      _hasPlayback = false;
      state = (
        phase: MicTestPhase.idle,
        level: 0,
        error: 'Could not play the microphone sample.',
      );
    }
  }

  Future<void> _releaseCapture() async {
    _timer?.cancel();
    final test = _test;
    _test = null;
    try {
      await test?.close();
    } on Object {
      // The audio engine may already have released a disconnected device.
    }
  }

  Future<void> cancel() async {
    final revision = ++_revision;
    await _releaseCapture();
    if (!ref.mounted || revision != _revision) return;
    if (_hasPlayback) {
      _hasPlayback = false;
      try {
        await VoiceAudioBridge.stopTestSample();
      } on Object {
        // The sample may already have finished.
      }
    }
    if (!ref.mounted || revision != _revision) return;
    state = (phase: MicTestPhase.idle, level: 0, error: null);
  }
}
