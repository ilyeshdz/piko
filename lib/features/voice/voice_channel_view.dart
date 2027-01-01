import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/channel.dart';
import '../../core/models/profile.dart';
import '../../core/network/yapin_media_url.dart';
import '../../core/realtime/realtime_models.dart';
import '../../ui/piko_ui.dart';
import '../workspace/widgets/message_formatters.dart';
import 'voice_controller.dart';

/// Selected voice channel that this client has not joined yet.
class VoiceChannelView extends StatelessWidget {
  const VoiceChannelView({
    super.key,
    required this.channel,
    required this.canConnect,
    required this.call,
    required this.members,
    required this.profiles,
    required this.onJoin,
    required this.onOpenMember,
  });

  final YapinChannel channel;
  final bool canConnect;
  final VoiceCall? call;
  final List<RtVoiceMember> members;
  final Map<String, YapinProfile> profiles;
  final VoidCallback onJoin;
  final void Function(String userId, Offset anchor) onOpenMember;

  String get _title {
    final name = channel.name?.trim();
    return name == null || name.isEmpty ? 'Voice' : name;
  }

  bool get _switching => call != null && call!.channelId != channel.id;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final count = members.length;
    return ColoredBox(
      color: colors.chatBg,
      child: Column(
        children: <Widget>[
          SizedBox(
            height: 56,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                children: <Widget>[
                  PikoChannelIcon(
                    channel: channel,
                    size: 20,
                    color: colors.textMuted,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _title,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
                        decoration: BoxDecoration(
                          color: colors.surfaceElevated,
                          borderRadius: BorderRadius.circular(PikoRadii.xl),
                          border: Border.all(color: colors.border),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                color: colors.accentSoft,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                channel.stage
                                    ? LucideIcons.radio
                                    : LucideIcons.volume2,
                                size: 26,
                                color: colors.accent,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              _title,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: colors.textPrimary,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              canConnect
                                  ? (_switching
                                        ? 'Join $count ${count == 1 ? 'person' : 'people'} already in voice. Switching ends your current call.'
                                        : 'Jump in to talk with everyone hanging out in this channel.')
                                  : 'You do not have permission to join this voice channel.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: colors.textSecondary,
                                fontSize: 13,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 18),
                            PikoButton(
                              label: canConnect
                                  ? (_switching
                                        ? 'Switch to voice'
                                        : 'Join voice')
                                  : 'Cannot join voice',
                              icon: LucideIcons.audioLines,
                              onPressed: canConnect ? onJoin : null,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      if (members.isEmpty)
                        Text(
                          'No one is in voice right now.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 12.5,
                          ),
                        )
                      else ...<Widget>[
                        Text(
                          '$count ${count == 1 ? 'person' : 'people'} in voice',
                          style: TextStyle(
                            color: colors.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: <Widget>[
                            for (final member in members)
                              _VoiceMemberChip(
                                member: member,
                                profile: profiles[member.userId],
                                onOpenMember: onOpenMember,
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VoiceMemberChip extends StatefulWidget {
  const _VoiceMemberChip({
    required this.member,
    required this.profile,
    required this.onOpenMember,
  });

  final RtVoiceMember member;
  final YapinProfile? profile;
  final void Function(String userId, Offset anchor) onOpenMember;

  @override
  State<_VoiceMemberChip> createState() => _VoiceMemberChipState();
}

class _VoiceMemberChipState extends State<_VoiceMemberChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final profile = widget.profile;
    final name = profile?.effectiveName ?? 'Voice participant';
    final muted = widget.member.muted || widget.member.deafened;
    return Builder(
      builder: (chipContext) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            final box = chipContext.findRenderObject() as RenderBox?;
            final anchor = box != null && box.hasSize
                ? box.localToGlobal(Offset(box.size.width, box.size.height))
                : Offset.zero;
            widget.onOpenMember(widget.member.userId, anchor);
          },
          child: Semantics(
            button: true,
            label: muted ? '$name, muted' : name,
            excludeSemantics: true,
            child: AnimatedContainer(
              duration: PikoMotion.fast,
              curve: PikoMotion.curve,
              padding: const EdgeInsets.fromLTRB(5, 4, 10, 4),
              decoration: BoxDecoration(
                color: _hovered ? colors.hoverBg : colors.composerBg,
                borderRadius: BorderRadius.circular(PikoRadii.sm),
                border: Border.all(color: colors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  PikoAvatar(
                    initials: profile?.initials ?? '?',
                    imageUrl: YapinMediaUrlBuilder.resolve(
                      'avatars',
                      profile?.avatarPath,
                    ),
                    radius: 13,
                    tint: parseHexColor(profile?.accentColor),
                    decoration: profile?.avatarDeco,
                    cutoutColor: _hovered ? colors.hoverBg : colors.composerBg,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    name,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (muted) ...<Widget>[
                    const SizedBox(width: 5),
                    Icon(
                      widget.member.deafened
                          ? LucideIcons.volumeOff
                          : LucideIcons.micOff,
                      size: 13,
                      color: colors.textMuted,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
