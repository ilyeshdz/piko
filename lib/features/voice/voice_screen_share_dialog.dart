import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/voice_audio_bridge.dart';
import '../../core/voice/voice_session.dart';
import '../../ui/piko_ui.dart';
import '../settings/settings_controller.dart';
import 'voice_controller.dart';

/// Stops an active share immediately, or opens the source & quality picker
/// before starting a new share.
Future<void> handleVoiceScreenShareAction(
  BuildContext context,
  WidgetRef ref,
) async {
  final call = ref.read(voiceControllerProvider).call;
  if (call == null || !call.canToggleMedia) return;
  final controller = ref.read(voiceControllerProvider.notifier);
  if (call.screenShareActive) {
    await controller.toggleScreenShare();
    return;
  }
  final options = await showPikoDialog<VoiceScreenShareOptions>(
    context: context,
    builder: (_) => const VoiceScreenShareDialog(),
  );
  if (options == null) return;
  ref
      .read(settingsControllerProvider.notifier)
      .setVoiceScreenShare(options.preferences);
  await controller.toggleScreenShare(options: options);
}

class VoiceScreenShareDialog extends ConsumerStatefulWidget {
  const VoiceScreenShareDialog({super.key});

  @override
  ConsumerState<VoiceScreenShareDialog> createState() =>
      _VoiceScreenShareDialogState();
}

