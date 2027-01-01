import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/keyboard/shortcut_labels.dart';
import '../../core/models/channel.dart';
import '../../core/network/yapin_media_url.dart';
import '../../core/realtime/realtime_models.dart';
import '../../core/voice/voice_session.dart';
import '../../ui/piko_ui.dart';
import '../settings/settings_controller.dart';
import '../workspace/widgets/message_formatters.dart';
import '../workspace/workspace_state.dart';
import 'voice_camera_dialog.dart';
import 'voice_controller.dart';
import 'voice_screen_share_dialog.dart';

class VoiceCallStage extends ConsumerStatefulWidget {
  const VoiceCallStage({
    super.key,
    required this.state,
    required this.channel,
    required this.call,
    required this.onOpenMember,
    required this.onOpenSettings,
  });

  final WorkspaceState state;
  final YapinChannel channel;
  final VoiceCall call;
  final void Function(String userId, Offset anchor) onOpenMember;
  final VoidCallback onOpenSettings;

  @override
  ConsumerState<VoiceCallStage> createState() => _VoiceCallStageState();
}

class _VoiceCallStageState extends ConsumerState<VoiceCallStage> {
  bool _gridView = false;
  bool _showOwnCamera = true;
  bool _showScreenShare = true;
  bool _showScreenSharePreviews = true;
  bool _showNonVideoParticipants = true;
  bool _prioritizeSpeakers = true;
  bool _expanded = false;
  String? _focusedParticipantId;

  String get _channelTitle {
    final name = widget.channel.name?.trim();
    return name == null || name.isEmpty ? 'Voice' : name;
  }

  List<_StageParticipant> _participants(VoiceState voice, VoiceCall call) {
    final profiles = widget.state.profiles;
    final members =
        voice.rosters[call.serverId]
            ?.where((member) => member.channelId == call.channelId)
            .toList() ??
        const <RtVoiceMember>[];
    final seen = <String>{};
    final result = <_StageParticipant>[];

    void add(
      String userId, {
      required bool self,
      bool muted = false,
      bool deafened = false,
      bool sharing = false,
      bool camera = false,
    }) {
      if (!seen.add(userId)) return;
      final profile = profiles[userId];
      final speaking = voice.speakers.contains(userId);
      final screenShareTrack = voice.screenShares[userId];
      final cameraTrack = voice.cameras[userId];
      result.add(
        _StageParticipant(
          userId: userId,
          name: profile?.effectiveName ?? (self ? 'You' : 'Voice participant'),
          handle: profile?.handle ?? '',
          initials: profile?.initials ?? '?',
          avatarUrl: YapinMediaUrlBuilder.resolve(
            'avatars',
            profile?.avatarPath,
          ),
          tint: parseHexColor(profile?.accentColor),
          decoration: profile?.avatarDeco,
          muted: muted,
          deafened: deafened,
          sharing: sharing || screenShareTrack != null,
          camera: camera || cameraTrack != null,
          isSelf: self,
          speaking: speaking,
          screenShareTrack: screenShareTrack,
          cameraTrack: cameraTrack,
        ),
      );
    }

    add(
      widget.state.currentUserId,
      self: true,
      muted: call.effectiveMuted,
      deafened: call.deafened,
      sharing: call.screenShareActive,
      camera: call.cameraActive,
    );
    for (final member in members) {
      add(
        member.userId,
        self: member.userId == widget.state.currentUserId,
        muted: member.muted,
        deafened: member.deafened,
        sharing: member.sharing,
        camera: member.userId == widget.state.currentUserId
            ? call.cameraActive
            : false,
      );
    }
    return result;
  }

  bool _effectiveCamera(_StageParticipant participant) =>
      participant.camera && (!participant.isSelf || _showOwnCamera);

  bool _effectiveShare(_StageParticipant participant) =>
      participant.sharing && (!participant.isSelf || _showScreenShare);

  void _openMemberAtAnchor(String userId, Offset anchor) {
    widget.onOpenMember(userId, anchor);
  }

  void _toggleFocus(String userId, {required bool isCurrentlyFocused}) {
    setState(() {
      if (isCurrentlyFocused && !_gridView) {
        _focusedParticipantId = null;
        _gridView = true;
      } else {
        _focusedParticipantId = userId;
        _gridView = false;
      }
    });
  }

  void _focusParticipant(String userId) {
    setState(() {
      _focusedParticipantId = userId;
      _gridView = false;
    });
  }

