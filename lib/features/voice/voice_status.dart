import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/piko_ui.dart';
import 'voice_controller.dart';

class VoiceStatusBar extends StatelessWidget {
  const VoiceStatusBar({
    super.key,
    required this.call,
    required this.onDisconnect,
    required this.onSettings,
  });

  final VoiceCall call;
  final VoidCallback onDisconnect;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final connected = call.phase == VoicePhase.connected;
    final status = switch (call.phase) {
      VoicePhase.connecting => 'Connecting to voice',
      VoicePhase.connected when call.pushToTalk && !call.effectiveMuted =>
        'Transmitting',
      VoicePhase.connected
          when call.pushToTalk &&
              !call.muted &&
              !call.deafened &&
              call.canSpeak =>
        'Push-to-talk ready',
      VoicePhase.connected =>
        call.canSpeak ? 'Voice connected' : 'Listening only',
      VoicePhase.reconnecting => 'Reconnecting to voice',
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.footerBg,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
        child: Row(
          children: [
            if (connected)
              Icon(LucideIcons.audioLines, size: 15, color: colors.online)
            else
              const PikoSpinner(size: 14),
            const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      status,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      call.label,
                      style: TextStyle(color: colors.textMuted, fontSize: 11),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
            PikoIconButton(
              icon: LucideIcons.slidersHorizontal,
              tooltip: 'Voice & Audio settings',
              size: 28,
              iconSize: 15,
              onPressed: onSettings,
            ),
            PikoIconButton(
              icon: LucideIcons.phoneOff,
              tooltip: 'Disconnect from voice',
              size: 28,
              iconSize: 15,
              danger: true,
              onPressed: onDisconnect,
            ),
          ],
        ),
      ),
    );
  }
}