class _VoiceScreenShareDialogState
    extends ConsumerState<VoiceScreenShareDialog> {
  final _filterController = TextEditingController();
  Timer? _refreshTimer;
  List<VoiceScreenShareSource> _sources = const <VoiceScreenShareSource>[];
  VoiceScreenShareSourceKind _tab = VoiceScreenShareSourceKind.screen;
  String? _selectedId;
  late VoiceScreenShareMode _mode;
  late VoiceScreenShareResolution _resolution;
  late int _fps;
  bool _loading = true;
  bool _refreshing = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    final prefs = ref.read(settingsControllerProvider).voiceScreenShare;
    _mode = prefs.mode;
    _resolution = prefs.resolution;
    _fps = normalizeVoiceScreenShareFps(prefs.fps);
    _filterController.addListener(() {
      if (mounted) setState(() {});
    });
    unawaited(_loadSources(initial: true));
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => unawaited(_loadSources()),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _filterController.dispose();
    super.dispose();
  }

  Future<void> _loadSources({bool initial = false}) async {
    if (_refreshing) return;
    _refreshing = true;
    if (initial && mounted) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    try {
      final fetched = await ref
          .read(voiceControllerProvider.notifier)
          .listScreenShareSources();
      if (!mounted) return;
      setState(() {
        _sources = fetched;
        _loading = false;
        _failed = false;
        _ensureValidSelection();
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    } finally {
      _refreshing = false;
    }
  }

  void _ensureValidSelection() {
    final activeItems = _filteredSourcesForTab(_tab);
    if (_selectedId != null &&
        activeItems.any((source) => source.id == _selectedId)) {
      return;
    }
    _selectedId = activeItems.firstOrNull?.id;
  }

  List<VoiceScreenShareSource> _sourcesForTab(
    VoiceScreenShareSourceKind kind,
  ) => _sources.where((source) => source.kind == kind).toList();

  List<VoiceScreenShareSource> _filteredSourcesForTab(
    VoiceScreenShareSourceKind kind,
  ) {
    final items = _sourcesForTab(kind);
    if (kind != VoiceScreenShareSourceKind.window) return items;
    final query = _filterController.text.trim().toLowerCase();
    if (query.isEmpty) return items;
    return items.where((source) {
      final name = source.name.toLowerCase();
      final app = source.appName?.toLowerCase() ?? '';
      return name.contains(query) || app.contains(query);
    }).toList();
  }

  VoiceScreenShareSource? get _selectedSource {
    if (_selectedId == null) return null;
    for (final source in _sources) {
      if (source.id == _selectedId) return source;
    }
    return null;
  }

  void _selectTab(VoiceScreenShareSourceKind tab) {
    if (_tab == tab) return;
    setState(() {
      _tab = tab;
      _ensureValidSelection();
    });
  }

  void _submit() {
    final source = _selectedSource;
    Navigator.of(context).pop(
      VoiceScreenShareOptions(
        sourceId: source?.id,
        sourceWidth: source?.width,
        sourceHeight: source?.height,
        mode: _mode,
        resolution: _resolution,
        fps: _fps,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final screens = _sourcesForTab(VoiceScreenShareSourceKind.screen);
    final windows = _sourcesForTab(VoiceScreenShareSourceKind.window);
    final visible = _filteredSourcesForTab(_tab);
    final selected = _selectedSource;
    final canSubmit =
        selected != null ||
        (!_loading &&
            !_failed &&
            _sources.isEmpty &&
            !VoiceAudioBridge.isMacOS);

    return PikoDialog(
      title: 'Share your screen',
      subtitle:
          'Choose a screen or application window, then pick your stream quality.',
      maxWidth: 680,
      maxHeight: 740,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              _TabButton(
                label: 'Screens (${screens.length})',
                icon: LucideIcons.monitor,
                selected: _tab == VoiceScreenShareSourceKind.screen,
                onTap: () => _selectTab(VoiceScreenShareSourceKind.screen),
              ),
              const SizedBox(width: 8),
              _TabButton(
                label: 'Applications (${windows.length})',
                icon: LucideIcons.appWindow,
                selected: _tab == VoiceScreenShareSourceKind.window,
                onTap: () => _selectTab(VoiceScreenShareSourceKind.window),
              ),
              const Spacer(),
              PikoIconButton(
                icon: LucideIcons.refreshCw,
                tooltip: 'Refresh sources',
                size: 32,
                iconSize: 15,
                onPressed: () => unawaited(_loadSources(initial: _sources.isEmpty)),
              ),
            ],
          ),
          if (_tab == VoiceScreenShareSourceKind.window &&
              windows.length > 4) ...<Widget>[
            const SizedBox(height: 10),
            PikoInput(
              controller: _filterController,
              hintText: 'Filter applications…',
              isDense: true,
              prefixIcon: LucideIcons.search,
            ),
          ],
          const SizedBox(height: 12),
          _buildSourceArea(colors, visible, windows.length),
          const SizedBox(height: 18),
          Text(
            "What you're sharing",
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: _ModeCard(
                  title: 'Sharp text',
                  description: 'Crisp text and UI details',
                  icon: LucideIcons.fileText,
                  selected: _mode == VoiceScreenShareMode.detail,
                  onTap: () =>
                      setState(() => _mode = VoiceScreenShareMode.detail),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ModeCard(
                  title: 'Smooth motion',
                  description: 'Smooth frame rate for games & video',
                  icon: LucideIcons.gamepad2,
                  selected: _mode == VoiceScreenShareMode.motion,
                  onTap: () =>
                      setState(() => _mode = VoiceScreenShareMode.motion),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Quality',
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final resolution in VoiceScreenShareResolution.values)
                _SegmentOption(
                  label: resolution.label,
                  selected: _resolution == resolution,
                  onTap: () => setState(() => _resolution = resolution),
                ),
              Container(
                width: 1,
                height: 28,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                color: colors.border,
              ),
              for (final fps in voiceScreenShareFpsChoices)
                _SegmentOption(
                  label: '$fps fps',
                  selected: _fps == fps,
                  onTap: () => setState(() => _fps = fps),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Icon(LucideIcons.volumeOff, size: 14, color: colors.textMuted),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  VoiceAudioBridge.isMacOS
                      ? 'Screens and applications are shared without system audio on macOS.'
                      : 'Screens and applications are shared without system audio.',
                  style: TextStyle(color: colors.textMuted, fontSize: 11.5),
                ),
              ),
            ],
          ),
        ],
      ),
      actions: <Widget>[
        PikoButton(
          label: 'Cancel',
          variant: PikoButtonVariant.ghost,
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        PikoButton(
          label: 'Go live',
          icon: LucideIcons.monitorUp,
          variant: PikoButtonVariant.primary,
          onPressed: canSubmit ? _submit : null,
        ),
      ],
    );
  }

  Widget _buildSourceArea(
    PikoColors colors,
    List<VoiceScreenShareSource> visible,
    int totalWindows,
  ) {
    if (_loading) {
      return Container(
        height: 180,
        decoration: BoxDecoration(
          color: colors.sidebarBg,
          borderRadius: BorderRadius.circular(PikoRadii.lg),
          border: Border.all(color: colors.border),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const PikoSpinner(size: 20),
              const SizedBox(height: 10),
              Text(
                'Looking for screens and windows…',
                style: TextStyle(color: colors.textSecondary, fontSize: 12.5),
              ),
            ],
          ),
        ),
      );
    }

    if (_failed && _sources.isEmpty) {
      return const PikoBanner(
        variant: PikoBannerVariant.warning,
        message:
            "Couldn't see your screens. On macOS, allow Piko in System Settings → Privacy & Security → Screen & System Audio Recording, then click Refresh.",
      );
    }

    if (visible.isEmpty) {
      final emptyMessage = _tab == VoiceScreenShareSourceKind.screen
          ? (VoiceAudioBridge.isMacOS
                ? "No screens found. On macOS, allow Piko in System Settings → Privacy & Security → Screen & System Audio Recording, then click Refresh."
                : 'No screens found.')
          : (totalWindows == 0
                ? 'No open application windows found.'
                : 'No application windows match your filter.');
      return PikoBanner(
        variant: _tab == VoiceScreenShareSourceKind.screen &&
                VoiceAudioBridge.isMacOS
            ? PikoBannerVariant.warning
            : PikoBannerVariant.info,
        message: emptyMessage,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 560 ? 3 : 2;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 1.24,
          ),
          itemCount: visible.length,
          itemBuilder: (context, index) {
            final source = visible[index];
            return _SourceCard(
              source: source,
              selected: source.id == _selectedId,
              onTap: () => setState(() => _selectedId = source.id),
            );
          },
        );
      },
    );
  }
}

