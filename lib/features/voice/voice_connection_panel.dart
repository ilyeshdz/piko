import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/profile.dart';
import '../../core/network/yapin_media_url.dart';
import '../../ui/piko_ui.dart';
import '../workspace/widgets/message_formatters.dart';
import 'voice_controller.dart';

/// Sidebar connection card showing the active voice call, room, local profile,
/// and quick camera / screen-share controls.
class VoiceConnectionPanel extends StatelessWidget {
  const VoiceConnectionPanel({
    super.key,
    required this.call,
    required this.profile,
    required this.presenceStatus,
    required this.onDisconnect,
    required this.onOpenProfile,
    required this.onToggleCamera,
    required this.onToggleScreenShare,
  });

  final VoiceCall call;
  final YapinProfile? profile;
  final String presenceStatus;
  final VoidCallback onDisconnect;
  final VoidCallback onOpenProfile;
  final VoidCallback onToggleCamera;
  final VoidCallback onToggleScreenShare;

  String get _statusLabel => switch (call.phase) {
    VoicePhase.connecting => 'Connecting to voice',
    VoicePhase.connected => 'In voice chat',
    VoicePhase.reconnecting => 'Reconnecting to voice',
  };

  String get _channelPath {
    final server = call.serverName?.trim();
    if (server == null || server.isEmpty) return call.label;
    return '${call.label}/$server';
  }

  String get _roomLabel {
    final room = call.roomName?.trim();
    if (room != null && room.isNotEmpty) return room;
    final server = call.serverName?.trim();
    if (server != null && server.isNotEmpty) return server;
    return call.label;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final connected = call.phase == VoicePhase.connected;
    final avatarUrl = YapinMediaUrlBuilder.resolve(
      'avatars',
      profile?.avatarPath,
    );

    return Container(
      decoration: BoxDecoration(
        color: colors.footerBg,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (connected)
                Icon(LucideIcons.audioLines, size: 15, color: colors.online)
              else
                const PikoSpinner(size: 14),
              const SizedBox(width: 7),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _statusLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: connected ? colors.online : colors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              PikoIconButton(
                icon: LucideIcons.phoneOff,
                tooltip: 'Disconnect from voice',
                danger: true,
                size: 26,
                iconSize: 14,
                onPressed: onDisconnect,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 2),
            child: Text(
              _channelPath,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Row(
            children: <Widget>[
              Icon(LucideIcons.monitor, size: 12, color: colors.textMuted),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  _roomLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.textMuted, fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _SelfVoiceProfile(
            profile: profile,
            avatarUrl: avatarUrl,
            presenceStatus: presenceStatus,
            onTap: onOpenProfile,
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: PikoTooltip(
                  label: call.cameraActive
                      ? 'Turn off camera'
                      : 'Turn on camera',
                  direction: PikoTooltipDirection.top,
                  child: PikoButton(
                    label: call.cameraActive
                        ? 'Turn off camera'
                        : 'Turn on camera',
                    icon: call.cameraActive
                        ? LucideIcons.video
                        : LucideIcons.videoOff,
                    iconOnly: true,
                    expand: true,
                    variant: PikoButtonVariant.secondary,
                    onPressed: call.canToggleMedia ? onToggleCamera : null,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: PikoTooltip(
                  label: call.screenShareActive
                      ? 'Stop sharing your screen'
                      : 'Share your screen',
                  direction: PikoTooltipDirection.top,
                  child: PikoButton(
                    label: call.screenShareActive
                        ? 'Stop sharing your screen'
                        : 'Share your screen',
                    icon: call.screenShareActive
                        ? LucideIcons.screenShareOff
                        : LucideIcons.monitor,
                    iconOnly: true,
                    expand: true,
                    variant: PikoButtonVariant.secondary,
                    onPressed: call.canToggleMedia ? onToggleScreenShare : null,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SelfVoiceProfile extends StatefulWidget {
  const _SelfVoiceProfile({
    required this.profile,
    required this.avatarUrl,
    required this.presenceStatus,
    required this.onTap,
  });

  final YapinProfile? profile;
  final String? avatarUrl;
  final String presenceStatus;
  final VoidCallback onTap;

  @override
  State<_SelfVoiceProfile> createState() => _SelfVoiceProfileState();
}

class _SelfVoiceProfileState extends State<_SelfVoiceProfile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final profile = widget.profile;
    final name = profile?.effectiveName ?? 'Piko User';
    final handle = profile?.handle ?? '';
    final surface = _hovered ? colors.hoverBg : Colors.transparent;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Semantics(
          button: true,
          label: 'Open your profile, $name',
          excludeSemantics: true,
          child: AnimatedContainer(
            duration: PikoMotion.fast,
            curve: PikoMotion.curve,
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(PikoRadii.sm),
            ),
            child: Row(
              children: <Widget>[
                PikoAvatar(
                  initials: profile?.initials ?? 'P',
                  imageUrl: widget.avatarUrl,
                  radius: 15,
                  tint: parseHexColor(profile?.accentColor),
                  decoration: profile?.avatarDeco,
                  presenceStatus: widget.presenceStatus,
                  cutoutColor: _hovered ? colors.hoverBg : colors.footerBg,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      PikoStyledName(
                        text: name,
                        nameStyle: profile?.nameStyle,
                        fallbackColor: colors.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                      if (handle.isNotEmpty)
                        Text(
                          handle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
