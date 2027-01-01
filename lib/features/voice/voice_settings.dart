import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/voice/voice_session.dart';
import '../../ui/piko_ui.dart';
import '../settings/settings_controller.dart';
import 'voice_controller.dart';

class VoiceSettingsPane extends ConsumerWidget {
  const VoiceSettingsPane({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider);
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
          title: 'Devices',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (value != null) ...[
                _VoiceDeviceField(
                  label: 'Microphone',
                  selectedId: settings.voiceInputId,
                  devices: value.microphones,
                  enabled: canChangeDevice,
                  input: true,
                ),
                const SizedBox(height: 8),
                _VoiceDeviceField(
                  label: 'Speakers',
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
