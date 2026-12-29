import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/models/message.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../core/realtime/realtime_models.dart';
import '../workspace_state.dart';

const List<String> _quickEmojis = <String>['👍', '❤️', '🚀', '😄', '✨'];

class ChatPane extends StatefulWidget {
  const ChatPane({
    super.key,
    required this.state,
    required this.onSendMessage,
    required this.onEditMessage,
    required this.onDeleteMessage,
    required this.onRetryMessage,
    required this.onDiscardMessage,
    required this.onToggleReaction,
    required this.onLoadOlder,
    required this.onToggleMembers,
    required this.onTyping,
    required this.onDismissNotice,
  });

  final WorkspaceState state;
  final Future<void> Function(String content, {String? replyToId}) onSendMessage;
  final Future<void> Function(
    String messageId,
    String channelId,
    String content,
  ) onEditMessage;
  final Future<void> Function(String messageId, String channelId)
      onDeleteMessage;
  final Future<void> Function(String messageId, String channelId) onRetryMessage;
  final void Function(String messageId, String channelId) onDiscardMessage;
  final Future<void> Function(String messageId, String emoji) onToggleReaction;
  final VoidCallback onLoadOlder;
  final VoidCallback onToggleMembers;
  final VoidCallback onTyping;
  final VoidCallback onDismissNotice;

  @override
  State<ChatPane> createState() => _ChatPaneState();
}

class _ChatPaneState extends State<ChatPane> {
  final _composerController = TextEditingController();
  final _scrollController = ScrollController();
  late final FocusNode _composerFocus;

