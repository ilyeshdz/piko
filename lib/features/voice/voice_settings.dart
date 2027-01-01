import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/voice_audio_bridge.dart';
import '../../core/voice/voice_audio_preferences.dart';
import '../../core/voice/voice_session.dart';
import '../../ui/piko_ui.dart';
import '../settings/settings_controller.dart';
import 'voice_controller.dart';
import 'voice_mic_test_controller.dart';

class VoiceSettingsPane extends ConsumerWidget {
  const VoiceSettingsPane({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider);
    final audio = settings.voiceAudio;
    final prefs = ref.read(settingsControllerProvider.notifier);
    final pushToTalkKey =
        LogicalKeyboardKey.findKeyByKeyId(
          settings.keybindOverrides['pushToTalk'] ??
              LogicalKeyboardKey.backquote.keyId,
        ) ??
        LogicalKeyboardKey.backquote;
    final canChangeDevice = ref.watch(
      voiceControllerProvider.select(
        (state) =>
            state.pendingDevice == null && (state.call?.canChangeAudio ?? true),
      ),
    );
    final devices = ref.watch(voiceDevicesProvider);
    final value = devices.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PikoSettingsSection(
          title: 'Input and output',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (value != null) ...[
                _VoiceDeviceField(
                  label: 'Input device',
                  selectedId: settings.voiceInputId,
                  devices: value.microphones,
                  enabled: canChangeDevice,
                  input: true,
                ),
                const SizedBox(height: 8),
                _VoiceDeviceField(
                  label: 'Output device',
                  selectedId: settings.voiceOutputId,
                  devices: value.speakers,
                  enabled: canChangeDevice,
                  input: false,
                ),
              ] else if (devices.isLoading)
                const PikoSpinner()
              else
                const PikoBanner(
                  message: 'Could not list audio devices.',
                  variant: PikoBannerVariant.warning,
                ),
              const SizedBox(height: 8),
              PikoButton(
                label: 'Refresh audio devices',
                variant: PikoButtonVariant.ghost,
                onPressed: devices.isLoading
                    ? null
                    : () => ref.invalidate(voiceDevicesProvider),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        PikoSettingsSection(
          title: 'Volume',
          child: Column(
            children: [
              if (VoiceAudioBridge.supportsInputGain)
                _volume(
                  'Input volume',
                  audio.inputVolume,
                  (value) =>
                      prefs.setVoiceAudio(audio.copyWith(inputVolume: value)),
                ),
              _volume(
                'Output volume',
                audio.outputVolume,
                (value) =>
                    prefs.setVoiceAudio(audio.copyWith(outputVolume: value)),
              ),
              PikoSettingTile(
                title: 'Normalize incoming voices',
                description:
                    'Raises quieter microphones without changing stream audio.',
                trailing: PikoSwitch(
                  value: audio.normalizeVoices,
                  onChanged: (value) => prefs.setVoiceAudio(
                    audio.copyWith(normalizeVoices: value),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        PikoSettingsSection(
          title: 'Voice processing',
          child: Column(
            children: [
              PikoSettingsField(
                label: 'Microphone processing',
                description: switch (audio.processing) {
                  VoiceProcessing.focused =>
                    'Reduces background noise and echo.',
                  VoiceProcessing.direct => 'Turns off noise suppression, echo cancellation, and automatic gain.',
                  VoiceProcessing.custom =>
                    'Choose which processing to apply to your microphone.',
                },
                child: PikoDropdown<VoiceProcessing>(
                  value: audio.processing,
                  items: VoiceProcessing.values,
                  labelBuilder: (mode) => switch (mode) {
                    VoiceProcessing.focused => 'Focused voice',
                    VoiceProcessing.direct => 'Direct input',
                    VoiceProcessing.custom => 'Custom',
                  },
                  onChanged: (mode) =>
                      prefs.setVoiceAudio(audio.copyWith(processing: mode)),
                ),
              ),
              if (audio.processing == VoiceProcessing.custom) ...[
                PikoSettingTile(
                  title: 'Noise suppression',
                  description: 'Reduces background noise in your microphone.',
                  trailing: PikoSwitch(
                    value: audio.noiseSuppression,
                    onChanged: (value) => prefs.setVoiceAudio(
                      audio.copyWith(noiseSuppression: value),
                    ),
                  ),
                ),
                PikoSettingTile(
                  title: 'Echo cancellation',
                  description:
                      'Keeps speaker audio from feeding back into the call.',
                  trailing: PikoSwitch(
                    value: audio.echoCancellation,
                    onChanged: (value) => prefs.setVoiceAudio(
                      audio.copyWith(echoCancellation: value),
                    ),
                  ),
                ),
              ],
              PikoSettingTile(
                title: 'Push-to-talk',
                description:
                    'Hold ${pushToTalkKey.keyLabel} to speak while Piko is focused.',
                trailing: PikoSwitch(
                  value: audio.pushToTalk,
                  onChanged: (value) =>
                      prefs.setVoiceAudio(audio.copyWith(pushToTalk: value)),
                ),
              ),
              if (audio.processing != VoiceProcessing.direct)
                PikoSettingTile(
                  title: 'Automatic gain control',
                  description: 'Adjusts your microphone level as you speak.',
                  trailing: PikoSwitch(
                    value: audio.automaticGain,
                    onChanged: (value) => prefs.setVoiceAudio(
                      audio.copyWith(automaticGain: value),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (VoiceAudioBridge.supportsInputGain) ...[
          const SizedBox(height: 18),
          const _MicTestSection(),
        ],
        const SizedBox(height: 18),
        PikoSettingsSection(
          title: 'Joining calls',
          child: PikoSettingTile(
            title: 'Join calls muted',
            description: 'Start each voice call with your microphone off.',
            trailing: PikoSwitch(
              value: settings.joinVoiceMuted,
              onChanged: ref
                  .read(settingsControllerProvider.notifier)
                  .setJoinVoiceMuted,
            ),
          ),
        ),
      ],
    );
  }

  Widget _volume(String label, int value, ValueChanged<int> onChanged) =>
      PikoSlider(
        label: label,
        value: value.toDouble(),
        min: 0,
        max: 200,
        step: 5,
        defaultValue: 100,
        marks: const [0, 50, 100, 150, 200],
        labelAllMarks: true,
        commitOnRelease: true,
        formatValue: (value) => '${value.round()}%',
        onChanged: (value) => onChanged(value.round()),
      );
}

class _VoiceDeviceField extends ConsumerWidget {
  const _VoiceDeviceField({
    required this.label,
    required this.selectedId,
    required this.devices,
    required this.enabled,
    required this.input,
  });

  final String label;
  final String selectedId;
  final List<VoiceDevice> devices;
  final bool enabled;
  final bool input;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendingId = ref.watch(
      voiceControllerProvider.select(
        (state) => state.pendingDevice?.input == input
            ? state.pendingDevice?.id
            : null,
      ),
    );
    final displayedId = pendingId ?? selectedId;
    final labels = {
      '': 'System default',
      for (final item in devices) item.id: item.label,
    };
    if (displayedId.isNotEmpty && !labels.containsKey(displayedId)) {
      labels[displayedId] = 'Saved device unavailable';
    }
    return PikoSettingsField(
      label: pendingId == null ? label : '$label (switching…)',
      child: PikoDropdown<String>(
        value: displayedId,
        items: labels.keys.toList(),
        labelBuilder: (id) => labels[id]!,
        onChanged: enabled
            ? (id) async {
                final changed = await ref
                    .read(voiceControllerProvider.notifier)
                    .selectDevice(input: input, id: id);
                if (!context.mounted || changed) return;
                showPikoToast(
                  context: context,
                  message: 'Could not switch audio devices.',
                  variant: PikoToastVariant.danger,
                );
              }
            : null,
      ),
    );
  }
}

class _MicTestSection extends ConsumerWidget {
  const _MicTestSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeCall = ref.watch(
      voiceControllerProvider.select((state) => state.call != null),
    );
    final state = ref.watch(voiceMicTestControllerProvider);
    final controller = ref.read(voiceMicTestControllerProvider.notifier);
    final prefs = ref.read(settingsControllerProvider.notifier);
    final audio = ref.watch(
      settingsControllerProvider.select((state) => state.voiceAudio),
    );
    return PikoSettingsSection(
      title: 'Microphone test',
      description: activeCall
          ? 'Leave the call to test your microphone privately.'
          : 'Speak for a few seconds. The sample stays on this device.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (state.error case final String error)
            PikoBanner(message: error, variant: PikoBannerVariant.warning),
          Semantics(
            label: 'Microphone level',
            value: '${(state.level * 100).round()}%',
            child: PikoProgressBar(value: state.level),
          ),
          const SizedBox(height: 8),
          PikoButton(
            label: switch (state.phase) {
              MicTestPhase.idle => 'Test microphone',
              MicTestPhase.starting => 'Cancel microphone test',
              MicTestPhase.recording => 'Finish test',
              MicTestPhase.playing => 'Stop playback',
            },
            variant: PikoButtonVariant.secondary,
            onPressed: activeCall
                ? null
                : () => unawaited(switch (state.phase) {
                    MicTestPhase.idle => controller.start(),
                    MicTestPhase.recording => controller.finish(),
                    _ => controller.cancel(),
                  }),
          ),
          PikoSettingTile(
            title: 'Play back my voice',
            description:
                'Play the sample through the system speakers after the test.',
            trailing: PikoSwitch(
              value: audio.playTestBack,
              onChanged: (value) =>
                  prefs.setVoiceAudio(audio.copyWith(playTestBack: value)),
            ),
          ),
        ],
      ),
    );
  }
}
