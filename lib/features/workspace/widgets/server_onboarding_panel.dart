import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/server.dart';
import '../../../core/models/server_onboarding.dart';
import '../../../ui/piko_ui.dart';
import 'message_formatters.dart';
import '../workspace_controller.dart';

class ServerOnboardingPanel extends ConsumerStatefulWidget {
  const ServerOnboardingPanel({super.key, required this.server});
  final YapinServer server;
  @override
  ConsumerState<ServerOnboardingPanel> createState() =>
      ServerOnboardingPanelState();
}

class _AnswerDraft {
  _AnswerDraft(YapinOnboardingAnswer value)
    : label = TextEditingController(text: value.label),
      emoji = TextEditingController(text: value.emoji ?? ''),
      roleIds = List.of(value.roleIds);
  final TextEditingController label;
  final TextEditingController emoji;
  final List<String> roleIds;
  YapinOnboardingAnswer toValue() => YapinOnboardingAnswer(
    label: label.text,
    emoji: emoji.text,
    roleIds: List.of(roleIds),
  );
  void dispose() {
    label.dispose();
    emoji.dispose();
  }
}

class _QuestionDraft {
  _QuestionDraft(YapinOnboardingQuestion value)
    : title = TextEditingController(text: value.title),
      multi = value.multi,
      answers = value.answers.map(_AnswerDraft.new).toList();
  final TextEditingController title;
  bool multi;
  final List<_AnswerDraft> answers;
  YapinOnboardingQuestion toValue() => YapinOnboardingQuestion(
    title: title.text,
    multi: multi,
    answers: answers.map((answer) => answer.toValue()).toList(),
  );
  void dispose() {
    title.dispose();
    for (final answer in answers) {
      answer.dispose();
    }
  }
}

class ServerOnboardingPanelState extends ConsumerState<ServerOnboardingPanel> {
  bool loading = true;
  bool saving = false;
  bool enabled = false;
  bool requiredToChat = false;
  String channelId = '';
  String? error;
  String? notice;
  String? savedJson;
  final List<_QuestionDraft> _questions = [];