class _TabButton extends StatefulWidget {
  const _TabButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_TabButton> createState() => _TabButtonState();
}

class _TabButtonState extends State<_TabButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final bg = widget.selected
        ? colors.activeItemBg
        : (_hovered ? colors.hoverBg : colors.sidebarBg);
    final border = widget.selected ? colors.accent : colors.border;
    final fg = widget.selected ? colors.textPrimary : colors.textSecondary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Semantics(
          button: true,
          selected: widget.selected,
          label: widget.label,
          excludeSemantics: true,
          child: AnimatedContainer(
            duration: PikoMotion.fast,
            curve: PikoMotion.curve,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(PikoRadii.md),
              border: Border.all(color: border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(widget.icon, size: 14, color: fg),
                const SizedBox(width: 6),
                Text(
                  widget.label,
                  style: TextStyle(
                    color: fg,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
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

class _SourceCard extends StatefulWidget {
  const _SourceCard({
    required this.source,
    required this.selected,
    required this.onTap,
  });

  final VoiceScreenShareSource source;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SourceCard> createState() => _SourceCardState();
}

class _SourceCardState extends State<_SourceCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final source = widget.source;
    final fallbackIcon = source.kind == VoiceScreenShareSourceKind.screen
        ? LucideIcons.monitor
        : LucideIcons.appWindow;
    final res = source.resolutionLabel;
    final subtitle =
        source.kind == VoiceScreenShareSourceKind.window &&
            source.appName != null &&
            source.appName != source.name
        ? source.appName
        : null;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Semantics(
          button: true,
          selected: widget.selected,
          label: source.name,
          excludeSemantics: true,
          child: AnimatedContainer(
            duration: PikoMotion.fast,
            curve: PikoMotion.curve,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: widget.selected
                  ? colors.activeItemBg
                  : (_hovered ? colors.hoverBg : colors.sidebarBg),
              borderRadius: BorderRadius.circular(PikoRadii.lg),
              border: Border.all(
                color: widget.selected
                    ? colors.accent
                    : (_hovered ? colors.borderStrong : colors.border),
                width: widget.selected ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(PikoRadii.md),
                    child: ColoredBox(
                      color: colors.railBg,
                      child: Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          if (source.thumbnailBytes != null)
                            Image.memory(
                              source.thumbnailBytes!,
                              fit: BoxFit.cover,
                              cacheWidth: 360,
                              gaplessPlayback: true,
                              errorBuilder: (_, _, _) => Center(
                                child: Icon(
                                  fallbackIcon,
                                  size: 28,
                                  color: colors.textMuted,
                                ),
                              ),
                            )
                          else
                            Center(
                              child: Icon(
                                fallbackIcon,
                                size: 28,
                                color: colors.textMuted,
                              ),
                            ),
                          if (res != null)
                            Positioned(
                              right: 6,
                              bottom: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.surfaceElevated.withValues(
                                    alpha: 0.88,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    PikoRadii.xs,
                                  ),
                                  border: Border.all(color: colors.border),
                                ),
                                child: Text(
                                  res,
                                  style: TextStyle(
                                    color: colors.textSecondary,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    if (source.appIconBytes != null)
                      Image.memory(
                        source.appIconBytes!,
                        width: 15,
                        height: 15,
                        cacheWidth: 32,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => Icon(
                          fallbackIcon,
                          size: 13,
                          color: colors.textMuted,
                        ),
                      )
                    else
                      Icon(fallbackIcon, size: 13, color: colors.textMuted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            source.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (subtitle != null)
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: colors.textMuted,
                                fontSize: 10,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeCard extends StatefulWidget {
  const _ModeCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String description;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_ModeCard> createState() => _ModeCardState();
}

class _ModeCardState extends State<_ModeCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Semantics(
          button: true,
          selected: widget.selected,
          label: widget.title,
          excludeSemantics: true,
          child: AnimatedContainer(
            duration: PikoMotion.fast,
            curve: PikoMotion.curve,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: widget.selected
                  ? colors.activeItemBg
                  : (_hovered ? colors.hoverBg : colors.sidebarBg),
              borderRadius: BorderRadius.circular(PikoRadii.md),
              border: Border.all(
                color: widget.selected
                    ? colors.accent
                    : (_hovered ? colors.borderStrong : colors.border),
                width: widget.selected ? 2 : 1,
              ),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: colors.surfaceElevated,
                    borderRadius: BorderRadius.circular(PikoRadii.sm),
                  ),
                  child: Icon(
                    widget.icon,
                    size: 16,
                    color: widget.selected ? colors.accent : colors.textMuted,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        widget.title,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        widget.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: 10.5,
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

class _SegmentOption extends StatefulWidget {
  const _SegmentOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SegmentOption> createState() => _SegmentOptionState();
}

class _SegmentOptionState extends State<_SegmentOption> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Semantics(
          button: true,
          selected: widget.selected,
          label: widget.label,
          excludeSemantics: true,
          child: AnimatedContainer(
            duration: PikoMotion.fast,
            curve: PikoMotion.curve,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: widget.selected
                  ? colors.activeItemBg
                  : (_hovered ? colors.hoverBg : colors.sidebarBg),
              borderRadius: BorderRadius.circular(PikoRadii.md),
              border: Border.all(
                color: widget.selected ? colors.accent : colors.border,
              ),
            ),
            child: Text(
              widget.label,
              style: TextStyle(
                color: widget.selected
                    ? colors.textPrimary
                    : colors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