  void _showParticipantMenu(
    _StageParticipant participant,
    Offset globalPosition, {
    required bool isFocused,
  }) {
    final entries = <PikoMenuEntry>[
      PikoMenuEntry(
        label: isFocused && !_gridView ? 'Switch to grid view' : 'Focus on stage',
        icon: isFocused && !_gridView
            ? LucideIcons.layoutGrid
            : LucideIcons.maximize2,
        onTap: () => _toggleFocus(
          participant.userId,
          isCurrentlyFocused: isFocused,
        ),
      ),
      PikoMenuEntry(
        label: 'View profile',
        icon: LucideIcons.user,
        onTap: () => _openMemberAtAnchor(participant.userId, globalPosition),
      ),
      if (participant.isSelf && participant.sharing) ...<PikoMenuEntry>[
        const PikoMenuEntry.divider(),
        PikoMenuEntry(
          label: 'Stop sharing screen',
          icon: LucideIcons.screenShareOff,
          isDanger: true,
          onTap: () => unawaited(handleVoiceScreenShareAction(context, ref)),
        ),
      ],
      if (participant.isSelf && participant.camera) ...<PikoMenuEntry>[
        if (!participant.sharing) const PikoMenuEntry.divider(),
        PikoMenuEntry(
          label: 'Turn off camera',
          icon: LucideIcons.videoOff,
          isDanger: true,
          onTap: () => unawaited(handleVoiceCameraAction(context, ref)),
        ),
      ],
      const PikoMenuEntry.divider(),
      PikoMenuEntry(
        label: 'Grid view',
        icon: LucideIcons.layoutGrid,
        checked: _gridView,
        onTap: () => setState(() => _gridView = !_gridView),
      ),
    ];
    unawaited(
      showPikoPopoverMenu(
        context: context,
        position: globalPosition,
        width: 224,
        entries: entries,
      ),
    );
  }

