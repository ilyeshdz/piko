import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/models/message.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../core/realtime/realtime_models.dart';
import '../workspace_state.dart';
import 'message_formatters.dart';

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
    required this.onSearchChanged,
    required this.onDismissUnreadBanner,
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
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onDismissUnreadBanner;
  final VoidCallback onTyping;
  final VoidCallback onDismissNotice;

  @override
  State<ChatPane> createState() => _ChatPaneState();
}

class _ChatPaneState extends State<ChatPane> {
  final _composerController = TextEditingController();
  final _searchController = TextEditingController();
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
      _searchController.clear();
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
    _searchController.dispose();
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
    final allMessages = state.activeMessages;
    final messages = state.filteredActiveMessages;
    final isLoading =
        channel != null && state.loadingChannels.contains(channel.id);
    final hasMore = channel != null &&
        (state.hasMoreByChannel[channel.id] ?? false) &&
        state.messageSearchQuery.trim().isEmpty;
    final unreadBannerCount = state.activeUnreadBannerCount;

    return ColoredBox(
      color: colors.chatBg,
      child: Column(
        children: <Widget>[
          _ChatHeader(
            state: state,
            searchController: _searchController,
            onSearchChanged: widget.onSearchChanged,
            onClearSearch: () {
              _searchController.clear();
              widget.onSearchChanged('');
            },
            onToggleMembers: widget.onToggleMembers,
          ),
          if (unreadBannerCount > 0)
            _UnreadBannerBar(
              count: unreadBannerCount,
              onMarkAsRead: widget.onDismissUnreadBanner,
            ),
          if (state.noticeMessage != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: colors.accentSoft,
                border: Border(bottom: BorderSide(color: colors.border)),
              ),
              child: Row(
                children: <Widget>[
                  Icon(Icons.info_outline, size: 15, color: colors.accent),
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
                      size: 15,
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
                    : messages.isEmpty
                        ? Center(
                            child: Text(
                              state.messageSearchQuery.trim().isNotEmpty
                                  ? 'No messages matching "${state.messageSearchQuery.trim()}".'
                                  : 'No messages here yet.',
                              style: TextStyle(
                                color: colors.textMuted,
                                fontSize: 13.5,
                              ),
                            ),
                          )
                        : ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            itemCount: messages.length + (hasMore ? 1 : 0),
                            itemBuilder: (context, index) {
                              if (hasMore && index == 0) {
                                return Center(
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: TextButton(
                                      onPressed: isLoading
                                          ? null
                                          : widget.onLoadOlder,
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
                              final isNewDivider = showDateHeader &&
                                  unreadBannerCount > 0 &&
                                  msgIndex == 0;

                              final replyTarget = message.replyToId != null
                                  ? allMessages
                                      .where((m) => m.id == message.replyToId)
                                      .firstOrNull
                                  : null;

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  if (showDateHeader)
                                    _DateDivider(
                                      date: message.createdAt,
                                      isNew: isNewDivider,
                                    ),
                                  _MessageRow(
                                    message: message,
                                    grouped: grouped,
                                    isOwn: message.authorId ==
                                        state.currentUserId,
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
                                    onToggleReaction: (emoji) => widget
                                        .onToggleReaction(message.id, emoji),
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
    required this.searchController,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onToggleMembers,
  });

  final WorkspaceState state;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final VoidCallback onToggleMembers;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final channel = state.activeChannel;
    final title = channel == null
        ? 'Piko'
        : channel.resolveTitle(state.currentUserId, state.profiles);
    final topic = channel?.topic;
    final isConnected =
        state.connectionState == RealtimeConnectionState.connected;

    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: colors.chatBg,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            channel?.isDm == true ? Icons.alternate_email : Icons.tag,
            size: 18,
            color: colors.textMuted,
          ),
          const SizedBox(width: 6),
          Text(
            title,
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          if (topic != null && topic.isNotEmpty) ...<Widget>[
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 10),
              width: 1,
              height: 16,
              color: colors.border,
            ),
            Expanded(
              child: Text(
                topic,
                style: TextStyle(
                  color: colors.textMuted,
                  fontSize: 12.5,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ),
          ] else
            const Spacer(),
          const SizedBox(width: 8),
          Tooltip(
            message: 'Notifications',
            child: Icon(
              Icons.notifications_none_rounded,
              size: 18,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(width: 10),
          Tooltip(
            message: 'Pinned messages',
            child: Icon(
              Icons.push_pin_outlined,
              size: 17,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: state.showMembers ? 'Hide members' : 'Show members',
            visualDensity: VisualDensity.compact,
            onPressed: onToggleMembers,
            icon: Icon(
              Icons.people_alt_rounded,
              size: 18,
              color: state.showMembers
                  ? colors.textPrimary
                  : colors.textSecondary,
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 158,
            height: 28,
            child: TextField(
              controller: searchController,
              onChanged: onSearchChanged,
              style: TextStyle(color: colors.textPrimary, fontSize: 12),
              decoration: InputDecoration(
                hintText: 'Search messages',
                fillColor: colors.searchBg,
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 15,
                  color: colors.textMuted,
                ),
                suffixIcon: state.messageSearchQuery.isNotEmpty
                    ? InkWell(
                        onTap: onClearSearch,
                        child: Icon(
                          Icons.close,
                          size: 14,
                          color: colors.textMuted,
                        ),
                      )
                    : null,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: state.isDemo
                ? 'Demo Mode (simulated realtime)'
                : (isConnected
                    ? 'Realtime Connected'
                    : 'Realtime: ${state.connectionState.name}'),
            child: Icon(
              Icons.sync_rounded,
              size: 17,
              color: isConnected ? colors.online : colors.idle,
            ),
          ),
        ],
      ),
    );
  }
}

class _UnreadBannerBar extends StatelessWidget {
  const _UnreadBannerBar({
    required this.count,
    required this.onMarkAsRead,
  });

  final int count;
  final VoidCallback onMarkAsRead;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      color: colors.unreadBannerBg,
      child: Row(
        children: <Widget>[
          Text(
            '$count new message${count == 1 ? '' : 's'}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          InkWell(
            onTap: onMarkAsRead,
            borderRadius: BorderRadius.circular(4),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    'Mark as read',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(width: 4),
                  Icon(Icons.check_rounded, size: 14, color: Colors.white),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DateDivider extends StatelessWidget {
  const _DateDivider({
    required this.date,
    this.isNew = false,
  });

  final DateTime date;
  final bool isNew;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final lineColor = isNew ? colors.newDividerRed : colors.border;
    final labelColor = isNew ? colors.newDividerRed : colors.textMuted;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: <Widget>[
          Expanded(child: Divider(color: lineColor, height: 1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              formatFullDateDivider(date),
              style: TextStyle(
                color: labelColor,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(child: Divider(color: lineColor, height: 1)),
          if (isNew) ...<Widget>[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: colors.newDividerRed,
                borderRadius: BorderRadius.circular(3),
              ),
              child: const Text(
                'NEW',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ],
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
    final serverId = widget.state.activeServerId;
    final role = serverId != null
        ? widget.state.primaryRoleForMember(serverId, msg.authorId)
        : null;
    final nameColor = parseHexColor(role?.color) ?? colors.textPrimary;
    final avatarTint = parseHexColor(author?.accentColor) ?? colors.accent;
    final avatarUrl =
        YapinMediaUrlBuilder.resolve('avatars', author?.avatarPath);
    final timeStr = formatMessageTimestamp(msg.createdAt);

    final groupedReactions = <String, List<YapinReaction>>{};
    for (final r in widget.reactions) {
      groupedReactions.putIfAbsent(r.emoji, () => <YapinReaction>[]).add(r);
    }

    final baseStyle = TextStyle(
      color: msg.sendStatus == MessageSendStatus.sending
          ? colors.textMuted
          : colors.textPrimary,
      fontSize: 14,
      height: 1.38,
    );
    final codeStyle = TextStyle(
      color: colors.textPrimary,
      backgroundColor: colors.codePillBg,
      fontSize: 12.5,
      fontFamily: 'monospace',
      height: 1.38,
    );
    final boldStyle = baseStyle.copyWith(fontWeight: FontWeight.w700);
    final bodySpans = parseInlineMessageSpans(
      msg.content,
      baseStyle: baseStyle,
      codeStyle: codeStyle,
      boldStyle: boldStyle,
    );

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Container(
            padding: EdgeInsets.fromLTRB(
              16,
              widget.grouped ? 2 : 9,
              16,
              2,
            ),
            color: _hovered
                ? colors.hoverBg.withValues(alpha: 0.72)
                : Colors.transparent,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (widget.replyTarget != null)
                  _ReplyPreview(
                    target: widget.replyTarget!,
                    state: widget.state,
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
                              backgroundColor:
                                  avatarTint.withValues(alpha: 0.25),
                              backgroundImage: avatarUrl != null
                                  ? NetworkImage(avatarUrl)
                                  : null,
                              child: avatarUrl == null
                                  ? Text(
                                      author?.initials ?? '?',
                                      style: TextStyle(
                                        color: avatarTint,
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
                              padding: const EdgeInsets.only(bottom: 1),
                              child: Row(
                                children: <Widget>[
                                  Text(
                                    authorName,
                                    style: TextStyle(
                                      color: nameColor,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (author?.badges.contains('bot') ??
                                      false) ...<Widget>[
                                    const SizedBox(width: 5),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.accent,
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                      child: const Text(
                                        'APP',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 8.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(width: 7),
                                  Text(
                                    timeStr,
                                    style: TextStyle(
                                      color: colors.textMuted,
                                      fontSize: 11,
                                    ),
                                  ),
                                  if (msg.sendStatus ==
                                      MessageSendStatus.sending) ...<Widget>[
                                    const SizedBox(width: 7),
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
                          SelectableText.rich(
                            TextSpan(
                              children: <InlineSpan>[
                                ...bodySpans,
                                if (msg.isEdited)
                                  TextSpan(
                                    text: ' (edited)',
                                    style: TextStyle(
                                      color: colors.textMuted,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),
                              ],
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
                                  borderRadius: BorderRadius.circular(6),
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
                              padding: const EdgeInsets.only(top: 5, bottom: 2),
                              child: Wrap(
                                spacing: 5,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: <Widget>[
                                  ...groupedReactions.entries.map((entry) {
                                    final mine = entry.value.any(
                                      (r) =>
                                          r.userId ==
                                          widget.state.currentUserId,
                                    );
                                    return InkWell(
                                      borderRadius: BorderRadius.circular(7),
                                      onTap: () =>
                                          widget.onToggleReaction(entry.key),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: mine
                                              ? colors.accentSoft
                                              : colors.composerBg,
                                          borderRadius:
                                              BorderRadius.circular(7),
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
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    );
                                  }),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(7),
                                    onTap: () => widget.onToggleReaction('👍'),
                                    child: Padding(
                                      padding: const EdgeInsets.all(3),
                                      child: Icon(
                                        Icons.add_reaction_outlined,
                                        size: 16,
                                        color: colors.textMuted,
                                      ),
                                    ),
                                  ),
                                ],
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
              right: 16,
              top: -10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.sidebarBg,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: colors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (final emoji in _quickEmojis.take(3))
                      _HoverActionButton(
                        tooltip: 'React $emoji',
                        onTap: () => widget.onToggleReaction(emoji),
                        child:
                            Text(emoji, style: const TextStyle(fontSize: 13)),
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

class _ReplyPreview extends StatelessWidget {
  const _ReplyPreview({
    required this.target,
    required this.state,
  });

  final YapinMessage target;
  final WorkspaceState state;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final profile = state.profiles[target.authorId];
    final tint = parseHexColor(profile?.accentColor) ?? colors.accent;
    final name = profile?.effectiveName ?? 'Unknown';

    return Padding(
      padding: const EdgeInsets.only(left: 17, bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          Container(
            width: 26,
            height: 11,
            margin: const EdgeInsets.only(right: 5),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: colors.textMuted.withValues(alpha: 0.55), width: 1.5),
                left: BorderSide(color: colors.textMuted.withValues(alpha: 0.55), width: 1.5),
              ),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(6),
              ),
            ),
          ),
          CircleAvatar(
            radius: 7,
            backgroundColor: tint.withValues(alpha: 0.3),
            child: Text(
              profile?.initials.substring(0, 1) ?? '?',
              style: TextStyle(
                color: tint,
                fontSize: 7.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 5),
          Text(
            '@$name',
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              target.content,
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
        borderRadius: BorderRadius.circular(5),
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
      return const SizedBox(height: 4);
    }
    final label = users.length == 1
        ? '${users.first} is typing...'
        : '${users.join(', ')} are typing...';
    return Container(
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 18),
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
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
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
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
                Padding(
                  padding: const EdgeInsets.only(bottom: 7, right: 6, left: 2),
                  child: Icon(
                    Icons.add_circle_outline_rounded,
                    size: 20,
                    color: colors.textSecondary,
                  ),
                ),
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
                        vertical: 9,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip:
                      editingMessage != null ? 'Save edit' : 'Send message',
                  visualDensity: VisualDensity.compact,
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
