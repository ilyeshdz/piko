import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/server.dart';
import '../../../core/models/server_event.dart';
import '../../../ui/piko_ui.dart';
import '../workspace_controller.dart';

class ServerEventsDialog extends ConsumerStatefulWidget {
  const ServerEventsDialog({super.key, required this.server});
  final YapinServer server;

  static Future<void> show(BuildContext context, YapinServer server) =>
      showPikoDialog<void>(
        context: context,
        barrierLabel: 'Server events',
        builder: (_) => ServerEventsDialog(server: server),
      );

  @override
  ConsumerState<ServerEventsDialog> createState() => _ServerEventsDialogState();
}

class _ServerEventsDialogState extends ConsumerState<ServerEventsDialog> {
  List<YapinServerEvent> events = const [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await ref
          .read(workspaceControllerProvider.notifier)
          .fetchServerEvents(widget.server.id);
      if (!mounted) return;
      setState(() {
        events = result;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await action();
      if (!mounted) return;
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> _edit([YapinServerEvent? event]) async {
    final saved = await showPikoDialog<bool>(
      context: context,
      barrierLabel: event == null ? 'Create event' : 'Edit event',
      builder: (_) => _EventEditor(server: widget.server, event: event),
    );
    if (!mounted) return;
    if (saved == true) await _load();
  }

  Future<void> _cancel(YapinServerEvent event) async {
    final yes = await showPikoDialog<bool>(
      context: context,
      barrierLabel: 'Cancel event',
      builder: (ctx) => PikoDialog(
        title: 'Cancel event?',
        content: Text('Cancel "${event.title}" for everyone?'),
        actions: [
          PikoButton(
            label: 'Back',
            variant: PikoButtonVariant.secondary,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          PikoButton(
            label: 'Cancel event',
            variant: PikoButtonVariant.danger,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (!mounted || yes != true) return;
    await _run(
      () => ref
          .read(workspaceControllerProvider.notifier)
          .performEventAction(widget.server.id, event.id, 'cancel'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(workspaceControllerProvider);
    final manage =
        state.hasPermission(widget.server.id, 'manage_events') ||
        state.hasPermission(widget.server.id, 'manage_server');
    final colors = context.pikoColors;
    return PikoDialog(
      title: 'Events',
      maxWidth: 620,
      maxHeight: 650,
      actions: [
        if (manage)
          PikoButton(
            label: 'Create event',
            onPressed: loading ? null : () => _edit(),
          ),
      ],
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error != null) ...[
            PikoBanner(message: error!, variant: PikoBannerVariant.danger),
            const SizedBox(height: 12),
            PikoButton(label: 'Retry', onPressed: _load),
          ],
          if (loading)
            const Center(child: PikoSpinner())
          else if (events.isEmpty && error == null)
            const Text('No upcoming events yet.')
          else
            for (final event in events) ...[
              Text(
                event.title,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${event.startsAt.toLocal()} · ${event.status}',
                style: TextStyle(color: colors.textSecondary),
              ),
              if (event.location != null) Text(event.location!),
              if (event.description.isNotEmpty) Text(event.description),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  PikoButton(
                    label: 'Interested (${event.interestedCount})',
                    size: PikoButtonSize.sm,
                    variant: event.interested
                        ? PikoButtonVariant.primary
                        : PikoButtonVariant.secondary,
                    onPressed: () => _run(
                      () => ref
                          .read(workspaceControllerProvider.notifier)
                          .setEventInterest(event.id, !event.interested),
                    ),
                  ),
                  if (manage)
                    PikoButton(
                      label: 'Edit',
                      size: PikoButtonSize.sm,
                      variant: PikoButtonVariant.secondary,
                      onPressed: () => _edit(event),
                    ),
                  if (manage && event.status == 'scheduled')
                    PikoButton(
                      label: 'Start now',
                      size: PikoButtonSize.sm,
                      variant: PikoButtonVariant.secondary,
                      onPressed: () => _run(
                        () => ref
                            .read(workspaceControllerProvider.notifier)
                            .performEventAction(
                              widget.server.id,
                              event.id,
                              'start',
                            ),
                      ),
                    ),
                  if (manage && event.status == 'active')
                    PikoButton(
                      label: 'End event',
                      size: PikoButtonSize.sm,
                      variant: PikoButtonVariant.secondary,
                      onPressed: () => _run(
                        () => ref
                            .read(workspaceControllerProvider.notifier)
                            .performEventAction(
                              widget.server.id,
                              event.id,
                              'end',
                            ),
                      ),
                    ),
                  if (manage)
                    PikoButton(
                      label: 'Cancel event',
                      size: PikoButtonSize.sm,
                      variant: PikoButtonVariant.danger,
                      onPressed: () => _cancel(event),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Divider(color: colors.border),
              const SizedBox(height: 14),
            ],
        ],
      ),
    );
  }
}

class _EventEditor extends ConsumerStatefulWidget {
  const _EventEditor({required this.server, this.event});
  final YapinServer server;
  final YapinServerEvent? event;
  @override
  ConsumerState<_EventEditor> createState() => _EventEditorState();
}

class _EventEditorState extends ConsumerState<_EventEditor> {
  late final TextEditingController title, description, start, end, location;
  late String channelId, announceId, repeat;
  bool saving = false;
  String? error;
  @override
  void initState() {
    super.initState();
    final event = widget.event;
    title = TextEditingController(text: event?.title ?? '');
    description = TextEditingController(text: event?.description ?? '');
    start = TextEditingController(
      text:
          (event?.startsAt.toLocal() ??
                  DateTime.now().add(const Duration(hours: 1)))
              .toString()
              .substring(0, 16),
    );
    end = TextEditingController(
      text: event?.endsAt?.toLocal().toString().substring(0, 16) ?? '',
    );
    location = TextEditingController(text: event?.location ?? '');
    channelId = event?.channelId ?? '';
    announceId = event?.announceChannelId ?? '';
    repeat = event?.repeat ?? 'none';
  }

  @override
  void dispose() {
    title.dispose();
    description.dispose();
    start.dispose();
    end.dispose();
    location.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final starts = DateTime.tryParse(start.text.trim());
    final ends = end.text.trim().isEmpty
        ? null
        : DateTime.tryParse(end.text.trim());
    if (title.text.trim().isEmpty ||
        starts == null ||
        (end.text.trim().isNotEmpty && ends == null) ||
        (ends != null && !ends.isAfter(starts)) ||
        (channelId.isEmpty && location.text.trim().isEmpty)) {
      setState(
        () => error = 'Enter a name, a valid start and end, and a location or voice channel.',
      );
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await ref.read(workspaceControllerProvider.notifier).saveServerEvent(
        widget.server.id,
        widget.event?.id,
        {
          'title': title.text.trim(),
          'description': description.text.trim(),
          'starts_at': starts.toUtc().toIso8601String(),
          'ends_at': ends?.toUtc().toIso8601String(),
          'tz': 'UTC',
          'channel_id': channelId.isEmpty ? null : channelId,
          'location': channelId.isEmpty ? location.text.trim() : null,
          'announce_channel_id': announceId.isEmpty ? null : announceId,
          'repeat': repeat,
          'cover_path': widget.event?.coverPath,
        },
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        saving = false;
        error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final channels = ref
        .watch(workspaceControllerProvider)
        .channels
        .where((c) => c.serverId == widget.server.id)
        .toList();
    final voice = channels.where((c) => c.kind == 'voice').toList();
    final text = channels.where((c) => c.kind == 'text').toList();
    return PikoDialog(
      title: widget.event == null ? 'Create event' : 'Edit event',
      maxWidth: 560,
      maxHeight: 700,
      actions: [
        PikoButton(
          label: 'Cancel',
          variant: PikoButtonVariant.secondary,
          onPressed: saving ? null : () => Navigator.of(context).pop(),
        ),
        PikoButton(
          label: 'Save',
          loading: saving,
          onPressed: saving ? null : _save,
        ),
      ],
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PikoInput(label: 'Event name', controller: title, maxLength: 100),
          const SizedBox(height: 12),
          PikoInput(
            label: 'Description',
            controller: description,
            maxLength: 1000,
            minLines: 2,
            maxLines: 4,
          ),
          const SizedBox(height: 12),
          PikoInput(
            label: 'Start (local time: YYYY-MM-DD HH:MM)',
            controller: start,
            enabled: widget.event?.status != 'active',
          ),
          const SizedBox(height: 12),
          PikoInput(
            label: 'End (optional)',
            controller: end,
            hintText: 'YYYY-MM-DD HH:MM',
          ),
          const SizedBox(height: 12),
          const Text('Voice channel'),
          const SizedBox(height: 6),
          PikoDropdown<String>(
            value: channelId,
            items: [
              '',
              ...voice.map((c) => c.id),
              if (channelId.isNotEmpty && !voice.any((c) => c.id == channelId))
                channelId,
            ],
            labelBuilder: (id) => id.isEmpty
                ? 'Somewhere else'
                : voice.where((c) => c.id == id).firstOrNull?.name ??
                      'Unavailable voice channel',
            onChanged: (id) => setState(() => channelId = id),
          ),
          const SizedBox(height: 12),
          if (channelId.isEmpty) ...[
            PikoInput(label: 'Location', controller: location, maxLength: 200),
            const SizedBox(height: 12),
          ],
          const Text('Repeat'),
          const SizedBox(height: 6),
          PikoDropdown<String>(
            value: repeat,
            items: const ['none', 'weekly'],
            labelBuilder: (v) => v == 'weekly' ? 'Every week' : 'Just once',
            onChanged: (v) => setState(() => repeat = v),
          ),
          const SizedBox(height: 12),
          const Text('Announce in'),
          const SizedBox(height: 6),
          PikoDropdown<String>(
            value: announceId,
            items: [
              '',
              ...text.map((c) => c.id),
              if (announceId.isNotEmpty && !text.any((c) => c.id == announceId))
                announceId,
            ],
            labelBuilder: (id) => id.isEmpty
                ? 'Nowhere'
                : text.where((c) => c.id == id).firstOrNull?.name ??
                      'Unavailable channel',
            onChanged: (v) => setState(() => announceId = v),
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            PikoBanner(message: error!, variant: PikoBannerVariant.danger),
          ],
        ],
      ),
    );
  }
}