  void _showMoreMenu(BuildContext anchorContext) {
    final box = anchorContext.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final origin = box.localToGlobal(Offset.zero);
    unawaited(
      showPikoPopoverMenu(
        context: context,
        position: Offset(origin.dx + box.size.width / 2 - 134, origin.dy - 8),
        anchorBottom: true,
        width: 268,
        entries: <PikoMenuEntry>[
          PikoMenuEntry(
            label: 'Grid view',
            icon: LucideIcons.layoutGrid,
            checked: _gridView,
            onTap: () => setState(() => _gridView = !_gridView),
          ),
          PikoMenuEntry(
            label: 'Show my own camera',
            icon: LucideIcons.video,
            checked: _showOwnCamera,
            onTap: () => setState(() => _showOwnCamera = !_showOwnCamera),
          ),
          PikoMenuEntry(
            label: 'Show my screen share',
            icon: LucideIcons.monitor,
            checked: _showScreenShare,
            onTap: () => setState(() => _showScreenShare = !_showScreenShare),
          ),
          PikoMenuEntry(
            label: 'Show screen share previews',
            icon: LucideIcons.squareArrowOutUpRight,
            checked: _showScreenSharePreviews,
            onTap: () => setState(
              () => _showScreenSharePreviews = !_showScreenSharePreviews,
            ),
          ),
          PikoMenuEntry(
            label: 'Show non-video participants',
            icon: LucideIcons.users,
            checked: _showNonVideoParticipants,
            onTap: () => setState(
              () => _showNonVideoParticipants = !_showNonVideoParticipants,
            ),
          ),
          PikoMenuEntry(
            label: 'Prioritize speakers',
            icon: LucideIcons.audioLines,
            checked: _prioritizeSpeakers,
            onTap: () =>
                setState(() => _prioritizeSpeakers = !_prioritizeSpeakers),
          ),
          const PikoMenuEntry.divider(),
          PikoMenuEntry(
            label: 'Voice settings',
            icon: LucideIcons.settings,
            onTap: widget.onOpenSettings,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final voice = ref.watch(voiceControllerProvider);
    final call = voice.call ?? widget.call;
    final controller = ref.read(voiceControllerProvider.notifier);
    final participants = _participants(voice, call);
    final visible = participants
        .where(
          (participant) =>
              _showNonVideoParticipants ||
              _effectiveCamera(participant) ||
              _effectiveShare(participant),
        )
        .toList();
    final sharers = visible
        .where((participant) => _effectiveShare(participant))
        .toList();

    final stage = Padding(
      padding: EdgeInsets.fromLTRB(16, _expanded ? 10 : 0, 16, 16),
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: _StagePanel(
              call: call,
              gridView: _gridView || !_showNonVideoParticipants,
              participants: visible,
              prioritizeSpeakers: _prioritizeSpeakers,
              effectiveCamera: _effectiveCamera,
              effectiveShare: _effectiveShare,
              sharers: sharers,
              showSharePreviews: _showScreenSharePreviews,
              focusedParticipantId: _focusedParticipantId,
              onFocusSharer: _focusParticipant,
              onToggleFocus: _toggleFocus,
              onFocusParticipant: _focusParticipant,
              onOpenProfile: (participant, anchorContext) {
                final box = anchorContext.findRenderObject() as RenderBox?;
                final anchor = box != null && box.hasSize
                    ? box.localToGlobal(Offset(box.size.width, box.size.height))
                    : Offset.zero;
                _openMemberAtAnchor(participant.userId, anchor);
              },
              onShowMenu: (participant, position, isFocused) =>
                  _showParticipantMenu(
                    participant,
                    position,
                    isFocused: isFocused,
                  ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 20,
            child: Center(child: _buildControlPill(colors, call, controller)),
          ),
          Positioned(
            right: 18,
            bottom: 20,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surfaceElevated,
                borderRadius: BorderRadius.circular(PikoRadii.sm),
                border: Border.all(color: colors.borderStrong),
              ),
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: PikoIconButton(
                  icon: _expanded
                      ? LucideIcons.minimize2
                      : LucideIcons.maximize2,
                  tooltip: _expanded
                      ? 'Restore voice view'
                      : 'Expand voice view',
                  size: 34,
                  iconSize: 16,
                  onPressed: () => setState(() => _expanded = !_expanded),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return ColoredBox(
      color: colors.chatBg,
      child: Column(
        children: <Widget>[
          if (!_expanded)
            SizedBox(
              height: 56,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  children: <Widget>[
                    PikoChannelIcon(
                      channel: widget.channel,
                      size: 20,
                      color: colors.textMuted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _channelTitle,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (call.phase == VoicePhase.connected) ...<Widget>[
                      PikoIconButton(
                        icon: _gridView
                            ? LucideIcons.panelLeft
                            : LucideIcons.layoutGrid,
                        tooltip: _gridView
                            ? 'Switch to focus view'
                            : 'Switch to grid view',
                        size: 30,
                        iconSize: 15,
                        active: _gridView,
                        onPressed: () =>
                            setState(() => _gridView = !_gridView),
                      ),
                      const SizedBox(width: 8),
                      _StatusDot(label: call.canSpeak ? 'Voice' : 'Listening'),
                    ],
                  ],
                ),
              ),
            ),
          if (!_expanded && voice.message != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: PikoBanner(
                message: voice.message!,
                variant: _messageIsWarning(voice.message!)
                    ? PikoBannerVariant.warning
                    : PikoBannerVariant.info,
              ),
            ),
          Expanded(child: stage),
        ],
      ),
    );
  }

  bool _messageIsWarning(String message) {
    final lower = message.toLowerCase();
    return lower.contains('could not') ||
        lower.contains('cannot') ||
        lower.contains('no longer') ||
        lower.contains('unavailable');
  }

  Future<void> _showDeviceMenu(
    BuildContext anchorContext, {
    required bool input,
  }) async {
    final box = anchorContext.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final origin = box.localToGlobal(Offset.zero);
    final voiceController = ref.read(voiceControllerProvider.notifier);
    final devicesAsync = ref.read(voiceDevicesProvider);
    final devices =
        devicesAsync.value ?? await ref.read(voiceDevicesProvider.future);
    if (!mounted || devices == null) return;
    final settings = ref.read(settingsControllerProvider);
    final currentId = input ? settings.voiceInputId : settings.voiceOutputId;
    final list = input ? devices.microphones : devices.speakers;
    final defaultName = input
        ? devices.defaultMicrophone
        : devices.defaultSpeaker;
    final defaultLabel =
        defaultName != null && defaultName.trim().isNotEmpty
        ? 'System default ($defaultName)'
        : 'System default';
    final effectiveId =
        currentId.isNotEmpty && list.any((d) => d.id == currentId)
        ? currentId
        : '';

    void select(String id) {
      unawaited(() async {
        final ok = await voiceController.selectDevice(input: input, id: id);
        if (!ok && mounted) {
          showPikoToast(
            context: context,
            message: 'Could not switch audio devices.',
            variant: PikoToastVariant.danger,
          );
        }
      }());
    }

    final entries = <PikoMenuEntry>[
      PikoMenuEntry(
        label: defaultLabel,
        icon: input ? LucideIcons.mic : LucideIcons.volume2,
        checked: effectiveId.isEmpty,
        onTap: () => select(''),
      ),
      if (list.isNotEmpty) const PikoMenuEntry.divider(),
      for (final device in list)
        PikoMenuEntry(
          label: device.label,
          icon: input ? LucideIcons.mic : LucideIcons.volume2,
          checked: effectiveId == device.id,
          onTap: () => select(device.id),
        ),
    ];
    await showPikoPopoverMenu(
      context: context,
      position: Offset(origin.dx + box.size.width / 2 - 125, origin.dy - 8),
      anchorBottom: true,
      width: 250,
      entries: entries,
    );
  }

  Widget _buildControlPill(
    PikoColors colors,
    VoiceCall call,
    VoiceController controller,
  ) {
    final micMuted = call.effectiveMuted;
    final canToggleAudio = call.canChangeAudio && call.canSpeak;
    final canToggleMedia = call.canToggleMedia;
    return PikoPopoverSurface(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      borderRadius: PikoRadii.xl,
      borderColor: colors.borderStrong,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _DeviceButtonSlot(
            button: PikoIconButton(
              icon: micMuted ? LucideIcons.micOff : LucideIcons.mic,
              tooltip: micMuted ? 'Unmute microphone' : 'Mute microphone',
              shortcuts: <String>[PikoShortcutLabels.primary, '⇧', 'M'],
              size: 40,
              iconSize: 18,
              danger: micMuted,
              onPressed: canToggleAudio
                  ? () => unawaited(controller.toggleMicrophone())
                  : null,
            ),
            tooltip: 'Switch input device',
            onSelectDevice: call.canChangeAudio
                ? (btnCtx) => unawaited(_showDeviceMenu(btnCtx, input: true))
                : null,
          ),
          const SizedBox(width: 2),
          _DeviceButtonSlot(
            button: PikoIconButton(
              icon: call.deafened ? LucideIcons.volumeOff : LucideIcons.volume2,
              tooltip: call.deafened ? 'Undeafen audio' : 'Deafen audio',
              shortcuts: <String>[PikoShortcutLabels.primary, '⇧', 'D'],
              size: 40,
              iconSize: 18,
              danger: call.deafened,
              onPressed: call.canChangeAudio
                  ? () => unawaited(controller.toggleDeafen())
                  : null,
            ),
            tooltip: 'Switch output device',
            onSelectDevice: call.canChangeAudio
                ? (btnCtx) => unawaited(_showDeviceMenu(btnCtx, input: false))
                : null,
          ),
          const SizedBox(width: 2),
          PikoIconButton(
            icon: call.cameraActive ? LucideIcons.video : LucideIcons.videoOff,
            tooltip: call.cameraActive ? 'Turn off camera' : 'Turn on camera',
            size: 40,
            iconSize: 18,
            active: call.cameraActive,
            onPressed: canToggleMedia
                ? () => unawaited(handleVoiceCameraAction(context, ref))
                : null,
          ),
          const SizedBox(width: 2),
          PikoIconButton(
            icon: call.screenShareActive
                ? LucideIcons.screenShareOff
                : LucideIcons.monitor,
            tooltip: call.screenShareActive
                ? 'Stop sharing your screen'
                : 'Share your screen',
            size: 40,
            iconSize: 18,
            active: call.screenShareActive,
            onPressed: canToggleMedia
                ? () => unawaited(handleVoiceScreenShareAction(context, ref))
                : null,
          ),
          const SizedBox(width: 2),
          Builder(
            builder: (moreContext) => PikoIconButton(
              icon: LucideIcons.ellipsis,
              tooltip: 'More voice options',
              size: 40,
              iconSize: 18,
              onPressed: () => _showMoreMenu(moreContext),
            ),
          ),
          Container(
            width: 1,
            height: 24,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            color: colors.border,
          ),
          PikoIconButton(
            icon: LucideIcons.phoneOff,
            tooltip: 'Disconnect from voice',
            size: 40,
            iconSize: 18,
            danger: true,
            onPressed: () => unawaited(controller.leave()),
          ),
        ],
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: colors.online.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(PikoRadii.sm),
        border: Border.all(color: colors.online.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(LucideIcons.audioLines, size: 12, color: colors.online),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: colors.online,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _StagePanel extends StatelessWidget {
  const _StagePanel({
    required this.call,
    required this.gridView,
    required this.participants,
    required this.prioritizeSpeakers,
    required this.effectiveCamera,
    required this.effectiveShare,
    required this.sharers,
    required this.showSharePreviews,
    required this.focusedParticipantId,
    required this.onFocusSharer,
    required this.onToggleFocus,
    required this.onFocusParticipant,
    required this.onOpenProfile,
    required this.onShowMenu,
  });

  final VoiceCall call;
  final bool gridView;
  final List<_StageParticipant> participants;
  final bool prioritizeSpeakers;
  final bool Function(_StageParticipant) effectiveCamera;
  final bool Function(_StageParticipant) effectiveShare;
  final List<_StageParticipant> sharers;
  final bool showSharePreviews;
  final String? focusedParticipantId;
  final ValueChanged<String> onFocusSharer;
  final void Function(String userId, {required bool isCurrentlyFocused})
  onToggleFocus;
  final ValueChanged<String> onFocusParticipant;
  final void Function(_StageParticipant, BuildContext) onOpenProfile;
  final void Function(_StageParticipant, Offset position, bool isFocused)
  onShowMenu;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final primaryId = participants.isEmpty
        ? null
        : _pickPrimary(participants).userId;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.sidebarBg,
        borderRadius: BorderRadius.circular(PikoRadii.xl),
        border: Border.all(color: colors.border),
      ),
      child: Stack(
        children: <Widget>[
          Positioned.fill(child: _buildBody(context)),
          if (showSharePreviews && sharers.isNotEmpty)
            Positioned(
              top: 12,
              right: 12,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (final sharer in sharers.take(3))
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: _SharePreviewChip(
                        participant: sharer,
                        selected: sharer.userId == primaryId,
                        onTap: () => onFocusSharer(sharer.userId),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  _StageParticipant _pickPrimary(List<_StageParticipant> list) {
    if (list.isEmpty) {
      throw StateError('No participants');
    }
    if (focusedParticipantId != null) {
      for (final participant in list) {
        if (participant.userId == focusedParticipantId) {
          return participant;
        }
      }
    }
    return list.firstWhere(
      (participant) =>
          effectiveShare(participant) && participant.screenShareTrack != null,
      orElse: () => list.firstWhere(
        (participant) => effectiveShare(participant),
        orElse: () => prioritizeSpeakers
            ? list.firstWhere(
                (participant) => participant.speaking,
                orElse: () => list.first,
              )
            : list.first,
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final colors = context.pikoColors;
    if (call.phase != VoicePhase.connected) {
      final label = call.phase == VoicePhase.connecting
          ? 'Connecting to voice…'
          : 'Reconnecting to voice…';
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const PikoSpinner(size: 22),
            const SizedBox(height: 12),
            Text(
              label,
              style: TextStyle(color: colors.textSecondary, fontSize: 13),
            ),
          ],
        ),
      );
    }
    if (participants.isEmpty) {
      return Center(
        child: Text(
          'No one is sharing video right now.',
          style: TextStyle(color: colors.textSecondary, fontSize: 13),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final useGrid = gridView || constraints.maxWidth < 640;
        if (useGrid) {
          final columns = constraints.maxWidth >= 1080
              ? 4
              : constraints.maxWidth >= 760
              ? 3
              : constraints.maxWidth >= 440
              ? 2
              : 1;
          return GridView.builder(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 86),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: columns == 1 ? 1.5 : 1.35,
            ),
            itemCount: participants.length,
            itemBuilder: (context, index) {
              final participant = participants[index];
              final isFocused = participants.length == 1;
              return _ParticipantTile(
                participant: participant,
                large: isFocused,
                focused: isFocused,
                cameraVisible: effectiveCamera(participant),
                shareVisible: effectiveShare(participant),
                onTap: () => onFocusParticipant(participant.userId),
                onOpenProfile: (anchorCtx) =>
                    onOpenProfile(participant, anchorCtx),
                onShowMenu: (pos) => onShowMenu(participant, pos, isFocused),
              );
            },
          );
        }
        final primary = _pickPrimary(participants);
        final others = participants
            .where((participant) => participant.userId != primary.userId)
            .toList();
        return Stack(
          children: <Widget>[
            Positioned.fill(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  others.isEmpty ? 14 : 184,
                  14,
                  14,
                  86,
                ),
                child: DragTarget<String>(
                  onWillAcceptWithDetails: (details) =>
                      details.data != primary.userId,
                  onAcceptWithDetails: (details) =>
                      onFocusParticipant(details.data),
                  builder: (context, candidateData, _) {
                    final dropping = candidateData.isNotEmpty;
                    return Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        _ParticipantTile(
                          participant: primary,
                          large: true,
                          focused: true,
                          cameraVisible: effectiveCamera(primary),
                          shareVisible: effectiveShare(primary),
                          onTap: () => onToggleFocus(
                            primary.userId,
                            isCurrentlyFocused: others.isNotEmpty,
                          ),
                          onOpenProfile: (anchorCtx) =>
                              onOpenProfile(primary, anchorCtx),
                          onShowMenu: (pos) => onShowMenu(primary, pos, true),
                        ),
                        if (dropping)
                          IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: colors.accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(
                                  PikoRadii.lg,
                                ),
                                border: Border.all(
                                  color: colors.accent,
                                  width: 2,
                                ),
                              ),
                              child: Center(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: colors.surfaceElevated.withValues(
                                      alpha: 0.92,
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      PikoRadii.md,
                                    ),
                                    border: Border.all(color: colors.accent),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    child: Text(
                                      'Drop to focus',
                                      style: TextStyle(
                                        color: colors.textPrimary,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
            if (others.isNotEmpty)
              Positioned(
                left: 14,
                top: 14,
                bottom: 86,
                width: 158,
                child: ListView.separated(
                  itemCount: others.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final participant = others[index];
                    final tile = AspectRatio(
                      aspectRatio: 1.32,
                      child: _ParticipantTile(
                        participant: participant,
                        large: false,
                        focused: false,
                        cameraVisible: effectiveCamera(participant),
                        shareVisible: effectiveShare(participant),
                        onTap: () => onFocusParticipant(participant.userId),
                        onOpenProfile: (anchorCtx) =>
                            onOpenProfile(participant, anchorCtx),
                        onShowMenu: (pos) =>
                            onShowMenu(participant, pos, false),
                      ),
                    );
                    return Draggable<String>(
                      data: participant.userId,
                      dragAnchorStrategy: pointerDragAnchorStrategy,
                      feedback: Material(
                        color: Colors.transparent,
                        child: SizedBox(
                          width: 158,
                          child: Opacity(opacity: 0.88, child: tile),
                        ),
                      ),
                      childWhenDragging: Opacity(opacity: 0.4, child: tile),
                      child: tile,
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ParticipantTile extends StatefulWidget {
  const _ParticipantTile({
    required this.participant,
    required this.large,
    required this.focused,
    required this.cameraVisible,
    required this.shareVisible,
    required this.onTap,
    required this.onOpenProfile,
    required this.onShowMenu,
  });

  final _StageParticipant participant;
  final bool large;
  final bool focused;
  final bool cameraVisible;
  final bool shareVisible;
  final VoidCallback onTap;
  final ValueChanged<BuildContext> onOpenProfile;
  final ValueChanged<Offset> onShowMenu;

  @override
  State<_ParticipantTile> createState() => _ParticipantTileState();
}

class _ParticipantTileState extends State<_ParticipantTile> {
  bool _hovered = false;

  String get _label {
    final participant = widget.participant;
    final name = participant.handle.isEmpty
        ? participant.name
        : '${participant.name} (${participant.handle})';
    final statuses = <String>[
      if (participant.deafened) 'Deafened' else if (participant.muted) 'Muted',
      if (participant.speaking && !participant.muted && !participant.deafened)
        'Speaking',
      if (widget.shareVisible) 'Sharing screen',
      if (widget.cameraVisible) 'Camera on',
    ];
    return statuses.isEmpty ? name : '$name, ${statuses.join(', ')}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final participant = widget.participant;
    final speaking =
        participant.speaking && !participant.muted && !participant.deafened;
    final surface = colors.surfaceElevated;
    final border = speaking
        ? colors.online
        : (_hovered ? colors.borderStrong : colors.border);
    final displayName = participant.handle.isEmpty
        ? participant.name
        : '${participant.name} (${participant.handle})';

    final screenShareTrack = widget.shareVisible
        ? participant.screenShareTrack
        : null;
    final cameraTrack = !widget.shareVisible && widget.cameraVisible
        ? participant.cameraTrack
        : null;
    final activeVideoTrack = screenShareTrack ?? cameraTrack;
    final hasLiveVideo = activeVideoTrack != null;
    final hasLiveShare = screenShareTrack != null;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onSecondaryTapUp: (details) =>
            widget.onShowMenu(details.globalPosition),
        child: Semantics(
          button: true,
          label: _label,
          excludeSemantics: true,
          child: AnimatedContainer(
            duration: PikoMotion.fast,
            curve: PikoMotion.curve,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: hasLiveVideo
                  ? colors.railBg
                  : (speaking ? colors.activeItemBg : surface),
              borderRadius: BorderRadius.circular(PikoRadii.lg),
              border: Border.all(color: border, width: speaking ? 2 : 1),
            ),
            child: Stack(
              children: <Widget>[
                if (hasLiveVideo)
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(PikoRadii.lg - 1),
                      child: activeVideoTrack.buildView(
                        key: ValueKey(
                          '${hasLiveShare ? 'screen' : 'camera'}:${activeVideoTrack.trackId}',
                        ),
                        fit: hasLiveShare ? BoxFit.contain : BoxFit.cover,
                        mirror: !hasLiveShare && participant.isSelf,
                        placeholderBuilder: (context) => Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              const PikoSpinner(size: 20),
                              const SizedBox(height: 8),
                              Text(
                                hasLiveShare
                                    ? 'Loading stream…'
                                    : 'Loading camera…',
                                style: TextStyle(
                                  color: colors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 36),
                      child: Center(
                        child: widget.shareVisible
                            ? _MediaPlaceholder(
                                icon: LucideIcons.monitor,
                                label: 'Screen share',
                                large: widget.large,
                              )
                            : widget.cameraVisible
                            ? _MediaPlaceholder(
                                icon: LucideIcons.video,
                                label: 'Camera on',
                                large: widget.large,
                              )
                            : LayoutBuilder(
                                builder: (context, constraints) {
                                  final size = math.min(
                                    constraints.maxWidth,
                                    constraints.maxHeight,
                                  );
                                  final radius = widget.large
                                      ? (size * 0.28).clamp(26.0, 72.0)
                                      : 22.0;
                                  return PikoAvatar(
                                    initials: participant.initials,
                                    imageUrl: participant.avatarUrl,
                                    radius: radius,
                                    tint: participant.tint,
                                    decoration: participant.decoration,
                                    cutoutColor: speaking
                                        ? colors.activeItemBg
                                        : surface,
                                  );
                                },
                              ),
                      ),
                    ),
                  ),
                if (hasLiveShare)
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: colors.danger,
                        borderRadius: BorderRadius.circular(PikoRadii.xs),
                      ),
                      child: const Text(
                        'LIVE',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                if (_hovered)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.surfaceElevated.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(PikoRadii.sm),
                        border: Border.all(color: colors.borderStrong),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Builder(
                              builder: (profileCtx) => PikoIconButton(
                                icon: LucideIcons.user,
                                tooltip: 'View profile',
                                size: 24,
                                iconSize: 13,
                                onPressed: () =>
                                    widget.onOpenProfile(profileCtx),
                              ),
                            ),
                            PikoIconButton(
                              icon: widget.focused
                                  ? LucideIcons.layoutGrid
                                  : LucideIcons.maximize2,
                              tooltip: widget.focused
                                  ? 'Switch to grid view'
                                  : 'Focus on stage',
                              size: 24,
                              iconSize: 13,
                              onPressed: widget.onTap,
                            ),
                            Builder(
                              builder: (menuCtx) => PikoIconButton(
                                icon: LucideIcons.ellipsis,
                                tooltip: 'More options',
                                size: 24,
                                iconSize: 13,
                                onPressed: () {
                                  final box =
                                      menuCtx.findRenderObject() as RenderBox?;
                                  if (box == null || !box.hasSize) return;
                                  final origin = box.localToGlobal(Offset.zero);
                                  widget.onShowMenu(
                                    Offset(
                                      origin.dx,
                                      origin.dy + box.size.height + 4,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else if (speaking)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Icon(
                      LucideIcons.audioLines,
                      size: 15,
                      color: colors.online,
                    ),
                  )
                else if (participant.deafened)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Icon(
                      LucideIcons.volumeOff,
                      size: 15,
                      color: colors.textMuted,
                    ),
                  )
                else if (participant.muted)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Icon(
                      LucideIcons.micOff,
                      size: 15,
                      color: colors.textMuted,
                    ),
                  ),
                Positioned(
                  left: hasLiveVideo ? 8 : 12,
                  right: hasLiveVideo ? 8 : 12,
                  bottom: hasLiveVideo ? 8 : 10,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: DecoratedBox(
                      decoration: hasLiveVideo
                          ? BoxDecoration(
                              color: colors.surfaceElevated.withValues(
                                alpha: 0.86,
                              ),
                              borderRadius: BorderRadius.circular(PikoRadii.sm),
                              border: Border.all(color: colors.border),
                            )
                          : const BoxDecoration(),
                      child: Padding(
                        padding: hasLiveVideo
                            ? const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              )
                            : EdgeInsets.zero,
                        child: Row(
                          mainAxisSize: hasLiveVideo
                              ? MainAxisSize.min
                              : MainAxisSize.max,
                          children: <Widget>[
                            if (participant.muted ||
                                participant.deafened) ...<Widget>[
                              Icon(
                                participant.deafened
                                    ? LucideIcons.volumeOff
                                    : LucideIcons.micOff,
                                size: widget.large ? 15 : 12,
                                color: colors.textMuted,
                              ),
                              const SizedBox(width: 5),
                            ],
                            Flexible(
                              child: Text(
                                displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: colors.textPrimary,
                                  fontSize: widget.large ? 13.5 : 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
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

class _MediaPlaceholder extends StatelessWidget {
  const _MediaPlaceholder({
    required this.icon,
    required this.label,
    required this.large,
  });

  final IconData icon;
  final String label;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: large ? 42 : 24, color: colors.accent),
        const SizedBox(height: 8),
        Text(
          label,
          style: TextStyle(
            color: colors.textSecondary,
            fontSize: large ? 13 : 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _SharePreviewChip extends StatelessWidget {
  const _SharePreviewChip({
    required this.participant,
    required this.selected,
    required this.onTap,
  });

  final _StageParticipant participant;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Semantics(
          button: true,
          selected: selected,
          label: 'Watch ${participant.name} screen share',
          excludeSemantics: true,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 180),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: selected ? colors.activeItemBg : colors.surfaceElevated,
              borderRadius: BorderRadius.circular(PikoRadii.sm),
              border: Border.all(
                color: selected ? colors.accent : colors.borderStrong,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  LucideIcons.monitor,
                  size: 12,
                  color: selected ? colors.accent : colors.textSecondary,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    participant.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected
                          ? colors.textPrimary
                          : colors.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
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

class _DeviceButtonSlot extends StatelessWidget {
  const _DeviceButtonSlot({
    required this.button,
    required this.tooltip,
    required this.onSelectDevice,
  });

  final Widget button;
  final String tooltip;
  final void Function(BuildContext anchorContext)? onSelectDevice;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        button,
        if (onSelectDevice != null)
          Positioned(
            top: -1,
            right: -1,
            child: Builder(
              builder: (badgeContext) => PikoTooltip(
                label: tooltip,
                direction: PikoTooltipDirection.top,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onSelectDevice!(badgeContext),
                    child: Semantics(
                      button: true,
                      label: tooltip,
                      excludeSemantics: true,
                      child: Container(
                        width: 15,
                        height: 15,
                        decoration: BoxDecoration(
                          color: colors.surfaceElevated,
                          shape: BoxShape.circle,
                          border: Border.all(color: colors.borderStrong),
                        ),
                        child: Icon(
                          LucideIcons.chevronUp,
                          size: 9.5,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _StageParticipant {
  const _StageParticipant({
    required this.userId,
    required this.name,
    required this.handle,
    required this.initials,
    required this.avatarUrl,
    required this.muted,
    required this.deafened,
    required this.sharing,
    required this.camera,
    required this.isSelf,
    required this.speaking,
    this.screenShareTrack,
    this.cameraTrack,
    this.tint,
    this.decoration,
  });

  final String userId;
  final String name;
  final String handle;
  final String initials;
  final String? avatarUrl;
  final Color? tint;
  final String? decoration;
  final bool muted;
  final bool deafened;
  final bool sharing;
  final bool camera;
  final bool isSelf;
  final bool speaking;
  final VoiceVideoTrack? screenShareTrack;
  final VoiceVideoTrack? cameraTrack;
}