  YapinMessage? _replyingTo;
  YapinMessage? _editingMessage;
  DateTime _lastTypingSent = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _composerFocus = FocusNode(onKeyEvent: _handleKeyEvent);
  }

  @override
  void didUpdateWidget(covariant ChatPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.activeChannelId != widget.state.activeChannelId) {
      _replyingTo = null;
      _editingMessage = null;
      _composerController.clear();
    }
    final prevLen = oldWidget.state.activeMessages.length;
    final nextLen = widget.state.activeMessages.length;
    if (nextLen > prevLen && _scrollController.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scrollController.hasClients) return;
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      });
    }
  }

  @override
  void dispose() {
    _composerController.dispose();
    _scrollController.dispose();
    _composerFocus.dispose();
    super.dispose();
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape &&
        (_replyingTo != null || _editingMessage != null)) {
      setState(() {
        _replyingTo = null;
        _editingMessage = null;
        _composerController.clear();
      });
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      final shift = HardwareKeyboard.instance.isShiftPressed;
      if (!shift) {
        _submit();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  void _submit() {
    final text = _composerController.text.trim();
    if (text.isEmpty) return;

    final editing = _editingMessage;
    final replying = _replyingTo;
    _composerController.clear();
    setState(() {
      _editingMessage = null;
      _replyingTo = null;
    });

    if (editing != null) {
      widget.onEditMessage(editing.id, editing.channelId, text);
    } else {
      widget.onSendMessage(text, replyToId: replying?.id);
    }
    _composerFocus.requestFocus();
  }

  void _onComposerChanged(String value) {
    if (value.isEmpty) return;
    final now = DateTime.now();
    if (now.difference(_lastTypingSent) > const Duration(seconds: 4)) {
      _lastTypingSent = now;
      widget.onTyping();
    }
  }

  void _startReply(YapinMessage message) {
    setState(() {
      _editingMessage = null;
      _replyingTo = message;
    });
    _composerFocus.requestFocus();
  }

  void _startEdit(YapinMessage message) {
    setState(() {
      _replyingTo = null;
      _editingMessage = message;
      _composerController.text = message.content;
      _composerController.selection = TextSelection.collapsed(
        offset: message.content.length,
      );
    });
    _composerFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final state = widget.state;
    final channel = state.activeChannel;
    final messages = state.activeMessages;
    final isLoading = channel != null &&
        state.loadingChannels.contains(channel.id);
    final hasMore = channel != null &&
        (state.hasMoreByChannel[channel.id] ?? false);

    return ColoredBox(
      color: colors.chatBg,
      child: Column(
        children: <Widget>[
          _ChatHeader(
            state: state,
            onToggleMembers: widget.onToggleMembers,
          ),
          if (state.noticeMessage != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: colors.accentSoft,
                border: Border(bottom: BorderSide(color: colors.border)),
              ),
              child: Row(
                children: <Widget>[
                  Icon(Icons.info_outline, size: 16, color: colors.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      state.noticeMessage!,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: widget.onDismissNotice,
                    icon: Icon(
                      Icons.close,
                      size: 16,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: channel == null
                ? Center(
                    child: Text(
                      'Select a channel to start chatting.',
                      style: TextStyle(color: colors.textMuted, fontSize: 14),
                    ),
                  )
                : isLoading && messages.isEmpty
                    ? Center(
                        child: CircularProgressIndicator(color: colors.accent),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        itemCount: messages.length + (hasMore ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (hasMore && index == 0) {
                            return Center(
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: TextButton(
                                  onPressed:
                                      isLoading ? null : widget.onLoadOlder,
                                  child: Text(
                                    isLoading
                                        ? 'Loading older messages…'
                                        : 'Load older messages',
                                  ),
                                ),
                              ),
                            );
                          }

                          final msgIndex = hasMore ? index - 1 : index;
                          final message = messages[msgIndex];
                          final prev =
                              msgIndex > 0 ? messages[msgIndex - 1] : null;
                          final showDateHeader = prev == null ||
                              !_sameDay(prev.createdAt, message.createdAt);
                          final grouped = !showDateHeader &&
                              prev.authorId == message.authorId &&
                              message.replyToId == null &&
                              message.createdAt
                                      .difference(prev.createdAt)
                                      .inMinutes <
                                  5;

                          final replyTarget = message.replyToId != null
                              ? messages
                                  .where((m) => m.id == message.replyToId)
                                  .firstOrNull
                              : null;

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              if (showDateHeader)
                                _DateDivider(date: message.createdAt),
                              _MessageRow(
                                message: message,
                                grouped: grouped,
                                isOwn: message.authorId == state.currentUserId,
                                state: state,
                                replyTarget: replyTarget,
                                reactions:
                                    state.reactionsByMessage[message.id] ??
                                        const <YapinReaction>[],
                                onReply: () => _startReply(message),
                                onEdit: () => _startEdit(message),
                                onDelete: () => widget.onDeleteMessage(
                                  message.id,
                                  message.channelId,
                                ),
                                onRetry: () => widget.onRetryMessage(
                                  message.id,
                                  message.channelId,
                                ),
                                onDiscard: () => widget.onDiscardMessage(
                                  message.id,
                                  message.channelId,
                                ),
                                onToggleReaction: (emoji) =>
                                    widget.onToggleReaction(message.id, emoji),
                              ),
                            ],
                          );
                        },
                      ),
          ),
          _TypingBar(users: state.activeTypingUsers),
          if (channel != null && channel.isTextLike)
            _Composer(
              controller: _composerController,
              focusNode: _composerFocus,
              placeholder: _editingMessage != null
                  ? 'Edit message...'
                  : 'Message ${channel.isDm ? '' : '#'}${channel.resolveTitle(state.currentUserId, state.profiles)}',
              replyingTo: _replyingTo,
              editingMessage: _editingMessage,
              state: state,
              onChanged: _onComposerChanged,
              onCancelContext: () {
                setState(() {
                  _replyingTo = null;
                  _editingMessage = null;
                  _composerController.clear();
                });
              },
              onSubmit: _submit,
            ),
        ],
      ),
    );
  }

  bool _sameDay(DateTime a, DateTime b) {
    final la = a.toLocal();
    final lb = b.toLocal();
    return la.year == lb.year && la.month == lb.month && la.day == lb.day;
  }
}

class _ChatHeader extends StatelessWidget {
  const _ChatHeader({
    required this.state,
    required this.onToggleMembers,
  });

  final WorkspaceState state;
  final VoidCallback onToggleMembers;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final channel = state.activeChannel;
    final title = channel == null
        ? 'Piko'
        : channel.resolveTitle(state.currentUserId, state.profiles);
    final isConnected =
        state.connectionState == RealtimeConnectionState.connected;

    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            channel?.isDm == true ? Icons.alternate_email : Icons.tag,
            size: 18,
            color: colors.textMuted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: isConnected
                  ? colors.online.withValues(alpha: 0.14)
                  : colors.idle.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: isConnected ? colors.online : colors.idle,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  state.isDemo
                      ? 'Demo Mode'
                      : (isConnected ? 'Connected' : state.connectionState.name),
                  style: TextStyle(
                    color: isConnected ? colors.online : colors.idle,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: state.showMembers ? 'Hide members' : 'Show members',
            onPressed: onToggleMembers,
            icon: Icon(
              Icons.people_outline,
              size: 19,
              color: state.showMembers ? colors.accent : colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _DateDivider extends StatelessWidget {
  const _DateDivider({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final local = date.toLocal();
    const months = <String>[
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final label = '${months[local.month - 1]} ${local.day}, ${local.year}';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      child: Row(
        children: <Widget>[
          Expanded(child: Divider(color: colors.border, height: 1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              label,
              style: TextStyle(
                color: colors.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(child: Divider(color: colors.border, height: 1)),
        ],
      ),
    );
  }
}

class _MessageRow extends StatefulWidget {
  const _MessageRow({
    required this.message,
    required this.grouped,
    required this.isOwn,
    required this.state,
    required this.replyTarget,
    required this.reactions,
    required this.onReply,
    required this.onEdit,
    required this.onDelete,
    required this.onRetry,
    required this.onDiscard,
    required this.onToggleReaction,
  });

  final YapinMessage message;
  final bool grouped;
  final bool isOwn;
  final WorkspaceState state;
  final YapinMessage? replyTarget;
  final List<YapinReaction> reactions;
  final VoidCallback onReply;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onRetry;
  final VoidCallback onDiscard;
  final ValueChanged<String> onToggleReaction;

  @override
  State<_MessageRow> createState() => _MessageRowState();
}

class _MessageRowState extends State<_MessageRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final msg = widget.message;
    final author = widget.state.profiles[msg.authorId];
    final authorName = author?.effectiveName ?? 'Unknown';
    final avatarUrl =
        YapinMediaUrlBuilder.resolve('avatars', author?.avatarPath);
    final local = msg.createdAt.toLocal();
    final timeStr =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';

    final groupedReactions = <String, List<YapinReaction>>{};
    for (final r in widget.reactions) {
      groupedReactions.putIfAbsent(r.emoji, () => <YapinReaction>[]).add(r);
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Container(
            padding: EdgeInsets.fromLTRB(
              18,
              widget.grouped ? 2 : 9,
              18,
              2,
            ),
            color: _hovered
                ? colors.hoverBg.withValues(alpha: 0.45)
                : Colors.transparent,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (widget.replyTarget != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 48, bottom: 3),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          Icons.subdirectory_arrow_right_rounded,
                          size: 13,
                          color: colors.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          widget.state.profiles[widget.replyTarget!.authorId]
                                  ?.effectiveName ??
                              'Unknown',
                          style: TextStyle(
                            color: colors.textSecondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            widget.replyTarget!.content,
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 11.5,
                            ),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(
                      width: 36,
                      child: widget.grouped
                          ? const SizedBox.shrink()
                          : CircleAvatar(
                              radius: 17,
                              backgroundColor: colors.accentSoft,
                              backgroundImage: avatarUrl != null
                                  ? NetworkImage(avatarUrl)
                                  : null,
                              child: avatarUrl == null
                                  ? Text(
                                      author?.initials ?? '?',
                                      style: TextStyle(
                                        color: colors.accent,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    )
                                  : null,
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          if (!widget.grouped)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 2),
                              child: Row(
                                children: <Widget>[
                                  Text(
                                    authorName,
                                    style: TextStyle(
                                      color: colors.textPrimary,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (author?.badges.contains('bot') ??
                                      false) ...<Widget>[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.accent,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: const Text(
                                        'BOT',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 8.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(width: 8),
                                  Text(
                                    timeStr,
                                    style: TextStyle(
                                      color: colors.textMuted,
                                      fontSize: 11,
                                    ),
                                  ),
                                  if (msg.sendStatus ==
                                      MessageSendStatus.sending) ...<Widget>[
                                    const SizedBox(width: 8),
                                    Text(
                                      'Sending…',
                                      style: TextStyle(
                                        color: colors.textMuted,
                                        fontSize: 11,
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          SelectableText(
                            msg.content,
                            style: TextStyle(
                              color: msg.sendStatus == MessageSendStatus.sending
                                  ? colors.textMuted
                                  : colors.textPrimary,
                              fontSize: 14,
                              height: 1.42,
                            ),
                          ),
                          if (msg.isEdited)
                            Padding(
                              padding: const EdgeInsets.only(top: 1),
                              child: Text(
                                '(edited)',
                                style: TextStyle(
                                  color: colors.textMuted,
                                  fontSize: 10.5,
                                ),
                              ),
                            ),
                          if (msg.hasAttachment)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.composerBg,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: colors.border),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Icon(
                                      Icons.attach_file,
                                      size: 14,
                                      color: colors.textSecondary,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      msg.attachmentName ?? msg.attachmentPath!,
                                      style: TextStyle(
                                        color: colors.textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (msg.sendStatus == MessageSendStatus.failed)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Row(
                                children: <Widget>[
                                  Text(
                                    msg.errorMessage ?? 'Failed to send',
                                    style: TextStyle(
                                      color: colors.danger,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  TextButton(
                                    onPressed: widget.onRetry,
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: EdgeInsets.zero,
                                    ),
                                    child: const Text('Retry'),
                                  ),
                                  const SizedBox(width: 6),
                                  TextButton(
                                    onPressed: widget.onDiscard,
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: EdgeInsets.zero,
                                      foregroundColor: colors.textMuted,
                                    ),
                                    child: const Text('Discard'),
                                  ),
                                ],
                              ),
                            ),
                          if (groupedReactions.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 6, bottom: 2),
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: groupedReactions.entries.map((entry) {
                                  final mine = entry.value.any(
                                    (r) =>
                                        r.userId == widget.state.currentUserId,
                                  );
                                  return InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () =>
                                        widget.onToggleReaction(entry.key),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: mine
                                            ? colors.accentSoft
                                            : colors.composerBg,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: mine
                                              ? colors.accent
                                              : colors.border,
                                        ),
                                      ),
                                      child: Text(
                                        '${entry.key} ${entry.value.length}',
                                        style: TextStyle(
                                          color: colors.textPrimary,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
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
          if (_hovered && msg.sendStatus == MessageSendStatus.sent)
            Positioned(
              right: 18,
              top: -10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.sidebarBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (final emoji in _quickEmojis.take(3))
                      _HoverActionButton(
                        tooltip: 'React $emoji',
                        onTap: () => widget.onToggleReaction(emoji),
                        child: Text(emoji, style: const TextStyle(fontSize: 13)),
                      ),
                    _HoverActionButton(
                      tooltip: 'Reply',
                      onTap: widget.onReply,
                      child: Icon(
                        Icons.reply,
                        size: 15,
                        color: colors.textSecondary,
                      ),
                    ),
                    if (widget.isOwn) ...<Widget>[
                      _HoverActionButton(
                        tooltip: 'Edit',
                        onTap: widget.onEdit,
                        child: Icon(
                          Icons.edit_outlined,
                          size: 15,
                          color: colors.textSecondary,
                        ),
                      ),
                      _HoverActionButton(
                        tooltip: 'Delete',
                        onTap: widget.onDelete,
                        child: Icon(
                          Icons.delete_outline,
                          size: 15,
                          color: colors.danger,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _HoverActionButton extends StatelessWidget {
  const _HoverActionButton({
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: child,
        ),
      ),
    );
  }
}

class _TypingBar extends StatelessWidget {
  const _TypingBar({required this.users});

  final List<String> users;

  @override
  Widget build(BuildContext context) {
    if (users.isEmpty) {
      return const SizedBox(height: 6);
    }
    final label = users.length == 1
        ? '${users.first} is typing...'
        : '${users.join(', ')} are typing...';
    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      alignment: Alignment.centerLeft,
      child: Text(
        label,
        style: TextStyle(
          color: context.pikoColors.textMuted,
          fontSize: 11.5,
          fontStyle: FontStyle.italic,
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focusNode,
    required this.placeholder,
    required this.replyingTo,
    required this.editingMessage,
    required this.state,
    required this.onChanged,
    required this.onCancelContext,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String placeholder;
  final YapinMessage? replyingTo;
  final YapinMessage? editingMessage;
  final WorkspaceState state;
  final ValueChanged<String> onChanged;
  final VoidCallback onCancelContext;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (replyingTo != null || editingMessage != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: colors.sidebarBg,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(10)),
                border: Border(
                  top: BorderSide(color: colors.border),
                  left: BorderSide(color: colors.border),
                  right: BorderSide(color: colors.border),
                ),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    editingMessage != null ? Icons.edit : Icons.reply,
                    size: 14,
                    color: colors.accent,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      editingMessage != null
                          ? 'Editing message (Esc to cancel)'
                          : 'Replying to ${state.profiles[replyingTo!.authorId]?.effectiveName ?? 'Unknown'}',
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: onCancelContext,
                    child: Icon(
                      Icons.close,
                      size: 15,
                      color: colors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: colors.composerBg,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(
                  replyingTo != null || editingMessage != null ? 0 : 10,
                ),
                bottom: const Radius.circular(10),
              ),
              border: Border.all(color: colors.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    minLines: 1,
                    maxLines: 5,
                    onChanged: onChanged,
                    style: TextStyle(color: colors.textPrimary, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: placeholder,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 8,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: editingMessage != null ? 'Save edit' : 'Send message',
                  onPressed: onSubmit,
                  icon: Icon(
                    editingMessage != null
                        ? Icons.check_rounded
                        : Icons.send_rounded,
                    size: 19,
                    color: colors.accent,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