  YapinOnboardingConfig get config => YapinOnboardingConfig(
    enabled: enabled,
    required: requiredToChat,
    defaultChannelId: channelId.isEmpty ? null : channelId,
    questions: _questions.map((question) => question.toValue()).toList(),
  );
  bool get hasChanges =>
      savedJson != null && jsonEncode(config.toJson()) != savedJson;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
  }

  @override
  void dispose() {
    for (final question in _questions) {
      question.dispose();
    }
    super.dispose();
  }

  void apply(YapinOnboardingConfig value) {
    final previous = List<_QuestionDraft>.of(_questions);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final question in previous) {
        question.dispose();
      }
    });
    _questions
      ..clear()
      ..addAll(value.questions.map(_QuestionDraft.new));
    enabled = value.enabled;
    requiredToChat = value.required;
    channelId = value.defaultChannelId ?? '';
    savedJson = jsonEncode(config.toJson());
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final value = await ref
          .read(workspaceControllerProvider.notifier)
          .fetchServerOnboarding(widget.server.id);
      if (!mounted) return;
      setState(() {
        apply(value);
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = e.toString();
      });
    }
  }

  Future<void> save() async {
    if (saving) return;
    setState(() {
      saving = true;
      error = null;
      notice = null;
    });
    try {
      final controller = ref.read(workspaceControllerProvider.notifier);
      await controller.saveServerOnboarding(widget.server.id, config);
      if (!mounted) return;
      final refreshed = await controller.fetchServerOnboarding(
        widget.server.id,
      );
      if (!mounted) return;
      setState(() {
        apply(refreshed);
        saving = false;
        notice = 'Onboarding saved.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        saving = false;
        error = e.toString();
      });
    }
  }

  void preview() {
    final current = config;
    final availableEmojis = ref
        .read(workspaceControllerProvider)
        .emojisById
        .values
        .toList();
    final selected = <int, Set<int>>{};
    var step = 0;
    showPikoDialog<void>(
      context: context,
      barrierLabel: 'Onboarding preview',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => PikoDialog(
          title: 'Onboarding preview',
          subtitle: current.questions.isEmpty
              ? 'No questions are configured yet.'
              : 'Question ${step + 1} of ${current.questions.length} · This preview does not change any roles.',
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  PikoServerIcon(initials: widget.server.initials, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Welcome to ${widget.server.name}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          'A few quick choices help personalize your channels.',
                          style: TextStyle(
                            color: context.pikoColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              if (current.questions.isEmpty)
                const Text('No questions configured.'),
              if (current.questions.isNotEmpty) ...[
                PikoProgressBar(value: (step + 1) / current.questions.length),
                const SizedBox(height: 18),
                Text(
                  current.questions[step].title.isEmpty
                      ? 'Untitled question'
                      : current.questions[step].title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  current.questions[step].multi
                      ? 'Choose one or more'
                      : 'Choose one',
                ),
                for (
                  var ai = 0;
                  ai < current.questions[step].answers.length;
                  ai++
                )
                  PikoSettingTile(
                    compact: true,
                    title: current.questions[step].answers[ai].label,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if ((current.questions[step].answers[ai].emoji ?? '')
                            .isNotEmpty)
                          PikoEmojiDisplay(
                            value: current.questions[step].answers[ai].emoji!,
                            emojis: availableEmojis,
                            size: 20,
                          ),
                        const SizedBox(width: 8),
                        PikoSwitch(
                          value: selected[step]?.contains(ai) ?? false,
                          onChanged: (value) => update(() {
                            final answers = selected.putIfAbsent(
                              step,
                              () => <int>{},
                            );
                            if (!value) {
                              answers.remove(ai);
                            } else {
                              if (!current.questions[step].multi) {
                                answers.clear();
                              }
                              answers.add(ai);
                            }
                          }),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
              ],
            ],
          ),
          actions: [
            if (step > 0)
              PikoButton(
                label: 'Back',
                variant: PikoButtonVariant.secondary,
                onPressed: () => update(() => step--),
              ),
            if (current.questions.isNotEmpty &&
                step < current.questions.length - 1)
              PikoButton(
                label: 'Next',
                onPressed:
                    current.required &&
                        (selected[step]?.isNotEmpty ?? false) == false
                    ? null
                    : () => update(() => step++),
              ),
            PikoButton(
              label:
                  current.questions.isNotEmpty &&
                      step == current.questions.length - 1
                  ? 'Finish'
                  : 'Close',
              onPressed:
                  current.required &&
                      current.questions.isNotEmpty &&
                      (selected[step]?.isNotEmpty ?? false) == false
                  ? null
                  : () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(workspaceControllerProvider);
    final colors = context.pikoColors;
    final roles = state.rolesByServer[widget.server.id] ?? const <YapinRole>[];
    final eligible = roles
        .where((role) => state.canAssignOnboardingRole(widget.server.id, role))
        .toList();
    final channels = state.channels
        .where(
          (channel) =>
              channel.serverId == widget.server.id &&
              channel.kind == 'text' &&
              !channel.isTicket,
        )
        .toList();
    final channelOptions = <String>[
      '',
      ...channels.map((channel) => channel.id),
    ];
    if (channelId.isNotEmpty && !channelOptions.contains(channelId)) {
      channelOptions.add(channelId);
    }
    if (loading) return const Center(child: PikoSpinner());
    if (savedJson == null) {
      return Column(
        children: [
          PikoBanner(
            message: error ?? 'Could not load onboarding.',
            variant: PikoBannerVariant.danger,
          ),
          const SizedBox(height: 12),
          PikoButton(label: 'Retry', onPressed: load),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Help new members find their place with questions and roles.',
          style: TextStyle(color: colors.textSecondary),
        ),
        const SizedBox(height: 12),
        PikoSettingTile(
          title: 'Enable onboarding',
          description: 'New members can answer the questions when they join.',
          trailing: PikoSwitch(
            value: enabled,
            onChanged: saving
                ? null
                : (value) => setState(() => enabled = value),
          ),
        ),
        PikoSettingTile(
          title: 'Require completion before chatting',
          description: 'New members can read but cannot send messages until they finish.',
          trailing: PikoSwitch(
            value: requiredToChat,
            onChanged: saving
                ? null
                : (value) => setState(() => requiredToChat = value),
          ),
        ),
        const SizedBox(height: 12),
        PikoSettingsField(
          label: 'Starting channel',
          child: PikoDropdown<String>(
            value: channelId,
            items: channelOptions,
            labelBuilder: (id) => id.isEmpty
                ? 'Same as usual'
                : channels
                          .where((channel) => channel.id == id)
                          .firstOrNull
                          ?.name ??
                      'Unavailable channel',
            onChanged: saving ? null : (id) => setState(() => channelId = id),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Questions',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Answers can grant up to five eligible roles. Roles with moderation permissions cannot be used.',
          style: TextStyle(color: colors.textSecondary),
        ),
        if (_questions.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('No questions yet.'),
          ),
        for (var qi = 0; qi < _questions.length; qi++)
          _QuestionOrderCard(
            key: ObjectKey(_questions[qi]),
            index: qi,
            onMove: (from, to) => setState(() {
              final question = _questions.removeAt(from);
              _questions.insert(to, question);
            }),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const SizedBox(height: 16),
                Divider(color: colors.border),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(LucideIcons.gripVertical, size: 18),
                    Expanded(
                      child: PikoInput(
                        label: 'Question ${qi + 1}',
                        controller: _questions[qi].title,
                        enabled: !saving,
                        maxLength: 100,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    PikoIconButton(
                      icon: LucideIcons.chevronUp,
                      tooltip: 'Move question up',
                      onPressed: saving || qi == 0
                          ? null
                          : () => setState(() {
                              final question = _questions.removeAt(qi);
                              _questions.insert(qi - 1, question);
                            }),
                    ),
                    PikoIconButton(
                      icon: LucideIcons.chevronDown,
                      tooltip: 'Move question down',
                      onPressed: saving || qi == _questions.length - 1
                          ? null
                          : () => setState(() {
                              final question = _questions.removeAt(qi);
                              _questions.insert(qi + 1, question);
                            }),
                    ),
                    PikoIconButton(
                      icon: LucideIcons.trash2,
                      tooltip: 'Remove question ${qi + 1}',
                      danger: true,
                      onPressed: saving
                          ? null
                          : () {
                              final removed = _questions[qi];
                              setState(() => _questions.removeAt(qi));
                              WidgetsBinding.instance.addPostFrameCallback(
                                (_) => removed.dispose(),
                              );
                            },
                    ),
                  ],
                ),
                PikoSettingTile(
                  compact: true,
                  title: 'Allow multiple answers',
                  trailing: PikoSwitch(
                    value: _questions[qi].multi,
                    onChanged: saving
                        ? null
                        : (value) =>
                              setState(() => _questions[qi].multi = value),
                  ),
                ),
                for (var ai = 0; ai < _questions[qi].answers.length; ai++) ...[
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: PikoInput(
                          label: 'Answer ${ai + 1}',
                          controller: _questions[qi].answers[ai].label,
                          enabled: !saving,
                          maxLength: 60,
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 44,
                        height: 44,
                        child: PikoEmojiInput(
                          value: _questions[qi].answers[ai].emoji.text.isEmpty
                              ? null
                              : _questions[qi].answers[ai].emoji.text,
                          emojis: state.emojisById.values.toList(),
                          enabled: !saving,
                          onChanged: (value) => setState(
                            () => _questions[qi].answers[ai].emoji.text =
                                value ?? '',
                          ),
                        ),
                      ),
                      PikoIconButton(
                        icon: LucideIcons.x,
                        tooltip: 'Remove answer ${ai + 1}',
                        onPressed: saving
                            ? null
                            : () {
                                final removed = _questions[qi].answers[ai];
                                setState(
                                  () => _questions[qi].answers.removeAt(ai),
                                );
                                WidgetsBinding.instance.addPostFrameCallback(
                                  (_) => removed.dispose(),
                                );
                              },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final id in _questions[qi].answers[ai].roleIds)
                        PikoButton(
                          label:
                              'Remove ${roles.where((role) => role.id == id).firstOrNull?.name ?? 'unavailable role'}',
                          size: PikoButtonSize.sm,
                          variant: PikoButtonVariant.secondary,
                          onPressed: saving
                              ? null
                              : () => setState(
                                  () => _questions[qi].answers[ai].roleIds
                                      .remove(id),
                                ),
                        ),
                      if (_questions[qi].answers[ai].roleIds.length < 5 &&
                          eligible.any(
                            (role) => !_questions[qi].answers[ai].roleIds
                                .contains(role.id),
                          ))
                        PikoDropdown<String>(
                          value: '',
                          width: 180,
                          items: [
                            '',
                            ...eligible
                                .where(
                                  (role) => !_questions[qi].answers[ai].roleIds
                                      .contains(role.id),
                                )
                                .map((role) => role.id),
                          ],
                          labelBuilder: (id) => id.isEmpty
                              ? 'Add role'
                              : eligible
                                    .firstWhere((role) => role.id == id)
                                    .name,
                          leadingBuilder: (id) {
                            final role = eligible
                                .where((role) => role.id == id)
                                .firstOrNull;
                            if (role == null) return null;
                            return Icon(
                              LucideIcons.circle,
                              size: 12,
                              color:
                                  parseHexColor(role.color) ??
                                  context.pikoColors.textSecondary,
                            );
                          },
                          onChanged: saving
                              ? null
                              : (id) {
                                  if (id.isNotEmpty) {
                                    setState(
                                      () => _questions[qi].answers[ai].roleIds
                                          .add(id),
                                    );
                                  }
                                },
                        ),
                    ],
                  ),
                  if (_questions[qi].answers[ai].roleIds.any(
                    (id) => !eligible.any((role) => role.id == id),
                  )) ...[
                    const SizedBox(height: 8),
                    const PikoBanner(
                      message: 'Remove unavailable or ineligible roles before saving.',
                      variant: PikoBannerVariant.warning,
                    ),
                  ],
                ],
                const SizedBox(height: 10),
                if (_questions[qi].answers.length < 10)
                  PikoButton(
                    label: 'Add answer',
                    size: PikoButtonSize.sm,
                    variant: PikoButtonVariant.secondary,
                    onPressed: saving
                        ? null
                        : () => setState(
                            () => _questions[qi].answers.add(
                              _AnswerDraft(
                                const YapinOnboardingAnswer(label: ''),
                              ),
                            ),
                          ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (_questions.length < 5)
              PikoButton(
                label: 'Add question',
                variant: PikoButtonVariant.secondary,
                onPressed: saving
                    ? null
                    : () => setState(
                        () => _questions.add(
                          _QuestionDraft(
                            const YapinOnboardingQuestion(
                              title: '',
                              answers: [YapinOnboardingAnswer(label: '')],
                            ),
                          ),
                        ),
                      ),
              ),
            PikoButton(
              label: 'Preview',
              variant: PikoButtonVariant.secondary,
              onPressed: preview,
            ),
            if (hasChanges)
              PikoButton(
                label: 'Save',
                loading: saving,
                onPressed: saving ? null : save,
              ),
          ],
        ),
        if (error != null) ...[
          const SizedBox(height: 12),
          PikoBanner(message: error!, variant: PikoBannerVariant.danger),
        ],
        if (notice != null) ...[
          const SizedBox(height: 12),
          PikoBanner(message: notice!, variant: PikoBannerVariant.success),
        ],
      ],
    );
  }
}

class _QuestionOrderCard extends StatelessWidget {
  const _QuestionOrderCard({
    super.key,
    required this.index,
    required this.onMove,
    required this.child,
  });

  final int index;
  final void Function(int from, int to) onMove;
  final Widget child;

  @override
  Widget build(BuildContext context) => DragTarget<int>(
    onWillAcceptWithDetails: (details) => details.data != index,
    onAcceptWithDetails: (details) {
      final from = details.data;
      onMove(from, index);
    },
    builder: (context, candidates, _) => LongPressDraggable<int>(
      data: index,
      feedback: Material(
        color: Colors.transparent,
        child: Opacity(opacity: .85, child: child),
      ),
      childWhenDragging: Opacity(opacity: .35, child: child),
      child: DecoratedBox(
        decoration: candidates.isEmpty
            ? const BoxDecoration()
            : BoxDecoration(
                border: Border.all(
                  color: context.pikoColors.accent,
                  width: 1.5,
                ),
                borderRadius: BorderRadius.circular(PikoRadii.md),
              ),
        child: child,
      ),
    ),
  );
}
