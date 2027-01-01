import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/keyboard/shortcut_labels.dart';
import '../../../core/models/channel.dart';
import '../../../core/models/command.dart';
import '../../../core/models/emoji.dart';
import '../../../core/models/media_picker.dart';
import '../../../core/models/message.dart';
import '../../../core/models/profile.dart';
import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../core/platform/native_media_bridge.dart';
import '../../../core/utils/text_initials.dart';
import '../../../ui/piko_ui.dart';
import '../workspace_state.dart';
import '../../settings/settings_controller.dart';
import 'message_embeds.dart';
import 'message_formatters.dart';
import 'composer_media_picker.dart';
import 'rich_text_renderer.dart';
import 'slash_command_menu.dart';
import 'voice_message_player.dart';
import 'mention_popovers.dart';

const List<String> _quickEmojis = <String>['👍', '❤️', '🚀'];

String _quickReactionEmojiName(String value, Iterable<YapinEmoji> emojis) {
  final customMatch = RegExp(r'^<a?:([^:]+):([^>]+)>$').firstMatch(value);
  if (customMatch == null) return pikoEmojiName(value);
  final emoji = emojis
      .where((item) => item.id == customMatch.group(2))
      .firstOrNull;
  return emoji?.name ?? customMatch.group(1) ?? 'Custom emoji';
}

class ChatPane extends StatefulWidget {
  const ChatPane({
    super.key,
    required this.state,
    this.onEditChannel,
    this.keybindOverrides = const <String, int>{},
    required this.isFavorite,
    required this.compactMode,
    required this.showTypingIndicators,
    required this.sendOnEnter,
    this.quickReactionEmojis = _quickEmojis,
    required this.onSendMessage,
    required this.onEditMessage,
    required this.onDeleteMessage,
    this.onTogglePin,
    this.onSaveImage,
    required this.onRetryMessage,
    required this.onDiscardMessage,
    required this.onToggleReaction,
    required this.onLoadOlder,
    required this.onToggleFavorite,
    required this.onToggleMembers,
    required this.onSearchChanged,
    required this.onDismissUnreadBanner,
    required this.onAuthorTap,
    required this.onChannelMentionTap,
    this.onChannelMentionInfoTap,
    this.onRoleMentionTap,
    required this.onLinkTap,
    required this.onPressButton,
    this.onVotePoll,
    this.onCreatePoll,
    this.onCreateThread,
    this.onResolveServerTag,
    this.onJoinPublicServerTag,
    this.onDismissEphemeral,
    required this.onJoinInvite,
    required this.onRunCommand,
    required this.onTyping,
    required this.onDismissNotice,
    this.canManageMessages = false,
    this.searchFocusNode,
    this.mediaBridge,
    this.onSendAttachment,
    this.onSendVoiceMessage,
    this.voiceShortcutTrigger,
    this.developerMode = false,
    this.onAddGroupMembers,
    this.onEditGroup,
    this.onLeaveGroup,
    required this.onLoadStickers,
    required this.onSearchGifs,
  });

  final WorkspaceState state;
  final ValueChanged<YapinChannel>? onEditChannel;
  final Map<String, int> keybindOverrides;
  final bool isFavorite;
  final bool compactMode;
  final bool showTypingIndicators;
  final bool sendOnEnter;
  final List<String> quickReactionEmojis;
  final bool canManageMessages;
  final bool developerMode;
  final VoidCallback? onAddGroupMembers;
  final VoidCallback? onEditGroup;
  final void Function({bool block})? onLeaveGroup;
  final FocusNode? searchFocusNode;
  final NativeMediaBridge? mediaBridge;
  final Future<void> Function(
    PickedLocalFile file, {
    String caption,
    String? replyToId,
    void Function(double progress)? onProgress,
  })?
  onSendAttachment;
  final Future<void> Function(
    RecordedVoiceClip clip, {
    String? replyToId,
    void Function(double progress)? onProgress,
  })?
  onSendVoiceMessage;
  final ValueNotifier<int>? voiceShortcutTrigger;
  final Future<List<YapinSticker>> Function() onLoadStickers;
  final Future<List<YapinGif>> Function(String query) onSearchGifs;
  final Future<void> Function(String content, {String? replyToId})
  onSendMessage;
  final Future<void> Function(
    String messageId,
    String channelId,
    String content,
  )
  onEditMessage;
  final Future<void> Function(String messageId, String channelId)
  onDeleteMessage;
  final Future<void> Function(String messageId, String channelId)? onTogglePin;
  final Future<void> Function(String url, {String? suggestedName})? onSaveImage;
  final Future<void> Function(String messageId, String channelId)
  onRetryMessage;
  final void Function(String messageId, String channelId) onDiscardMessage;
  final Future<void> Function(
    String messageId,
    String emoji, {
    bool superReaction,
  })
  onToggleReaction;
  final VoidCallback onLoadOlder;
  final VoidCallback onToggleFavorite;
  final VoidCallback onToggleMembers;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onDismissUnreadBanner;
  final void Function(String userId, Offset globalPosition) onAuthorTap;
  final ValueChanged<String> onChannelMentionTap;
  final void Function(String channelId, Offset position)?
  onChannelMentionInfoTap;
  final void Function(String roleId, Offset position)? onRoleMentionTap;
  final ValueChanged<String> onLinkTap;
  final Future<void> Function(String messageId, String customId) onPressButton;
  final Future<void> Function(
    String messageId,
    String pollId,
    List<String> optionIds,
  )?
  onVotePoll;
  final Future<void> Function({
    required String channelId,
    required String question,
    required List<String> options,
    bool multi,
    int? hours,
  })?
  onCreatePoll;
  final Future<String?> Function({
    required String channelId,
    required String title,
    required String content,
    String? starterMessageId,
  })?
  onCreateThread;
  final Future<YapinServer?> Function(String serverId)? onResolveServerTag;
  final Future<void> Function(String serverId)? onJoinPublicServerTag;
  final ValueChanged<String>? onDismissEphemeral;
  final ValueChanged<String> onJoinInvite;
  final Future<void> Function({
    required String channelId,
    required String botId,
    required String commandName,
    required String args,
  })
  onRunCommand;
  final VoidCallback onTyping;
  final VoidCallback onDismissNotice;

  @override
  State<ChatPane> createState() => _ChatPaneState();
}

class _ChatPaneState extends State<ChatPane> {
  final _composerController = _ComposerTextController();
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  final GlobalKey _plusButtonKey = GlobalKey();
  final GlobalKey<ComposerMediaPickerState> _mediaPickerKey =
      GlobalKey<ComposerMediaPickerState>();
  late final FocusNode _composerFocus;

  YapinMessage? _replyingTo;
  YapinMessage? _editingMessage;
  DateTime _lastTypingSent = DateTime.fromMillisecondsSinceEpoch(0);
  bool _slashDismissed = false;
  int _slashSelectedIndex = 0;
  int _emojiSelectedIndex = 0;
  int _mentionSelectedIndex = 0;
  String _slashFilterKey = kSlashFilterAll;
  bool _showJumpToLatest = false;
  String? _highlightedMessageId;
  Timer? _highlightTimer;
  String? _pendingJumpMessageId;
  final GlobalKey _jumpTargetKey = GlobalKey();
  Map<String, YapinEmoji>? _cachedEmojiSource;
  Map<String, String> _cachedEmojiUrls = const <String, String>{};

  StreamSubscription<bool>? _dragSub;
  StreamSubscription<List<PickedLocalFile>>? _dropSub;
  StreamSubscription<VoiceRecordingTick>? _recSub;
  bool _isDragOver = false;
  List<PickedLocalFile> _stagedFiles = const <PickedLocalFile>[];
  bool _isRecordingVoice = false;
  bool _mediaPickerOpen = false;
  double _recordingSecs = 0;
  List<double> _recordingBars = const <double>[];

  List<YapinCommand> get _allSlashCommands => <YapinCommand>[
    ...builtInSlashCommands,
    ...widget.state.activeServerCommands,
  ];

  bool get _isSlashMenuVisible {
    if (_editingMessage != null || _slashDismissed) return false;
    final text = _composerController.text;
    if (!text.startsWith('/')) return false;
    return !text.contains(' ') && !text.contains('\n');
  }

  bool get _canSendInActiveChannel {
    final channel = widget.state.activeChannel;
    return channel != null && widget.state.canSendInChannel(channel);
  }

  bool get _canAttachInActiveChannel {
    final channel = widget.state.activeChannel;
    return channel != null && widget.state.canAttachFilesInChannel(channel);
  }

  bool get _canStartThreadInActiveChannel {
    final channel = widget.state.activeChannel;
    return channel != null &&
        channel.kind == 'text' &&
        channel.serverId != null &&
        widget.state.canViewChannel(channel) &&
        widget.state.canSendInChannel(channel) &&
        widget.state.hasChannelPermission(channel, 'create_threads');
  }

  /// Composer focus can be stolen by a closing popover or lost while the
  /// active channel rebuilds. Request it after the current frame so the input
  /// is attached and the initiating overlay has finished dismissing.
  void _focusComposer() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.state.activeChannel?.isTextLike != true) return;
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
      _composerFocus.requestFocus();
    });
  }

  bool get _canCreatePollInActiveChannel {
    final channel = widget.state.activeChannel;
    return channel != null && widget.state.canCreatePollInChannel(channel);
  }

  String? get _emojiQuery {
    if (_slashDismissed) return null;
    final value = _composerController.text;
    final caret = _composerController.selection.extentOffset;
    if (caret < 0 || caret > value.length) return null;
    final beforeCaret = value.substring(0, caret);
    final match = RegExp(r'(?:^|\s):([\w+-]*)$').firstMatch(beforeCaret);
    return match?.group(1);
  }

  String? get _mentionQuery {
    if (_slashDismissed) return null;
    final value = _composerController.text;
    final caret = _composerController.selection.extentOffset;
    if (caret < 0 || caret > value.length) return null;
    final match = RegExp(r'(?:^|\s)@([^\s@]*)$')
        .firstMatch(value.substring(0, caret));
    return match?.group(1);
  }

  String? get _channelQuery {
    if (_slashDismissed) return null;
    final value = _composerController.text;
    final caret = _composerController.selection.extentOffset;
    if (caret < 0 || caret > value.length) return null;
    final match = RegExp(r'(?:^|\s)#([^\s#]*)$')
        .firstMatch(value.substring(0, caret));
    return match?.group(1);
  }

  List<_MentionComposeChoice> get _mentionSuggestions {
    final serverId = widget.state.activeServerId;
    if (serverId == null) return const [];
    final choices = <_MentionComposeChoice>[];
    final mentionQuery = _mentionQuery;
    if (mentionQuery != null) {
      final normalized = mentionQuery.toLowerCase();
      for (final id
          in widget.state.membersByServer[serverId] ?? const <String>[]) {
        final profile = widget.state.profiles[id];
        if (profile == null) continue;
        final name = profile.effectiveName;
        if (name.toLowerCase().contains(normalized)) {
          choices.add(
            _MentionComposeChoice(id: id, label: name, profile: profile),
          );
        }
      }
      for (final role
          in widget.state.rolesByServer[serverId] ?? const <YapinRole>[]) {
        if (role.mentionable && role.name.toLowerCase().contains(normalized)) {
          choices.add(
            _MentionComposeChoice(id: role.id, label: role.name, isRole: true),
          );
        }
      }
    } else {
      final channelQuery = _channelQuery;
      if (channelQuery == null) return const [];
      final normalized = channelQuery.toLowerCase();
      for (final channel in widget.state.channels) {
        final name = channel.name;
        if (channel.serverId == serverId &&
            channel.isTextLike &&
            name != null &&
            name.toLowerCase().contains(normalized)) {
          choices.add(
            _MentionComposeChoice(id: channel.id, label: name, isChannel: true),
          );
        }
      }
    }
    return choices.take(8).toList();
  }

  void _pickMentionSuggestion(_MentionComposeChoice choice) {
    final value = _composerController.value;
    final caret = value.selection.extentOffset.clamp(0, value.text.length);
    final before = value.text.substring(0, caret);
    final match = RegExp(r'[@#]([^\s@#]*)$').firstMatch(before);
    if (match == null) return;
    final start = caret - match.group(0)!.length;
    final token = choice.isChannel
        ? '<#${choice.id}>'
        : choice.isRole
        ? '<@&${choice.id}>'
        : '<@${choice.id}>';
    final insertion = '$token ';
    final text = value.text.replaceRange(start, caret, insertion);
    _composerController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: start + insertion.length),
    );
    _onComposerChanged(text);
    _focusComposer();
  }

  List<_EmojiComposeChoice> get _emojiSuggestions {
    final query = _emojiQuery;
    if (query == null) return const [];
    final normalized = query.toLowerCase();
    final choices = <_EmojiComposeChoice>[
      for (final (name, value)
          in ComposerMediaPickerState.emojiAutocompleteCatalog)
        if (name.contains(normalized) || value.contains(normalized))
          _EmojiComposeChoice(name: name, value: value),
      for (final emoji in widget.state.emojisById.values)
        if (emoji.name.toLowerCase().contains(normalized))
          _EmojiComposeChoice(name: emoji.name, value: emoji.id, custom: emoji),
    ];
    return choices.take(8).toList();
  }

  void _pickEmojiSuggestion(_EmojiComposeChoice choice) {
    final value = _composerController.value;
    final caret = value.selection.extentOffset.clamp(0, value.text.length);
    final match = RegExp(r':([\w+-]*)$')
        .firstMatch(value.text.substring(0, caret));
    if (match == null) return;
    final start = caret - match.group(0)!.length;
    final insertion = choice.custom == null
        ? choice.value
        : choice.custom!.token;
    final text = value.text.replaceRange(start, caret, insertion);
    _composerController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: start + insertion.length),
    );
    _onComposerChanged(text);
    _focusComposer();
  }

  List<YapinCommand> get _filteredSlashCommands {
    if (!_isSlashMenuVisible) return const <YapinCommand>[];
    final query = _composerController.text.substring(1).toLowerCase();
    return _allSlashCommands.where((cmd) {
      if (_slashFilterKey != kSlashFilterAll &&
          cmd.groupKey != _slashFilterKey) {
        return false;
      }
      if (query.isEmpty) return true;
      return cmd.name.toLowerCase().contains(query) ||
          cmd.description.toLowerCase().contains(query) ||
          cmd.botName.toLowerCase().contains(query);
    }).toList();
  }

  void _pickSlashCommand(YapinCommand cmd) {
    final cid = widget.state.activeChannelId;
    if (cmd.isBuiltIn && cmd.options.isEmpty) {
      final resolved = resolveBuiltInSlashCommand(cmd.name, '');
      _composerController.clear();
      setState(() {
        _slashDismissed = false;
        _slashSelectedIndex = 0;
        _slashFilterKey = kSlashFilterAll;
      });
      if (resolved != null) {
        widget.onSendMessage(resolved, replyToId: _replyingTo?.id);
        setState(() => _replyingTo = null);
      }
      _focusComposer();
      return;
    }
    if (cmd.options.isNotEmpty) {
      final draft = '${cmd.prefix}${cmd.name} ';
      _composerController.value = TextEditingValue(
        text: draft,
        selection: TextSelection.collapsed(offset: draft.length),
      );
      setState(() {
        _slashDismissed = false;
        _slashSelectedIndex = 0;
      });
      _focusComposer();
      return;
    }
    if (!cmd.isBuiltIn && cid != null) {
      _composerController.clear();
      setState(() {
        _slashDismissed = false;
        _slashSelectedIndex = 0;
        _slashFilterKey = kSlashFilterAll;
      });
      widget.onRunCommand(
        channelId: cid,
        botId: cmd.botId,
        commandName: cmd.name,
        args: '',
      );
      _focusComposer();
    }
  }

  @override
  void initState() {
    super.initState();
    _composerFocus = FocusNode(onKeyEvent: _handleKeyEvent);
    HardwareKeyboard.instance.addHandler(_handleMediaShortcut);
    _scrollController.addListener(_onScroll);
    _bindMediaStreams();
    widget.voiceShortcutTrigger?.addListener(_onVoiceShortcut);
  }

  void _bindMediaStreams() {
    final bridge = widget.mediaBridge;
    if (bridge == null) return;
    _dragSub = bridge.onDragActive.listen((active) {
      if (mounted && _isDragOver != active) {
        setState(() => _isDragOver = active);
      }
    });
    _dropSub = bridge.onFilesDropped.listen((files) {
      if (!mounted || files.isEmpty) return;
      final ch = widget.state.activeChannel;
      if (ch == null ||
          !widget.state.canSendInChannel(ch) ||
          !widget.state.canAttachFilesInChannel(ch)) {
        return;
      }
      setState(() {
        _isDragOver = false;
        _stagedFiles = _mergePickedFiles(_stagedFiles, files);
        _editingMessage = null;
      });
      _focusComposer();
    });
    _recSub = bridge.onRecordingTick.listen((tick) {
      if (!mounted || !_isRecordingVoice) return;
      setState(() {
        _recordingSecs = tick.durationSecs;
        _recordingBars = tick.bars;
      });
    });
  }

  void _onVoiceShortcut() {
    if (!mounted) return;
    if (_isRecordingVoice) {
      _stopAndSendVoice();
    } else {
      _startVoiceRecording();
    }
  }

  Future<void> _pickAttachment() async {
    if (!_canSendInActiveChannel || !_canAttachInActiveChannel) return;
    final bridge = widget.mediaBridge;
    if (bridge == null) {
      _showSoon('File picker unavailable on this platform.');
      return;
    }
    final files = await bridge.pickFiles(allowMultiple: true);
    if (!mounted || files.isEmpty) return;
    setState(() {
      _stagedFiles = _mergePickedFiles(_stagedFiles, files);
      _editingMessage = null;
    });
    _focusComposer();
  }

  List<PickedLocalFile> _mergePickedFiles(
    List<PickedLocalFile> current,
    List<PickedLocalFile> added,
  ) {
    final paths = current.map((file) => file.path).toSet();
    return <PickedLocalFile>[
      ...current,
      for (final file in added)
        if (paths.add(file.path)) file,
    ];
  }

  Future<void> _startVoiceRecording() async {
    final bridge = widget.mediaBridge;
    if (bridge == null || _isRecordingVoice) return;
    final ok = await bridge.startVoiceRecording();
    if (!mounted) return;
    if (!ok) {
      _showSoon('Microphone permission denied or unavailable.');
      return;
    }
    setState(() {
      _isRecordingVoice = true;
      _recordingSecs = 0;
      _recordingBars = const <double>[];
    });
  }

  Future<void> _cancelVoiceRecording() async {
    await widget.mediaBridge?.cancelVoiceRecording();
    if (!mounted) return;
    setState(() {
      _isRecordingVoice = false;
      _recordingSecs = 0;
      _recordingBars = const <double>[];
    });
  }

  Future<void> _stopAndSendVoice() async {
    final bridge = widget.mediaBridge;
    final sender = widget.onSendVoiceMessage;
    if (bridge == null || sender == null) return;
    final clip = await bridge.stopVoiceRecording();
    if (!mounted) return;
    setState(() {
      _isRecordingVoice = false;
      _recordingSecs = 0;
      _recordingBars = const <double>[];
    });
    if (clip == null) return;
    final replying = _replyingTo;
    setState(() => _replyingTo = null);
    await sender(clip, replyToId: replying?.id);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    // The reversed message list keeps the latest message at scroll offset 0.
    final distanceFromBottom = pos.pixels - pos.minScrollExtent;
    final shouldShow = distanceFromBottom > 240;
    if (shouldShow != _showJumpToLatest && mounted) {
      setState(() => _showJumpToLatest = shouldShow);
    }
    final channel = widget.state.activeChannel;
    if (channel != null &&
        pos.maxScrollExtent > 0 &&
        pos.pixels >= pos.maxScrollExtent - 280 &&
        (widget.state.hasMoreByChannel[channel.id] ?? false) &&
        !widget.state.loadingChannels.contains(channel.id) &&
        widget.state.messageSearchQuery.trim().isEmpty) {
      widget.onLoadOlder();
    }
  }

  void _jumpToLatest() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      _scrollController.position.minScrollExtent,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _jumpToMessage(String messageId) async {
    final list = widget.state.filteredActiveMessages;
    final idx = list.indexWhere((m) => m.id == messageId);
    if (idx == -1) return;
    if (_pendingJumpMessageId != messageId) {
      setState(() => _pendingJumpMessageId = messageId);
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    var targetCtx = _jumpTargetKey.currentContext;
    if (targetCtx == null || !targetCtx.mounted) {
      if (!_scrollController.hasClients) {
        _finishJump(messageId);
        return;
      }
      final frac = list.length <= 1 ? 0.0 : idx / (list.length - 1);
      final maxExtent = _scrollController.position.maxScrollExtent;
      final targetOffset = (maxExtent * (1 - frac)).clamp(0.0, maxExtent);
      await _scrollController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
      if (!mounted) return;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      targetCtx = _jumpTargetKey.currentContext;
    }
    if (targetCtx != null && targetCtx.mounted) {
      await Scrollable.ensureVisible(
        targetCtx,
        alignment: 0.4,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
      );
    }
    if (!mounted) return;
    _finishJump(messageId);
  }

  void _finishJump(String messageId) {
    if (!mounted) return;
    if (_pendingJumpMessageId != null) {
      setState(() => _pendingJumpMessageId = null);
    }
    _highlightMessage(messageId);
  }

  void _highlightMessage(String messageId) {
    _highlightTimer?.cancel();
    setState(() => _highlightedMessageId = messageId);
    _highlightTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted && _highlightedMessageId == messageId) {
        setState(() => _highlightedMessageId = null);
      }
    });
  }

  @override
  void didUpdateWidget(covariant ChatPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.activeChannelId != widget.state.activeChannelId) {
      _replyingTo = null;
      _editingMessage = null;
      _slashDismissed = false;
      _slashSelectedIndex = 0;
      _slashFilterKey = kSlashFilterAll;
      _showJumpToLatest = false;
      _highlightedMessageId = null;
      _highlightTimer?.cancel();
      _pendingJumpMessageId = null;
      _composerController.clear();
      _searchController.clear();
      if (widget.state.activeChannel?.isTextLike == true) {
        _focusComposer();
      }
    }
    final prevLen = oldWidget.state.activeMessages.length;
    final nextLen = widget.state.activeMessages.length;
    if (nextLen > prevLen &&
        _scrollController.hasClients &&
        !_showJumpToLatest) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scrollController.hasClients) return;
        _scrollController.animateTo(
          _scrollController.position.minScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      });
    }
  }

  @override
  void dispose() {
    widget.voiceShortcutTrigger?.removeListener(_onVoiceShortcut);
    HardwareKeyboard.instance.removeHandler(_handleMediaShortcut);
    _dragSub?.cancel();
    _dropSub?.cancel();
    _recSub?.cancel();
    _highlightTimer?.cancel();
    _scrollController.removeListener(_onScroll);
    _composerController.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    _composerFocus.dispose();
    super.dispose();
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    if (event.logicalKey == LogicalKeyboardKey.backspace &&
        _deleteAtomicComposerToken(backward: true)) {
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.delete &&
        _deleteAtomicComposerToken(backward: false)) {
      return KeyEventResult.handled;
    }

    if (_isSlashMenuVisible) {
      final filtered = _filteredSlashCommands;
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        setState(() => _slashDismissed = true);
        return KeyEventResult.handled;
      }
      if (filtered.isNotEmpty) {
        if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
          setState(() {
            _slashSelectedIndex = (_slashSelectedIndex + 1) % filtered.length;
          });
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
          setState(() {
            _slashSelectedIndex =
                (_slashSelectedIndex - 1 + filtered.length) % filtered.length;
          });
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.tab) {
          final safeIdx = _slashSelectedIndex.clamp(0, filtered.length - 1);
          final selected = filtered[safeIdx];
          final draft = '${selected.prefix}${selected.name} ';
          _composerController.value = TextEditingValue(
            text: draft,
            selection: TextSelection.collapsed(offset: draft.length),
          );
          setState(() {});
          return KeyEventResult.handled;
        }
        if (widget.sendOnEnter &&
            (event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.numpadEnter) &&
            !HardwareKeyboard.instance.isShiftPressed) {
          final safeIdx = _slashSelectedIndex.clamp(0, filtered.length - 1);
          _pickSlashCommand(filtered[safeIdx]);
          return KeyEventResult.handled;
        }
      }
    }

    final emojiSuggestions = _emojiSuggestions;
    final mentionSuggestions = _mentionSuggestions;
    if (mentionSuggestions.isNotEmpty) {
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        setState(() => _slashDismissed = true);
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.arrowDown ||
          event.logicalKey == LogicalKeyboardKey.arrowUp) {
        setState(() {
          final delta = event.logicalKey == LogicalKeyboardKey.arrowDown
              ? 1
              : -1;
          _mentionSelectedIndex =
              (_mentionSelectedIndex + delta + mentionSuggestions.length) %
              mentionSuggestions.length;
        });
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.tab ||
          event.logicalKey == LogicalKeyboardKey.enter ||
          event.logicalKey == LogicalKeyboardKey.numpadEnter) {
        _pickMentionSuggestion(
          mentionSuggestions[_mentionSelectedIndex.clamp(
            0,
            mentionSuggestions.length - 1,
          )],
        );
        return KeyEventResult.handled;
      }
    }
    if (emojiSuggestions.isNotEmpty) {
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        setState(() => _slashDismissed = true);
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.arrowDown ||
          event.logicalKey == LogicalKeyboardKey.arrowUp) {
        setState(() {
          final delta = event.logicalKey == LogicalKeyboardKey.arrowDown
              ? 1
              : -1;
          _emojiSelectedIndex =
              (_emojiSelectedIndex + delta + emojiSuggestions.length) %
              emojiSuggestions.length;
        });
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.tab ||
          event.logicalKey == LogicalKeyboardKey.enter ||
          event.logicalKey == LogicalKeyboardKey.numpadEnter) {
        _pickEmojiSuggestion(
          emojiSuggestions[_emojiSelectedIndex.clamp(
            0,
            emojiSuggestions.length - 1,
          )],
        );
        return KeyEventResult.handled;
      }
    }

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
      final primary = Platform.isMacOS
          ? HardwareKeyboard.instance.isMetaPressed
          : HardwareKeyboard.instance.isControlPressed;
      if (!shift && (widget.sendOnEnter || primary)) {
        _submit();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  bool _deleteAtomicComposerToken({required bool backward}) {
    final value = _composerController.value;
    if (!value.selection.isCollapsed) return false;
    final caret = value.selection.extentOffset;
    if (caret < 0 || caret > value.text.length) return false;

    final match = backward
        ? _ComposerTextController.atomicTokenBefore.firstMatch(
            value.text.substring(0, caret),
          )
        : _ComposerTextController.atomicTokenAfter.firstMatch(
            value.text.substring(caret),
          );
    if (match == null) return false;
    final start = backward ? match.start : caret;
    final end = backward ? caret : caret + match.end;
    final nextText = value.text.replaceRange(start, end, '');
    _composerController.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: start),
      composing: TextRange.empty,
    );
    _onComposerChanged(nextText);
    return true;
  }

  bool _handleMediaShortcut(KeyEvent event) {
    if (!mounted) return false;
    if (event is! KeyDownEvent) return false;
    if (_mediaPickerOpen && event.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.of(context, rootNavigator: true).maybePop();
      return true;
    }
    if (!_mediaPickerOpen && !_composerFocus.hasFocus) return false;
    final primary = !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS
        ? HardwareKeyboard.instance.isMetaPressed
        : HardwareKeyboard.instance.isControlPressed;
    if (!primary || HardwareKeyboard.instance.isAltPressed) return false;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    LogicalKeyboardKey keyFor(String id, LogicalKeyboardKey fallback) =>
        LogicalKeyboardKey.findKeyByKeyId(
          widget.keybindOverrides[id] ?? fallback.keyId,
        ) ??
        fallback;
    final tab =
        !shift &&
            event.logicalKey == keyFor('emojiPicker', LogicalKeyboardKey.keyE)
        ? MediaPickerTab.emojis
        : !shift &&
              event.logicalKey == keyFor('gifPicker', LogicalKeyboardKey.keyG)
        ? MediaPickerTab.gifs
        : !shift &&
              event.logicalKey ==
                  keyFor('stickerPicker', LogicalKeyboardKey.keyS)
        ? MediaPickerTab.stickers
        : shift &&
              event.logicalKey ==
                  keyFor('favoritesPicker', LogicalKeyboardKey.keyF)
        ? MediaPickerTab.favorites
        : null;
    if (tab == null) return false;
    _openMediaPicker(tab);
    return true;
  }

  void _openMediaPicker(MediaPickerTab tab) {
    if (_mediaPickerOpen) {
      final picker = _mediaPickerKey.currentState;
      if (picker != null) unawaited(picker.selectTab(tab));
      return;
    }
    setState(() => _mediaPickerOpen = true);
    showPikoPopover<void>(
      context: context,
      barrierLabel: 'Dismiss media picker',
      transitionDuration: const Duration(milliseconds: 100),
      builder: (dialogContext) {
        final size = MediaQuery.sizeOf(dialogContext);
        final width = math.min(560.0, math.max(320.0, size.width - 32));
        final height = math.min(500.0, math.max(300.0, size.height - 96));
        return Stack(
          children: <Widget>[
            Positioned(
              right: 16,
              bottom: 80,
              child: SizedBox(
                width: width,
                height: height,
                child: ComposerMediaPicker(
                  key: _mediaPickerKey,
                  userId: widget.state.currentUserId,
                  initialTab: tab,
                  emojis: widget.state.emojisById,
                  servers: widget.state.servers,
                  onLoadStickers: widget.onLoadStickers,
                  onSearchGifs: widget.onSearchGifs,
                  onInsertText: _insertPickerText,
                  onSendMedia: _sendPickerMedia,
                  onClose: () => Navigator.of(dialogContext).pop(),
                ),
              ),
            ),
          ],
        );
      },
    ).whenComplete(() {
      if (mounted) setState(() => _mediaPickerOpen = false);
    });
  }

  void _insertPickerText(String value) {
    if (!_canSendInActiveChannel) return;
    final current = _composerController.value;
    final selection = current.selection.isValid
        ? current.selection
        : TextSelection.collapsed(offset: current.text.length);
    final start = selection.start.clamp(0, current.text.length);
    final end = selection.end.clamp(start, current.text.length);
    final text = current.text.replaceRange(start, end, value);
    _composerController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: start + value.length),
    );
    _onComposerChanged(text);
    _focusComposer();
  }

  void _sendPickerMedia(String content) {
    if (!_canSendInActiveChannel) return;
    widget.onSendMessage(content, replyToId: _replyingTo?.id);
    _composerController.clear();
    setState(() => _replyingTo = null);
  }

  Future<void> _renameStagedAttachment(int index) async {
    if (index < 0 || index >= _stagedFiles.length) return;
    final file = _stagedFiles[index];
    final name = await showPikoDialog<String>(
      context: context,
      barrierLabel: 'Edit attachment name',
      builder: (_) => _AttachmentNameDialog(name: file.name),
    );
    if (!mounted || name == null) return;
    final trimmedName = name.trim();
    if (trimmedName.isEmpty || index >= _stagedFiles.length) return;
    setState(() {
      final updated = List<PickedLocalFile>.from(_stagedFiles);
      final current = updated[index];
      updated[index] = PickedLocalFile(
        path: current.path,
        name: trimmedName,
        size: current.size,
        mime: current.mime,
      );
      _stagedFiles = updated;
    });
  }

  void _submit() {
    if (!_canSendInActiveChannel) return;
    final staged = _stagedFiles;
    final text = _composerController.text.trim();
    if (staged.isNotEmpty && widget.onSendAttachment != null) {
      if (!_canAttachInActiveChannel) return;
      final replying = _replyingTo;
      _composerController.clear();
      setState(() {
        _stagedFiles = const <PickedLocalFile>[];
        _replyingTo = null;
      });
      unawaited(
        _sendStagedFiles(staged, caption: text, replyToId: replying?.id),
      );
      _focusComposer();
      return;
    }
    if (text.isEmpty) return;

    final editing = _editingMessage;
    final replying = _replyingTo;
    _composerController.clear();
    setState(() {
      _editingMessage = null;
      _replyingTo = null;
      _slashDismissed = false;
      _slashSelectedIndex = 0;
      _slashFilterKey = kSlashFilterAll;
    });

    if (editing != null) {
      widget.onEditMessage(editing.id, editing.channelId, text);
    } else if (text.startsWith('/')) {
      final withoutSlash = text.substring(1);
      final match = RegExp(r'^(\S+)(?:\s+([\s\S]*))?$')
          .firstMatch(withoutSlash);
      final cmdName = match?.group(1) ?? '';
      final cmdArgs = (match?.group(2) ?? '').trim();
      final builtIn = resolveBuiltInSlashCommand(cmdName, cmdArgs);
      if (builtIn != null) {
        widget.onSendMessage(builtIn, replyToId: replying?.id);
      } else {
        final serverCmd = widget.state.activeServerCommands
            .where((c) => c.name.toLowerCase() == cmdName.toLowerCase())
            .firstOrNull;
        final cid = widget.state.activeChannelId;
        if (serverCmd != null && !serverCmd.isBuiltIn && cid != null) {
          widget.onRunCommand(
            channelId: cid,
            botId: serverCmd.botId,
            commandName: serverCmd.name,
            args: cmdArgs,
          );
        } else {
          widget.onSendMessage(text, replyToId: replying?.id);
        }
      }
    } else {
      widget.onSendMessage(text, replyToId: replying?.id);
    }
    _focusComposer();
  }

  Future<void> _sendStagedFiles(
    List<PickedLocalFile> files, {
    required String caption,
    String? replyToId,
  }) async {
    final sendAttachment = widget.onSendAttachment;
    if (sendAttachment == null) return;
    for (var index = 0; index < files.length; index++) {
      await sendAttachment(
        files[index],
        caption: index == 0 ? caption : '',
        replyToId: index == 0 ? replyToId : null,
      );
      if (!mounted) return;
    }
  }

  void _openReactionPicker(
    BuildContext context,
    String messageId,
    Rect globalAnchorRect,
  ) {
    var superReaction = false;
    showPikoPopover<void>(
      context: context,
      barrierLabel: 'Dismiss reaction picker',
      transitionDuration: PikoMotion.fast,
      builder: (dialogContext) {
        return LayoutBuilder(
          builder: (layoutContext, constraints) {
            final viewport = constraints.biggest;
            final anchor = pikoPopoverLocalRect(
              dialogContext,
              globalAnchorRect,
            );
            final rect = pikoPopoverRect(
              anchor: anchor,
              viewport: viewport,
              desired: const Size(430, 470),
              margin: 12,
              gap: 8,
            );
            return Stack(
              children: <Widget>[
                Positioned(
                  left: rect.left,
                  top: rect.top,
                  child: SizedBox(
                    width: rect.width,
                    height: rect.height,
                    child: StatefulBuilder(
                      builder: (context, setPickerState) => ComposerMediaPicker(
                        userId: widget.state.currentUserId,
                        initialTab: MediaPickerTab.emojis,
                        emojisOnly: true,
                        emojis: widget.state.emojisById,
                        servers: widget.state.servers,
                        superReaction: superReaction,
                        showSuperReactionToggle: true,
                        onSuperReactionChanged: (value) =>
                            setPickerState(() => superReaction = value),
                        onLoadStickers: widget.onLoadStickers,
                        onSearchGifs: widget.onSearchGifs,
                        onInsertText: (emoji) => widget.onToggleReaction(
                          messageId,
                          emoji,
                          superReaction: superReaction,
                        ),
                        onSendMedia: (_) {},
                        onOpenExternalLink: widget.onLinkTap,
                        onClose: () => Navigator.of(dialogContext).pop(),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _onComposerChanged(String value) {
    setState(() {
      _slashDismissed = false;
      _slashSelectedIndex = 0;
      _emojiSelectedIndex = 0;
      if (!value.startsWith('/')) {
        _slashFilterKey = kSlashFilterAll;
      }
    });
    if (value.isEmpty) return;
    final now = DateTime.now();
    if (now.difference(_lastTypingSent) > const Duration(seconds: 4)) {
      _lastTypingSent = now;
      widget.onTyping();
    }
  }

  void _openComposerPlusMenu() {
    final box = _plusButtonKey.currentContext?.findRenderObject() as RenderBox?;
    final origin = box != null
        ? box.localToGlobal(Offset.zero)
        : const Offset(320, 620);

    showPikoPopoverMenu(
      context: context,
      position: Offset(origin.dx, origin.dy - 8),
      anchorBottom: true,
      width: 240,
      entries: <PikoMenuEntry>[
        if (_canAttachInActiveChannel)
          PikoMenuEntry(
            label: 'Upload files',
            icon: LucideIcons.paperclip,
            onTap: _pickAttachment,
          ),
        if (_canStartThreadInActiveChannel && widget.onCreateThread != null)
          PikoMenuEntry(
            label: 'Create thread',
            icon: LucideIcons.messagesSquare,
            onTap: _openCreateThreadDialog,
          ),
        if (_canCreatePollInActiveChannel && widget.onCreatePoll != null)
          PikoMenuEntry(
            label: 'Create poll',
            icon: LucideIcons.chartNoAxesColumnIncreasing,
            onTap: _openCreatePollDialog,
          ),
        PikoMenuEntry(
          label: 'Send voice message',
          icon: LucideIcons.mic,
          shortcuts: <String>[
            PikoShortcutLabels.primary,
            PikoShortcutLabels.alternate,
            'V',
          ],
          onTap: _startVoiceRecording,
        ),
      ],
    );
  }

  Future<void> _openCreateThreadDialog([YapinMessage? starter]) async {
    final channel = widget.state.activeChannel;
    final onCreate = widget.onCreateThread;
    if (channel == null ||
        onCreate == null ||
        !_canStartThreadInActiveChannel) {
      return;
    }

    var title = '';
    var content = '';
    var submitting = false;
    await showPikoDialog<void>(
      context: context,
      barrierLabel: 'Create thread',
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => PikoDialog(
          title: 'Create thread',
          subtitle: 'Start a discussion in #${channel.name ?? 'channel'}.',
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              PikoInput(
                label: 'Thread title',
                hintText: 'What do you want to discuss?',
                maxLength: 100,
                onChanged: (value) => setDialogState(() => title = value),
              ),
              const SizedBox(height: 12),
              PikoInput(
                label: 'Message',
                hintText: 'Add a message to start the thread',
                onChanged: (value) => content = value,
                minLines: 4,
                maxLines: 8,
              ),
            ],
          ),
          actions: <Widget>[
            PikoButton(
              label: 'Cancel',
              variant: PikoButtonVariant.secondary,
              onPressed: submitting
                  ? null
                  : () => Navigator.of(dialogContext).pop(),
            ),
            PikoButton(
              label: 'Create thread',
              loading: submitting,
              onPressed: title.trim().isEmpty || submitting
                  ? null
                  : () async {
                      setDialogState(() => submitting = true);
                      final error = await onCreate(
                        channelId: channel.id,
                        title: title.trim(),
                        content: content.trim(),
                        starterMessageId: starter?.id,
                      );
                      if (!dialogContext.mounted ||
                          ModalRoute.of(dialogContext)?.isCurrent != true) {
                        return;
                      }
                      if (error == null) {
                        Navigator.of(dialogContext).pop();
                      } else {
                        setDialogState(() => submitting = false);
                        showPikoToast(
                          context: dialogContext,
                          message: error,
                          variant: PikoToastVariant.danger,
                        );
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCreatePollDialog() async {
    final channel = widget.state.activeChannel;
    final onCreate = widget.onCreatePoll;
    if (channel == null || onCreate == null || !_canCreatePollInActiveChannel) {
      return;
    }
    await showPikoDialog<void>(
      context: context,
      barrierLabel: 'Create a poll',
      builder: (context) => _CreatePollDialog(
        onSubmit: (question, options, multi) => onCreate(
          channelId: channel.id,
          question: question,
          options: options,
          multi: multi,
        ),
      ),
    );
  }

  Future<void> _openServerTagPopover(
    String serverId,
    String label,
    Offset anchor,
  ) async {
    final resolve = widget.onResolveServerTag;
    final join = widget.onJoinPublicServerTag;
    if (resolve == null) return;
    final server = await resolve(serverId);
    if (!mounted) return;
    final isJoined = widget.state.servers.any((item) => item.id == serverId);
    final onlineCount =
        (widget.state.membersByServer[serverId] ?? const <String>[]).where((
          userId,
        ) {
          final status = widget.state.presenceByUser[userId];
          return status == 'online' || status == 'idle' || status == 'dnd';
        }).length;
    await showServerInfoPopover(
      context: context,
      server: server,
      fallbackTag: label,
      anchor: anchor,
      isJoined: isJoined,
      onlineCount: onlineCount,
      onOpenServer: isJoined && join != null ? () => join(serverId) : null,
      onJoinServer: server?.discoverable == true && join != null
          ? () => join(serverId)
          : null,
    );
  }

  void _openPinsPopover(Offset position) {
    final pins = widget.state.pinnedActiveMessages;
    final colors = context.pikoColors;
    showPikoPopover<void>(
      context: context,
      barrierLabel: 'Dismiss pins',
      builder: (dialogContext) {
        final localPosition = pikoPopoverLocalPosition(dialogContext, position);
        final size = MediaQuery.of(dialogContext).size;
        final maxLeft = math.max(16.0, size.width - 340.0);
        return Stack(
          children: <Widget>[
            Positioned(
              left: (localPosition.dx - 320).clamp(16.0, maxLeft),
              top: 82,
              child: PikoPopoverSurface(
                width: 320,
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Pinned Messages (${pins.length})',
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (pins.isEmpty)
                      Text(
                        'No pinned messages in this channel.',
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: 12.5,
                        ),
                      )
                    else
                      for (final pin in pins.take(5))
                        Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: colors.chatBg,
                            borderRadius: BorderRadius.circular(PikoRadii.sm),
                            border: Border.all(color: colors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                widget
                                        .state
                                        .profiles[pin.authorId]
                                        ?.effectiveName ??
                                    'Unknown',
                                style: TextStyle(
                                  color: colors.textPrimary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                pin.content,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: colors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _showSoon(String message) {
    showPikoToast(
      context: context,
      message: message,
      duration: const Duration(seconds: 2),
    );
  }

  void _startReply(YapinMessage message) {
    setState(() {
      _editingMessage = null;
      _replyingTo = message;
      _composerController.clear();
    });
    _focusComposer();
  }

  void _startEdit(YapinMessage message) {
    setState(() {
      _replyingTo = null;
      _editingMessage = message;
      _composerController.text = message.content;
      _composerController.selection = TextSelection.collapsed(
        offset: message.content.length,
      );
      _slashDismissed = false;
      _mentionSelectedIndex = 0;
      _emojiSelectedIndex = 0;
    });
    _focusComposer();
  }

  static final RegExp _typedMentionTokens = RegExp(
    r'<@!?([0-9a-fA-F-]{36})>|<#([0-9a-fA-F-]{36})>|<@&([0-9a-fA-F-]{36})>',
  );

  Record? _threadCacheInputs;
  List<YapinChannel> _standaloneThreads = const [];
  Record? _historyInputs;
  List<(YapinMessage?, YapinChannel?)> _history = const [];
  Map<String, List<YapinChannel>> _threadsByStarter = const {};
  Set<String> _threadedMessageIds = const {};
  Map<String, YapinMessage> _replyTargets = const {};

  static DateTime entryTime((YapinMessage?, YapinChannel?) entry) =>
      entry.$1?.createdAt ?? entry.$2!.threadCreatedAt!;

  void _updateHistory(WorkspaceState state, YapinChannel? channel) {
    final searchEmpty = state.messageSearchQuery.trim().isEmpty;
    final threadInputs = (
      channel?.id,
      channel?.kind,
      state.visibilityInputs,
      state.participatedThreadIds,
      searchEmpty,
    );
    if (_threadCacheInputs != threadInputs) {
      final threadsByStarter = <String, List<YapinChannel>>{};
      final threadedMessageIds = <String>{};
      final standaloneThreads = <YapinChannel>[];
      if (channel?.kind == 'text') {
        for (final thread in state.channels) {
          if (!thread.isThread || thread.parentId != channel!.id) continue;
          final starter = thread.starterMessageId;
          if (starter != null && starter.isNotEmpty) {
            threadedMessageIds.add(starter);
          }
          if (!state.shouldShowThread(thread)) continue;
          if (starter != null && starter.isNotEmpty) {
            threadsByStarter.putIfAbsent(starter, () => []).add(thread);
          } else if (thread.threadCreatedAt != null && searchEmpty) {
            standaloneThreads.add(thread);
          }
        }
      }
      _threadCacheInputs = threadInputs;
      _threadsByStarter = threadsByStarter;
      _threadedMessageIds = threadedMessageIds;
      _standaloneThreads = standaloneThreads;
    }

    final inputs = (
      channel?.id,
      state.activeMessages,
      state.messageSearchQuery,
      searchEmpty ? null : state.profiles,
      _threadCacheInputs,
    );
    if (_historyInputs == inputs) return;

    final messages = state.filteredActiveMessages;
    final standaloneThreads = _standaloneThreads;
    final history = <(YapinMessage?, YapinChannel?)>[
      for (final message in messages) (message, null),
      for (final thread in standaloneThreads) (null, thread),
    ];
    if (standaloneThreads.isNotEmpty) {
      history.sort((a, b) {
        final time = entryTime(a).compareTo(entryTime(b));
        return time != 0
            ? time
            : (a.$1?.id ?? a.$2!.id).compareTo(b.$1?.id ?? b.$2!.id);
      });
    }

    final neededReplyIds = <String>{
      for (final row in state.activeMessages)
        if (row.replyToId != null) row.replyToId!,
    };
    _historyInputs = inputs;
    _history = history;
    _replyTargets = neededReplyIds.isEmpty
        ? const {}
        : {
            for (final row in state.activeMessages)
              if (neededReplyIds.contains(row.id)) row.id: row,
          };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final state = widget.state;
    final channel = state.activeChannel;
    if (!identical(_cachedEmojiSource, state.emojisById)) {
      _cachedEmojiSource = state.emojisById;
      _cachedEmojiUrls = <String, String>{
        for (final emoji in state.emojisById.values)
          emoji.id: ?YapinMediaUrlBuilder.resolve('emojis', emoji.path),
      };
    }
    _composerController.emojiUrls = _cachedEmojiUrls;
    final mentionLabels = <String, String>{};
    final composerText = _composerController.text;
    if (composerText.contains('<')) {
      for (final match in _typedMentionTokens.allMatches(composerText)) {
        final raw = match.group(0)!;
        if (match.group(1) case final userId?) {
          final profile = state.profiles[userId];
          if (profile != null) mentionLabels[raw] = '@${profile.effectiveName}';
        } else if (match.group(2) case final channelId?) {
          final channel = state.channels
              .where((candidate) => candidate.id == channelId)
              .firstOrNull;
          if (channel?.name case final name?) mentionLabels[raw] = '#$name';
        } else if (match.group(3) case final roleId?) {
          final role = state.rolesByServer[state.activeServerId]
              ?.where((candidate) => candidate.id == roleId)
              .firstOrNull;
          if (role != null) mentionLabels[raw] = '@${role.name}';
        }
      }
    }
    _composerController.mentionLabels = mentionLabels;
    _updateHistory(state, channel);
    final history = _history;
    final threadsByStarter = _threadsByStarter;
    final threadedMessageIds = _threadedMessageIds;
    final replyTargets = _replyTargets;
    final isLoading =
        channel != null && state.loadingChannels.contains(channel.id);
    final hasMore =
        channel != null &&
        (state.hasMoreByChannel[channel.id] ?? false) &&
        state.messageSearchQuery.trim().isEmpty;
    final unreadBannerCount = state.activeUnreadBannerCount;

    return ColoredBox(
      color: colors.chatBg,
      child: Stack(
        children: <Widget>[
          Column(
            children: <Widget>[
              _ChatHeader(
                state: state,
                onSelectParent: widget.onChannelMentionTap,
                isFavorite: widget.isFavorite,
                searchController: _searchController,
                searchFocusNode: widget.searchFocusNode,
                onSearchChanged: widget.onSearchChanged,
                onClearSearch: () {
                  _searchController.clear();
                  widget.onSearchChanged('');
                },
                onToggleFavorite: widget.onToggleFavorite,
                onOpenPins: _openPinsPopover,
                onToggleMembers: widget.onToggleMembers,
                onAddGroupMembers: widget.onAddGroupMembers,
                onEditGroup: widget.onEditGroup,
                onLeaveGroup: widget.onLeaveGroup,
              ),
              if (unreadBannerCount > 0)
                _UnreadBannerBar(
                  count: unreadBannerCount,
                  onMarkAsRead: widget.onDismissUnreadBanner,
                ),
              if (state.noticeMessage != null)
                PikoBanner(
                  message: state.noticeMessage!,
                  fullBleed: true,
                  onDismiss: widget.onDismissNotice,
                ),
              Expanded(
                child: channel == null
                    ? Center(
                        child: Text(
                          'Select a channel to start chatting.',
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 14,
                          ),
                        ),
                      )
                    : isLoading && history.isEmpty
                    ? const Center(child: PikoSpinner(size: 28))
                    : history.isEmpty
                    ? state.messageSearchQuery.trim().isNotEmpty
                          ? Center(
                              child: Text(
                                'No messages matching "${state.messageSearchQuery.trim()}".',
                                style: TextStyle(
                                  color: colors.textMuted,
                                  fontSize: 13.5,
                                ),
                              ),
                            )
                          : () {
                              final dmPartnerId =
                                  channel.isDm && channel.kind != 'group'
                                  ? channel.memberIds
                                        .where(
                                          (id) => id != state.currentUserId,
                                        )
                                        .firstOrNull
                                  : null;
                              final dmPartner = dmPartnerId != null
                                  ? state.profiles[dmPartnerId]
                                  : null;
                              return _EmptyChannelWelcome(
                                channelName: channel.resolveTitle(
                                  state.currentUserId,
                                  state.profiles,
                                ),
                                isDm: channel.isDm,
                                topic: channel.topic,
                                onEditChannel: widget.onEditChannel == null
                                    ? null
                                    : () => widget.onEditChannel!(channel),
                                dmPartner: dmPartner,
                                dmPresence: dmPartnerId != null
                                    ? (state.presenceByUser[dmPartnerId] ??
                                          'off')
                                    : null,
                              );
                            }()
                    : SelectionArea(
                        child: Stack(
                          children: <Widget>[
                            Consumer(
                              builder: (context, ref, _) {
                                final (
                                  chatFontSize,
                                  messageGroupSpacing,
                                  showMessageEmbeds,
                                ) = ref.watch(
                                  settingsControllerProvider.select(
                                    (s) => (
                                      s.chatFontSize,
                                      s.messageGroupSpacing,
                                      s.showMessageEmbeds,
                                    ),
                                  ),
                                );
                                final textScaler = TextScaler.linear(
                                  MediaQuery.textScalerOf(context).scale(14) /
                                      14 *
                                      chatFontSize /
                                      14,
                                );
                                return MediaQuery(
                                  data: MediaQuery.of(
                                    context,
                                  ).copyWith(textScaler: textScaler),
                                  child: ListView.builder(
                                    controller: _scrollController,
                                    addAutomaticKeepAlives: false,
                                    scrollCacheExtent:
                                        const ScrollCacheExtent.pixels(400),
                                    reverse: true,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                    ),
                              itemCount: history.length + (hasMore ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (hasMore && index == history.length) {
                                  return Center(
                                    child: Padding(
                                      padding: const EdgeInsets.only(top: 10),
                                      child: PikoButton(
                                        label: isLoading
                                            ? 'Loading older messages…'
                                            : 'Load older messages',
                                        variant: PikoButtonVariant.ghost,
                                        size: PikoButtonSize.sm,
                                        onPressed: isLoading
                                            ? null
                                            : widget.onLoadOlder,
                                      ),
                                    ),
                                  );
                                }

                                final msgIndex = history.length - 1 - index;
                                final entry = history[msgIndex];
                                final previous = msgIndex > 0
                                    ? history[msgIndex - 1]
                                    : null;
                                final showDateHeader =
                                    previous == null ||
                                    !_sameDay(
                                      entryTime(previous),
                                      entryTime(entry),
                                    );
                                if (entry.$2 case final thread?) {
                                  return Column(
                                    key: ValueKey(
                                      'history-thread-${thread.id}',
                                    ),
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (showDateHeader)
                                        _DateDivider(
                                          date: entryTime(entry),
                                          isNew: false,
                                        ),
                                      _HistoryThreadEntry(
                                        thread: thread,
                                        standalone: true,
                                        onOpen: () => widget
                                            .onChannelMentionTap(thread.id),
                                      ),
                                    ],
                                  );
                                }
                                final message = entry.$1!;
                                final prev = previous?.$1;
                                final grouped =
                                    !showDateHeader &&
                                    prev != null &&
                                    prev.authorId == message.authorId &&
                                    message.replyToId == null &&
                                    message.createdAt
                                            .difference(prev.createdAt)
                                            .inMinutes <
                                        5;
                                final isNewDivider =
                                    showDateHeader &&
                                    unreadBannerCount > 0 &&
                                    msgIndex == 0;

                                final replyTarget =
                                    replyTargets[message.replyToId];
                                final isJumpTarget =
                                    message.id == _pendingJumpMessageId;

                                return KeyedSubtree(
                                  key: isJumpTarget
                                      ? _jumpTargetKey
                                      : ValueKey<String>(message.id),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: <Widget>[
                                      if (showDateHeader)
                                        _DateDivider(
                                          date: message.createdAt,
                                          isNew: isNewDivider,
                                        ),
                                      _MessageRow(
                                        message: message,
                                        isEditing:
                                            _editingMessage?.id == message.id,
                                        editController: _composerController,
                                        editFocusNode: _composerFocus,
                                        editMentionSuggestions:
                                            _editingMessage?.id == message.id
                                            ? _mentionSuggestions
                                            : const <_MentionComposeChoice>[],
                                        editMentionSelectedIndex:
                                            _mentionSelectedIndex,
                                        editEmojiSuggestions:
                                            _editingMessage?.id == message.id
                                            ? _emojiSuggestions
                                            : const <_EmojiComposeChoice>[],
                                        editEmojiSelectedIndex:
                                            _emojiSelectedIndex,
                                        onPickEditMention:
                                            _pickMentionSuggestion,
                                        onPickEditEmoji: _pickEmojiSuggestion,
                                        onEditChanged: _onComposerChanged,
                                        onSubmitEdit: _submit,
                                        onCancelEdit: () {
                                          setState(() {
                                            _editingMessage = null;
                                            _composerController.clear();
                                          });
                                        },
                                        grouped: grouped,
                                        compact: widget.compactMode,
                                        groupSpacing: messageGroupSpacing
                                            .toDouble(),
                                        showMessageEmbeds: showMessageEmbeds,
                                            quickReactionEmojis:
                                                widget.quickReactionEmojis,
                                            isOwn:
                                                message.authorId ==
                                                state.currentUserId,
                                            isHighlighted:
                                                _highlightedMessageId ==
                                                message.id,
                                            canManageMessages:
                                                widget.canManageMessages,
                                            canReact:
                                                state.activeChannel != null &&
                                                state.canReactInChannel(
                                                  state.activeChannel!,
                                                ),
                                            state: state,
                                            replyTarget: replyTarget,
                                            reactions:
                                                state.reactionsByMessage[message
                                                    .id] ??
                                                const <YapinReaction>[],
                                            onAuthorTap: (pos) =>
                                                widget.onAuthorTap(
                                                  message.authorId,
                                                  pos,
                                                ),
                                            onUserMentionTap:
                                                widget.onAuthorTap,
                                            onChannelMentionTap:
                                                widget.onChannelMentionTap,
                                            onChannelMentionInfoTap:
                                                widget.onChannelMentionInfoTap,
                                            onRoleMentionTap:
                                                widget.onRoleMentionTap,
                                            onOpenServerTag:
                                                widget.onResolveServerTag ==
                                                    null
                                                ? null
                                                : (serverId, tag, anchor) =>
                                                      _openServerTagPopover(
                                                        serverId,
                                                        tag,
                                                        anchor,
                                                      ),
                                            onLinkTap: widget.onLinkTap,
                                            onSaveImage: widget.onSaveImage,
                                            mediaBridge: widget.mediaBridge,
                                            onPressButton: widget.onPressButton,
                                            onVotePoll: widget.onVotePoll,
                                            onDismissEphemeral:
                                                widget.onDismissEphemeral,
                                            onJoinInvite: widget.onJoinInvite,
                                            onReplyPreviewTap:
                                                replyTarget == null
                                                ? null
                                                : () => _jumpToMessage(
                                                    replyTarget.id,
                                                  ),
                                            onReply: () => _startReply(message),
                                            onCreateThread:
                                                widget.onCreateThread != null &&
                                                    _canStartThreadInActiveChannel &&
                                                    !threadedMessageIds
                                                        .contains(message.id)
                                                ? () => _openCreateThreadDialog(
                                                    message,
                                                  )
                                                : null,
                                            onEdit: () => _startEdit(message),
                                            onTogglePin:
                                                widget.onTogglePin == null
                                                ? null
                                                : () => widget.onTogglePin!(
                                                    message.id,
                                                    message.channelId,
                                                  ),
                                            onDelete: () =>
                                                widget.onDeleteMessage(
                                                  message.id,
                                                  message.channelId,
                                                ),
                                            onRetry: () =>
                                                widget.onRetryMessage(
                                                  message.id,
                                                  message.channelId,
                                                ),
                                            onDiscard: () =>
                                                widget.onDiscardMessage(
                                                  message.id,
                                                  message.channelId,
                                                ),
                                            onToggleReaction: (emoji) =>
                                                widget.onToggleReaction(
                                                  message.id,
                                                  emoji,
                                                ),
                                            onOpenReactionPicker: (pos) =>
                                                _openReactionPicker(
                                                  context,
                                                  message.id,
                                                  pos,
                                                ),
                                            developerMode: widget.developerMode,
                                      ),
                                      for (final thread
                                          in threadsByStarter[message.id] ??
                                              const <YapinChannel>[])
                                        _HistoryThreadEntry(
                                          thread: thread,
                                          onOpen: () => widget
                                              .onChannelMentionTap(thread.id),
                                        ),
                                    ],
                                  ),
                                );
                              },
                                  ),
                                );
                              },
                            ),
                            if (_showJumpToLatest)
                              Positioned(
                                right: 18,
                                bottom: 12,
                                child: _JumpToLatestPill(onTap: _jumpToLatest),
                              ),
                          ],
                        ),
                      ),
              ),
              _TypingBar(
                users: widget.showTypingIndicators
                    ? state.activeTypingUsers
                    : const <String>[],
              ),
              if (channel != null && channel.isTextLike)
                RepaintBoundary(
                  child: _Composer(
                  plusButtonKey: _plusButtonKey,
                  controller: _composerController,
                  focusNode: _composerFocus,
                  placeholder:
                      'Message ${channel.isDm ? '' : '#'}${channel.resolveTitle(state.currentUserId, state.profiles)}',
                  replyingTo: _replyingTo,
                  editingMessage: _editingMessage,
                  state: state,
                  canSend: _canSendInActiveChannel,
                  sendRestrictionReason: widget.state
                      .channelSendRestrictionReason(channel),
                  slashMenu: _isSlashMenuVisible
                      ? SlashCommandMenu(
                          allCommands: _allSlashCommands,
                          filteredCommands: _filteredSlashCommands,
                          selectedFilterKey: _slashFilterKey,
                          selectedIndex: _filteredSlashCommands.isEmpty
                              ? 0
                              : _slashSelectedIndex.clamp(
                                  0,
                                  _filteredSlashCommands.length - 1,
                                ),
                          onSelectFilter: (key) => setState(() {
                            _slashFilterKey = key;
                            _slashSelectedIndex = 0;
                          }),
                          onHoverIndex: (idx) =>
                              setState(() => _slashSelectedIndex = idx),
                          onPickCommand: _pickSlashCommand,
                        )
                      : null,
                  emojiSuggestions: _editingMessage == null
                      ? _emojiSuggestions
                      : const <_EmojiComposeChoice>[],
                  mentionSuggestions: _editingMessage == null
                      ? _mentionSuggestions
                      : const <_MentionComposeChoice>[],
                  mentionSelectedIndex: _mentionSelectedIndex,
                  onPickMentionSuggestion: _pickMentionSuggestion,
                  emojiSelectedIndex: _emojiSelectedIndex,
                  onPickEmojiSuggestion: _pickEmojiSuggestion,
                  onOpenPlusMenu: _openComposerPlusMenu,
                  onChanged: _onComposerChanged,
                  onCancelContext: () {
                    setState(() {
                      _replyingTo = null;
                      _editingMessage = null;
                      _composerController.clear();
                    });
                  },
                  onSubmit: _submit,
                  stagedFiles: _stagedFiles,
                  onRemoveStagedFile: (index) => setState(() {
                    _stagedFiles = List<PickedLocalFile>.from(_stagedFiles)
                      ..removeAt(index);
                  }),
                  onRenameStagedFile: _renameStagedAttachment,
                  isRecordingVoice: _isRecordingVoice,
                  recordingSecs: _recordingSecs,
                  recordingBars: _recordingBars,
                  onStartVoice: widget.mediaBridge != null
                      ? _startVoiceRecording
                      : null,
                  onCancelVoice: _cancelVoiceRecording,
                  onSendVoice: _stopAndSendVoice,
                  onOpenMediaPicker: _openMediaPicker,
                  ),
                ),
            ],
          ),
          if (_isDragOver && channel != null && channel.isTextLike)
            Positioned.fill(
              child: IgnorePointer(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                  child: Container(
                    color: colors.chatBg.withValues(alpha: 0.72),
                    alignment: Alignment.center,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 32,
                        vertical: 24,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceElevated,
                        borderRadius: BorderRadius.circular(PikoRadii.xl),
                        border: Border.all(color: colors.accent, width: 2),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            LucideIcons.cloudUpload,
                            size: 38,
                            color: colors.accent,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Drop file to attach to ${channel.isDm ? '' : '#'}${channel.resolveTitle(state.currentUserId, state.profiles)}',
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Release to preview and send with optional caption',
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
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

class _EmptyChannelWelcome extends StatelessWidget {
  const _EmptyChannelWelcome({
    required this.channelName,
    required this.isDm,
    required this.topic,
    this.onEditChannel,
    this.dmPartner,
    this.dmPresence,
  });

  final String channelName;
  final bool isDm;
  final String? topic;
  final VoidCallback? onEditChannel;
  final YapinProfile? dmPartner;
  final String? dmPresence;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final channelLabel = isDm ? channelName : '#$channelName';
    final hasDmPartner = isDm && dmPartner != null;
    final heading = hasDmPartner
        ? dmPartner!.effectiveName
        : (isDm ? 'Start a conversation' : 'Welcome to $channelLabel!');
    final description = topic?.trim().isNotEmpty == true
        ? topic!.trim()
        : (hasDmPartner
              ? 'This is the beginning of your direct message history with @${dmPartner!.username}.'
              : (isDm
                    ? 'This is the beginning of your conversation.'
                    : 'This is the start of the $channelLabel channel.'));
    return Align(
      alignment: Alignment.bottomLeft,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 32, 28, 28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (hasDmPartner)
                PikoAvatar(
                  initials: dmPartner!.initials,
                  imageUrl: YapinMediaUrlBuilder.resolve(
                    'avatars',
                    dmPartner!.avatarPath,
                  ),
                  radius: 40,
                  tint: parseHexColor(dmPartner!.accentColor),
                  decoration: dmPartner!.avatarDeco,
                  presenceStatus: dmPresence,
                  cutoutColor: colors.chatBg,
                )
              else
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.surfaceElevated,
                  ),
                  child: Icon(
                    isDm ? LucideIcons.messageCircle : LucideIcons.hash,
                    size: 44,
                    color: colors.textPrimary,
                  ),
                ),
              const SizedBox(height: 22),
              Text(
                heading,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 32,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                description,
                style: TextStyle(
                  color: colors.textSecondary,
                  fontSize: 18,
                  height: 1.4,
                ),
              ),
              if (!isDm) ...<Widget>[
                const SizedBox(height: 22),
                PikoButton(
                  label: 'Edit Channel',
                  icon: LucideIcons.pencil,
                  variant: PikoButtonVariant.secondary,
                  onPressed: onEditChannel,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ChatHeader extends StatelessWidget {
  const _ChatHeader({
    required this.state,
    required this.onSelectParent,
    required this.isFavorite,
    required this.searchController,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onToggleFavorite,
    required this.onOpenPins,
    required this.onToggleMembers,
    this.onAddGroupMembers,
    this.onEditGroup,
    this.onLeaveGroup,
    this.searchFocusNode,
  });

  final WorkspaceState state;
  final ValueChanged<String> onSelectParent;
  final bool isFavorite;
  final TextEditingController searchController;
  final FocusNode? searchFocusNode;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final VoidCallback onToggleFavorite;
  final ValueChanged<Offset> onOpenPins;
  final VoidCallback onToggleMembers;
  final VoidCallback? onAddGroupMembers;
  final VoidCallback? onEditGroup;
  final void Function({bool block})? onLeaveGroup;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final channel = state.activeChannel;
    final title = channel == null
        ? 'Piko'
        : channel.resolveTitle(state.currentUserId, state.profiles);
    final topic = channel?.topic;
    final isOneToOneDm =
        channel != null && channel.isDm && channel.kind != 'group';
    final dmPartnerId = isOneToOneDm
        ? channel.memberIds.where((id) => id != state.currentUserId).firstOrNull
        : null;
    final dmPartner = dmPartnerId != null ? state.profiles[dmPartnerId] : null;
    final hasGroupIcon =
        channel != null &&
        channel.kind == 'group' &&
        channel.iconPath != null &&
        channel.iconPath!.isNotEmpty;

    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: colors.chatBg,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: <Widget>[
          if (channel?.parentId case final parentId?)
            PikoIconButton(
              icon: LucideIcons.arrowLeft,
              tooltip: 'Back to parent channel',
              onPressed: () => onSelectParent(parentId),
            ),
          if (isOneToOneDm && dmPartner != null)
            PikoAvatar(
              initials: dmPartner.initials,
              imageUrl: YapinMediaUrlBuilder.resolve(
                'avatars',
                dmPartner.avatarPath,
              ),
              radius: 13,
              tint: parseHexColor(dmPartner.accentColor),
              decoration: dmPartner.avatarDeco,
              presenceStatus: state.presenceByUser[dmPartnerId] ?? 'off',
              cutoutColor: colors.chatBg,
            )
          else if (hasGroupIcon)
            PikoAvatar(
              initials: extractInitials(title, fallback: 'G'),
              imageUrl: YapinMediaUrlBuilder.resolve('icons', channel.iconPath),
              radius: 13,
              cutoutColor: colors.chatBg,
            )
          else if (channel != null)
            PikoChannelIcon(
              channel: channel,
              isRules: state.activeServer?.rulesChannelId == channel.id,
              size: 18,
              color: colors.textMuted,
            )
          else
            Icon(LucideIcons.tag, size: 18, color: colors.textMuted),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              title,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
              ),
              overflow: TextOverflow.ellipsis,
            ),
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
                style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ),
          ] else
            const Spacer(),
          const SizedBox(width: 8),
          if (channel != null && channel.kind == 'group') ...<Widget>[
            if (onAddGroupMembers != null) ...<Widget>[
              PikoIconButton(
                icon: LucideIcons.userPlus,
                tooltip: 'Add members',
                tooltipDirection: PikoTooltipDirection.bottom,
                size: 30,
                iconSize: 17,
                onPressed: onAddGroupMembers,
              ),
              const SizedBox(width: 4),
            ],
            if (onEditGroup != null || onLeaveGroup != null) ...<Widget>[
              Builder(
                builder: (menuCtx) => PikoIconButton(
                  icon: LucideIcons.ellipsisVertical,
                  tooltip: 'Group options',
                  tooltipDirection: PikoTooltipDirection.bottom,
                  size: 30,
                  iconSize: 17,
                  onPressed: () {
                    final box = menuCtx.findRenderObject() as RenderBox?;
                    final pos = box != null
                        ? box.localToGlobal(Offset(0, box.size.height))
                        : const Offset(800, 60);
                    showPikoPopoverMenu(
                      context: context,
                      position: pos,
                      width: 210,
                      entries: <PikoMenuEntry>[
                        if (onEditGroup != null)
                          PikoMenuEntry(
                            label: 'Edit group',
                            icon: LucideIcons.pencil,
                            onTap: onEditGroup!,
                          ),
                        if (onAddGroupMembers != null)
                          PikoMenuEntry(
                            label: 'Add members',
                            icon: LucideIcons.userPlus,
                            onTap: onAddGroupMembers!,
                          ),
                        if (onLeaveGroup != null) ...<PikoMenuEntry>[
                          const PikoMenuEntry.divider(),
                          PikoMenuEntry(
                            label: 'Leave group',
                            icon: LucideIcons.logOut,
                            isDanger: true,
                            onTap: () => onLeaveGroup!(block: false),
                          ),
                          PikoMenuEntry(
                            label: 'Leave & block',
                            icon: LucideIcons.ban,
                            isDanger: true,
                            onTap: () => onLeaveGroup!(block: true),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(width: 4),
            ],
          ],
          Builder(
            builder: (pinCtx) => PikoIconButton(
              icon: LucideIcons.pin,
              tooltip: 'Pinned messages',
              tooltipDirection: PikoTooltipDirection.bottom,
              size: 30,
              iconSize: 17,
              onPressed: () {
                final box = pinCtx.findRenderObject() as RenderBox?;
                final pos =
                    box?.localToGlobal(Offset.zero) ?? const Offset(800, 80);
                onOpenPins(pos);
              },
            ),
          ),
          const SizedBox(width: 4),
          PikoIconButton(
            icon: LucideIcons.star,
            tooltip: isFavorite ? 'Remove favorite' : 'Add to favorites',
            active: isFavorite,
            color: isFavorite ? colors.idle : null,
            tooltipDirection: PikoTooltipDirection.bottom,
            size: 30,
            iconSize: 18,
            onPressed: channel == null ? null : onToggleFavorite,
          ),
          const SizedBox(width: 4),
          PikoIconButton(
            icon: LucideIcons.users,
            tooltip: state.showMembers ? 'Hide members' : 'Show members',
            active: state.showMembers,
            tooltipDirection: PikoTooltipDirection.bottom,
            size: 30,
            iconSize: 18,
            onPressed: onToggleMembers,
          ),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 10),
            width: 1,
            height: 18,
            color: colors.border,
          ),
          SizedBox(
            width: 196,
            height: 30,
            child: PikoInput(
              controller: searchController,
              focusNode: searchFocusNode,
              isDense: true,
              hintText: 'Search messages',
              prefixIcon: LucideIcons.search,
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              onChanged: onSearchChanged,
              suffix: state.messageSearchQuery.isNotEmpty
                  ? PikoIconButton(
                      icon: LucideIcons.x,
                      tooltip: 'Clear search',
                      size: 22,
                      iconSize: 13,
                      onPressed: onClearSearch,
                    )
                  : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _UnreadBannerBar extends StatelessWidget {
  const _UnreadBannerBar({required this.count, required this.onMarkAsRead});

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
            mouseCursor: SystemMouseCursors.click,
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
                  Icon(LucideIcons.check, size: 14, color: Colors.white),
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
  const _DateDivider({required this.date, this.isNew = false});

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
            const PikoNewBadge(),
          ],
        ],
      ),
    );
  }
}

class _PendingAttachmentCard extends StatelessWidget {
  const _PendingAttachmentCard({required this.message});

  final YapinMessage message;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final progress = (message.uploadProgress ?? 0).clamp(0.0, 1.0);
    final isImage = message.isImageAttachment;
    final isVoice = message.isVoiceMessage;
    final name = isVoice ? 'Voice message' : message.attachmentName ?? 'File';
    final status = progress >= 1 ? 'Checking and sending…' : 'Uploading';

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 380),
      child: Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: colors.surfaceElevated.withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(PikoRadii.md),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          children: <Widget>[
            if (isImage && message.localAttachmentPath != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(PikoRadii.sm),
                child: Image.file(
                  File(message.localAttachmentPath!),
                  width: 52,
                  height: 52,
                  cacheWidth: 156,
                  cacheHeight: 156,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      _iconTile(colors, LucideIcons.image),
                ),
              )
            else
              _iconTile(
                colors,
                isVoice ? LucideIcons.audioLines : LucideIcons.file,
              ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Semantics(
                    label: status,
                    value: '${(progress * 100).round()} percent',
                    child: Text(
                      progress >= 1
                          ? status
                          : '$status · ${(progress * 100).round()}%',
                      style: TextStyle(color: colors.textMuted, fontSize: 11),
                    ),
                  ),
                  const SizedBox(height: 7),
                  PikoProgressBar(value: progress),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _iconTile(PikoColors colors, IconData icon) {
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: colors.accentSoft,
        borderRadius: BorderRadius.circular(PikoRadii.sm),
      ),
      child: Icon(icon, size: 23, color: colors.accent),
    );
  }
}

class _QuickReactionButton extends StatefulWidget {
  const _QuickReactionButton({
    super.key,
    required this.emoji,
    this.emojis = const <YapinEmoji>[],
    required this.tooltipLabel,
    required this.onTap,
  });

  final String emoji;
  final List<YapinEmoji> emojis;
  final String tooltipLabel;
  final VoidCallback onTap;

  @override
  State<_QuickReactionButton> createState() => _QuickReactionButtonState();
}

class _QuickReactionButtonState extends State<_QuickReactionButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return PikoTooltip(
      label: widget.tooltipLabel,
      description: 'Click to react',
      direction: PikoTooltipDirection.bottom,
      child: Semantics(
        button: true,
        label: 'React with ${widget.tooltipLabel}',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() {
            _hovered = false;
            _pressed = false;
          }),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            onTapDown: (_) => setState(() => _pressed = true),
            onTapUp: (_) => setState(() => _pressed = false),
            onTapCancel: () => setState(() => _pressed = false),
            child: AnimatedScale(
              scale: _pressed ? 0.9 : (_hovered ? 1.16 : 1.0),
              duration: PikoMotion.fast,
              curve: PikoMotion.curve,
              child: AnimatedContainer(
                duration: PikoMotion.fast,
                curve: PikoMotion.curve,
                width: 27,
                height: 27,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _hovered ? colors.hoverBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(PikoRadii.sm),
                ),
                child: PikoEmojiDisplay(
                  value: widget.emoji,
                  emojis: widget.emojis,
                  size: 17,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _messageHorizontalInset = 16.0;
const _messageAvatarColumnWidth = 36.0;
const _messageAvatarGap = 12.0;
const _messageTextInset =
    _messageHorizontalInset + _messageAvatarColumnWidth + _messageAvatarGap;

class _HistoryThreadEntry extends StatelessWidget {
  const _HistoryThreadEntry({
    required this.thread,
    required this.onOpen,
    this.standalone = false,
  });

  final YapinChannel thread;
  final VoidCallback onOpen;
  final bool standalone;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final title = thread.name ?? 'Thread';
    final startedAt = thread.threadCreatedAt;
    final count = thread.threadReplyCount;
    final detail = switch (count) {
      null => 'Open discussion',
      0 => 'No replies yet',
      1 => '1 reply',
      _ => '$count replies',
    };
    const cardPadding = 8.0;
    const branchStart = _messageHorizontalInset + _messageAvatarColumnWidth / 2;
    const cardStart = _messageTextInset - cardPadding;
    final radius = BorderRadius.circular(PikoRadii.md);

    return Padding(
      padding: EdgeInsets.only(top: standalone ? 12 : 0, bottom: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (standalone)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                _messageHorizontalInset,
                0,
                _messageHorizontalInset,
                0,
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: _messageAvatarColumnWidth,
                    child: Icon(
                      LucideIcons.messagesSquare,
                      size: 15,
                      color: colors.textMuted,
                    ),
                  ),
                  const SizedBox(width: _messageAvatarGap),
                  Expanded(
                    child: Text(
                      startedAt == null
                          ? 'Thread started'
                          : 'Thread started · ${formatMessageTimestamp(startedAt)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.textMuted, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          Stack(
            children: [
              PositionedDirectional(
                start: branchStart,
                top: 0,
                child: ExcludeSemantics(
                  child: Container(
                    width: cardStart - branchStart,
                    height: 23,
                    decoration: BoxDecoration(
                      border: BorderDirectional(
                        start: BorderSide(color: colors.borderStrong),
                        bottom: BorderSide(color: colors.borderStrong),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  cardStart,
                  4,
                  _messageHorizontalInset,
                  0,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 340),
                    child: SelectionContainer.disabled(
                      child: Semantics(
                        button: true,
                        label: 'Open thread: $title',
                        child: Material(
                          color: colors.surfaceElevated,
                          shape: RoundedRectangleBorder(
                            borderRadius: radius,
                            side: BorderSide(color: colors.border),
                          ),
                          child: InkWell(
                            borderRadius: radius,
                            mouseCursor: SystemMouseCursors.click,
                            onTap: onOpen,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: cardPadding,
                                vertical: 6,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: colors.textPrimary,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          detail,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: colors.textMuted,
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Icon(
                                    Directionality.of(context) ==
                                            TextDirection.rtl
                                        ? LucideIcons.chevronLeft
                                        : LucideIcons.chevronRight,
                                    size: 15,
                                    color: colors.link,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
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

class _InlineMessageEditor extends StatelessWidget {
  const _InlineMessageEditor({
    required this.controller,
    required this.focusNode,
    required this.mentionSuggestions,
    required this.mentionSelectedIndex,
    required this.emojiSuggestions,
    required this.emojiSelectedIndex,
    required this.onPickMention,
    required this.onPickEmoji,
    required this.onChanged,
    required this.onSubmit,
    required this.onCancel,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final List<_MentionComposeChoice> mentionSuggestions;
  final int mentionSelectedIndex;
  final List<_EmojiComposeChoice> emojiSuggestions;
  final int emojiSelectedIndex;
  final ValueChanged<_MentionComposeChoice> onPickMention;
  final ValueChanged<_EmojiComposeChoice> onPickEmoji;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmit;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (mentionSuggestions.isNotEmpty)
          _MentionAutocompleteMenu(
            choices: mentionSuggestions,
            selectedIndex: mentionSelectedIndex.clamp(
              0,
              mentionSuggestions.length - 1,
            ),
            onPick: onPickMention,
          )
        else if (emojiSuggestions.isNotEmpty)
          _EmojiAutocompleteMenu(
            emojis: emojiSuggestions,
            selectedIndex: emojiSelectedIndex.clamp(
              0,
              emojiSuggestions.length - 1,
            ),
            onPick: onPickEmoji,
          ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: colors.composerBg,
            borderRadius: BorderRadius.circular(PikoRadii.sm),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(
                child: PikoInput(
                  controller: controller,
                  focusNode: focusNode,
                  minLines: 1,
                  maxLines: 8,
                  isDense: true,
                  borderless: true,
                  fontSize: 14,
                  textHeight: 1.35,
                  hintText: 'Edit message...',
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 7,
                  ),
                  onChanged: onChanged,
                ),
              ),
              PikoIconButton(
                icon: LucideIcons.check,
                tooltip: 'Save edit',
                color: colors.accent,
                size: 30,
                iconSize: 17,
                onPressed: onSubmit,
              ),
              PikoIconButton(
                icon: LucideIcons.x,
                tooltip: 'Cancel edit',
                size: 30,
                iconSize: 17,
                onPressed: onCancel,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MessageRow extends StatefulWidget {
  const _MessageRow({
    required this.message,
    required this.isEditing,
    required this.editController,
    required this.editFocusNode,
    required this.editMentionSuggestions,
    required this.editMentionSelectedIndex,
    required this.editEmojiSuggestions,
    required this.editEmojiSelectedIndex,
    required this.onPickEditMention,
    required this.onPickEditEmoji,
    required this.onEditChanged,
    required this.onSubmitEdit,
    required this.onCancelEdit,
    required this.grouped,
    required this.compact,
    required this.groupSpacing,
    required this.showMessageEmbeds,
    required this.quickReactionEmojis,
    required this.isOwn,
    required this.isHighlighted,
    required this.canManageMessages,
    required this.canReact,
    required this.state,
    required this.replyTarget,
    required this.reactions,
    required this.onAuthorTap,
    required this.onUserMentionTap,
    required this.onChannelMentionTap,
    this.onChannelMentionInfoTap,
    this.onRoleMentionTap,
    this.onOpenServerTag,
    required this.onLinkTap,
    this.onSaveImage,
    this.mediaBridge,
    required this.onPressButton,
    this.onVotePoll,
    this.onDismissEphemeral,
    required this.onJoinInvite,
    this.onReplyPreviewTap,
    required this.onReply,
    this.onCreateThread,
    required this.onEdit,
    this.onTogglePin,
    required this.onDelete,
    required this.onRetry,
    required this.onDiscard,
    required this.onToggleReaction,
    required this.onOpenReactionPicker,
    this.developerMode = false,
  });

  final YapinMessage message;
  final bool isEditing;
  final TextEditingController editController;
  final FocusNode editFocusNode;
  final List<_MentionComposeChoice> editMentionSuggestions;
  final int editMentionSelectedIndex;
  final List<_EmojiComposeChoice> editEmojiSuggestions;
  final int editEmojiSelectedIndex;
  final ValueChanged<_MentionComposeChoice> onPickEditMention;
  final ValueChanged<_EmojiComposeChoice> onPickEditEmoji;
  final ValueChanged<String> onEditChanged;
  final VoidCallback onSubmitEdit;
  final VoidCallback onCancelEdit;
  final bool grouped;
  final bool compact;
  final double groupSpacing;
  final bool showMessageEmbeds;
  final List<String> quickReactionEmojis;
  final bool isOwn;
  final bool isHighlighted;
  final bool canManageMessages;
  final bool canReact;
  final WorkspaceState state;
  final YapinMessage? replyTarget;
  final List<YapinReaction> reactions;
  final ValueChanged<Offset> onAuthorTap;
  final void Function(String userId, Offset position) onUserMentionTap;
  final ValueChanged<String> onChannelMentionTap;
  final void Function(String channelId, Offset position)?
  onChannelMentionInfoTap;
  final void Function(String roleId, Offset position)? onRoleMentionTap;
  final void Function(String serverId, String label, Offset anchor)?
  onOpenServerTag;
  final ValueChanged<String> onLinkTap;
  final Future<void> Function(String url, {String? suggestedName})? onSaveImage;
  final NativeMediaBridge? mediaBridge;
  final Future<void> Function(String messageId, String customId) onPressButton;
  final Future<void> Function(
    String messageId,
    String pollId,
    List<String> optionIds,
  )?
  onVotePoll;
  final ValueChanged<String>? onDismissEphemeral;
  final ValueChanged<String> onJoinInvite;
  final VoidCallback? onReplyPreviewTap;
  final VoidCallback onReply;
  final VoidCallback? onCreateThread;
  final VoidCallback onEdit;
  final VoidCallback? onTogglePin;
  final VoidCallback onDelete;
  final VoidCallback onRetry;
  final VoidCallback onDiscard;
  final ValueChanged<String> onToggleReaction;
  final ValueChanged<Rect> onOpenReactionPicker;
  final bool developerMode;

  @override
  State<_MessageRow> createState() => _MessageRowState();
}

class _MessageRowState extends State<_MessageRow> {
  bool _hovered = false;

  void _openContextMenu(BuildContext context, Offset pos) {
    final msg = widget.message;
    if (msg.sendStatus != MessageSendStatus.sent) return;
    final canDelete = widget.isOwn || widget.canManageMessages;
    final canPin =
        widget.onTogglePin != null &&
        (widget.canManageMessages || widget.state.activeChannel?.isDm == true);
    showPikoPopoverMenu(
      context: context,
      position: pos,
      width: 244,
      entries: <PikoMenuEntry>[
        if (widget.canReact)
          PikoMenuEntry(
            label: 'Add reaction',
            icon: LucideIcons.smilePlus,
            hasSubmenu: true,
            submenuEntries: <PikoMenuEntry>[
              for (final emoji in widget.quickReactionEmojis)
                PikoMenuEntry(
                  label: _quickReactionEmojiName(
                    emoji,
                    widget.state.emojisById.values,
                  ),
                  leadingWidget: RegExp(r'^<a?:[^:]+:[^>]+>$').hasMatch(emoji)
                      ? PikoEmojiDisplay(
                          value: emoji,
                          emojis: widget.state.emojisById.values.toList(
                            growable: false,
                          ),
                          emojiById: widget.state.emojisById,
                          size: 20,
                        )
                      : null,
                  onTap: () => widget.onToggleReaction(emoji),
                ),
            ],
          ),
        PikoMenuEntry(
          label: 'Reply',
          icon: LucideIcons.reply,
          onTap: widget.onReply,
        ),
        if (widget.onCreateThread != null)
          PikoMenuEntry(
            label: 'Create thread',
            icon: LucideIcons.messagesSquare,
            onTap: widget.onCreateThread!,
          ),
        if (widget.isOwn)
          PikoMenuEntry(
            label: 'Edit message',
            icon: LucideIcons.edit,
            onTap: widget.onEdit,
          ),
        if (canPin)
          PikoMenuEntry(
            label: msg.pinnedAt != null ? 'Unpin message' : 'Pin message',
            icon: LucideIcons.pin,
            onTap: widget.onTogglePin,
          ),
        const PikoMenuEntry.divider(),
        if (msg.content.trim().isNotEmpty)
          PikoMenuEntry(
            label: 'Copy text',
            icon: LucideIcons.copy,
            onTap: () => Clipboard.setData(ClipboardData(text: msg.content)),
          ),
        if (widget.developerMode)
          PikoMenuEntry(
            label: 'Copy message ID',
            icon: LucideIcons.tag,
            onTap: () => Clipboard.setData(ClipboardData(text: msg.id)),
          ),
        if (canDelete) ...<PikoMenuEntry>[
          const PikoMenuEntry.divider(),
          PikoMenuEntry(
            label: 'Delete message',
            icon: LucideIcons.trash2,
            isDanger: true,
            onTap: widget.onDelete,
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final msg = widget.message;
    final webhook = msg.webhook;
    final author = webhook == null ? widget.state.profiles[msg.authorId] : null;
    final authorName = webhook?.name ?? author?.effectiveName ?? 'Unknown';
    final serverId =
        widget.state.activeServerId ?? widget.state.activeChannel?.serverId;
    final role = webhook == null && serverId != null
        ? widget.state.primaryRoleForMember(serverId, msg.authorId)
        : null;
    final nameColor = parseHexColor(role?.color) ?? colors.textPrimary;
    final avatarTint = parseHexColor(author?.accentColor) ?? colors.accent;
    final avatarUrl = webhook != null
        ? (webhook.avatarUrl ??
              YapinMediaUrlBuilder.resolve('avatars', webhook.avatarPath))
        : YapinMediaUrlBuilder.resolve('avatars', author?.avatarPath);
    final isBot = webhook != null || (author?.badges.contains('bot') ?? false);
    final timeStr = formatMessageTimestamp(msg.createdAt);
    final serverRoles = serverId != null
        ? (widget.state.rolesByServer[serverId] ?? const <YapinRole>[])
        : const <YapinRole>[];
    final inviteCodes = extractInviteCodes(msg.content);

    final groupedReactions = <String, List<YapinReaction>>{};
    for (final r in widget.reactions) {
      groupedReactions.putIfAbsent(r.emoji, () => <YapinReaction>[]).add(r);
    }

    final baseStyle = TextStyle(
      color: msg.sendStatus == MessageSendStatus.sending
          ? colors.textMuted
          : colors.textPrimary,
      fontSize: widget.compact ? 13.5 : 14,
      height: widget.compact ? 1.3 : 1.38,
    );

    if (msg.system) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        child: Row(
          children: <Widget>[
            Icon(LucideIcons.info, size: 15, color: colors.textMuted),
            const SizedBox(width: 8),
            Expanded(
              child: PikoRichText(
                text: msg.content,
                profiles: widget.state.profiles,
                channels: widget.state.allChannels,
                roles: serverRoles,
                emojisById: widget.state.emojisById,
                stickersById: widget.state.stickersById,
                baseStyle: TextStyle(
                  color: colors.textMuted,
                  fontSize: 12.5,
                  fontStyle: FontStyle.italic,
                ),
                onUserMentionTap: widget.onUserMentionTap,
                onChannelMentionTap: widget.onChannelMentionTap,
                onChannelMentionInfoTap: widget.onChannelMentionInfoTap,
                onRoleMentionTap: widget.onRoleMentionTap,
                onLinkTap: widget.onLinkTap,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              timeStr,
              style: TextStyle(color: colors.textMuted, fontSize: 10.5),
            ),
          ],
        ),
      );
    }

    final poll = widget.state.pollsByMessageId[msg.id];
    final ephemeralReplies =
        widget.state.ephemeralRepliesByMessage[msg.id] ??
        const <YapinInteractionReply>[];

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onSecondaryTapDown: (d) => _openContextMenu(context, d.globalPosition),
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              padding: EdgeInsets.fromLTRB(
                _messageHorizontalInset,
                widget.grouped
                    ? (widget.compact ? 1 : 2)
                    : (widget.compact
                          ? math.max(0, widget.groupSpacing - 4)
                          : widget.groupSpacing),
                _messageHorizontalInset,
                widget.compact ? 1 : 2,
              ),
              color: widget.isHighlighted
                  ? colors.accent.withValues(alpha: 0.16)
                  : _hovered
                  ? colors.hoverBg.withValues(alpha: 0.72)
                  : Colors.transparent,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (widget.replyTarget != null)
                    _ReplyPreview(
                      target: widget.replyTarget!,
                      state: widget.state,
                      onTap: widget.onReplyPreviewTap,
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      SizedBox(
                        width: _messageAvatarColumnWidth,
                        child: widget.grouped
                            ? const SizedBox.shrink()
                            : GestureDetector(
                                onTapDown: (d) =>
                                    widget.onAuthorTap(d.globalPosition),
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: PikoAvatar(
                                    initials:
                                        webhook?.initials ??
                                        author?.initials ??
                                        '?',
                                    imageUrl: avatarUrl,
                                    radius: 17,
                                    tint: avatarTint,
                                    decoration: author?.avatarDeco,
                                  ),
                                ),
                              ),
                      ),
                      const SizedBox(width: _messageAvatarGap),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            if (!widget.grouped)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 1),
                                child: Row(
                                  children: <Widget>[
                                    Flexible(
                                      // Message authors are selectable by the
                                      // surrounding SelectionArea by default.
                                      // Disable selection for this action so
                                      // its click cursor remains visible.
                                      child: SelectionContainer.disabled(
                                        child: MouseRegion(
                                          cursor: SystemMouseCursors.click,
                                          child: GestureDetector(
                                            onTapDown: (d) => widget
                                                .onAuthorTap(d.globalPosition),
                                            child: PikoStyledName(
                                              text: authorName,
                                              nameStyle: author?.nameStyle,
                                              fallbackColor: nameColor,
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              hoverUnderline: false,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (isBot) ...<Widget>[
                                      const SizedBox(width: 5),
                                      const PikoBotBadge(),
                                    ],
                                    if (author?.effectiveTag
                                        case final tag?) ...<Widget>[
                                      const SizedBox(width: 5),
                                      Builder(
                                        builder: (context) {
                                          final serverId = author?.serverTag;
                                          final canOpen =
                                              serverId != null &&
                                              serverId.trim().isNotEmpty &&
                                              widget.onOpenServerTag != null;
                                          var tapPosition = Offset.zero;
                                          return Semantics(
                                            button: canOpen,
                                            label: canOpen
                                                ? 'Open server $tag'
                                                : 'Server tag $tag',
                                            child: InkWell(
                                              onTapDown: canOpen
                                                  ? (details) => tapPosition =
                                                        details.globalPosition
                                                  : null,
                                              onTap: canOpen
                                                  ? () =>
                                                        widget.onOpenServerTag!(
                                                          serverId,
                                                          tag,
                                                          tapPosition,
                                                        )
                                                  : null,
                                              overlayColor:
                                                  WidgetStatePropertyAll<
                                                    Color?
                                                  >(Colors.transparent),
                                              mouseCursor: canOpen
                                                  ? SystemMouseCursors.click
                                                  : SystemMouseCursors.basic,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              child: PikoServerTagBadge(
                                                tag: tag,
                                              ),
                                            ),
                                          );
                                        },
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
                                        msg.localAttachmentPath != null
                                            ? 'Uploading…'
                                            : 'Sending…',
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
                            if (widget.isEditing)
                              _InlineMessageEditor(
                                controller: widget.editController,
                                focusNode: widget.editFocusNode,
                                mentionSuggestions:
                                    widget.editMentionSuggestions,
                                mentionSelectedIndex:
                                    widget.editMentionSelectedIndex,
                                emojiSuggestions: widget.editEmojiSuggestions,
                                emojiSelectedIndex:
                                    widget.editEmojiSelectedIndex,
                                onPickMention: widget.onPickEditMention,
                                onPickEmoji: widget.onPickEditEmoji,
                                onChanged: widget.onEditChanged,
                                onSubmit: widget.onSubmitEdit,
                                onCancel: widget.onCancelEdit,
                              )
                            else if (msg.content.trim().isNotEmpty)
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: <Widget>[
                                  PikoRichText(
                                    text: msg.content,
                                    profiles: widget.state.profiles,
                                    channels: widget.state.allChannels,
                                    roles: serverRoles,
                                    emojisById: widget.state.emojisById,
                                    stickersById: widget.state.stickersById,
                                    baseStyle: baseStyle,
                                    selectable: true,
                                    onUserMentionTap: widget.onUserMentionTap,
                                    onChannelMentionTap:
                                        widget.onChannelMentionTap,
                                    onChannelMentionInfoTap:
                                        widget.onChannelMentionInfoTap,
                                    onRoleMentionTap: widget.onRoleMentionTap,
                                    onLinkTap: widget.onLinkTap,
                                  ),
                                  if (msg.isEdited)
                                    Text(
                                      ' (edited)',
                                      style: TextStyle(
                                        color: colors.textMuted,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w400,
                                      ),
                                    ),
                                ],
                              ),
                            if (widget.showMessageEmbeds)
                              for (final embed in msg.embeds)
                                PikoEmbedCard(
                                  embed: embed,
                                  profiles: widget.state.profiles,
                                  channels: widget.state.allChannels,
                                  roles: serverRoles,
                                  emojisById: widget.state.emojisById,
                                  onLinkTap: widget.onLinkTap,
                                  onUserMentionTap: widget.onUserMentionTap,
                                  onChannelMentionTap:
                                      widget.onChannelMentionTap,
                                  onChannelMentionInfoTap:
                                      widget.onChannelMentionInfoTap,
                                  onRoleMentionTap: widget.onRoleMentionTap,
                                  onSaveImage: widget.onSaveImage,
                                ),
                            if (msg.rawComponents.isNotEmpty ||
                                msg.components.isNotEmpty)
                              PikoComponentsView(
                                messageId: msg.id,
                                rawComponents: msg.rawComponents,
                                fallbackRows: msg.components,
                                onPressButton: widget.onPressButton,
                                onOpenLink: widget.onLinkTap,
                                profiles: widget.state.profiles,
                                channels: widget.state.allChannels,
                                roles: serverRoles,
                                emojisById: widget.state.emojisById,
                                onUserMentionTap: widget.onUserMentionTap,
                                onChannelMentionTap: widget.onChannelMentionTap,
                                onChannelMentionInfoTap:
                                    widget.onChannelMentionInfoTap,
                                onRoleMentionTap: widget.onRoleMentionTap,
                                onSaveImage: widget.onSaveImage,
                              ),
                            if (poll != null)
                              PikoPollCard(
                                poll: poll,
                                onVote: (optionIds) {
                                  widget.onVotePoll?.call(
                                    msg.id,
                                    poll.id,
                                    optionIds,
                                  );
                                },
                              ),
                            for (final code in inviteCodes)
                              if (widget.state.inviteCardsByCode[code] != null)
                                PikoInviteCardView(
                                  card: widget.state.inviteCardsByCode[code]!,
                                  onJoin: () => widget.onJoinInvite(code),
                                ),
                            if (msg.localAttachmentPath != null &&
                                msg.sendStatus == MessageSendStatus.sending)
                              Padding(
                                padding: const EdgeInsets.only(top: 7),
                                child: _PendingAttachmentCard(message: msg),
                              )
                            else if (msg.hasAttachment)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child:
                                    msg.isVoiceMessage &&
                                        widget.mediaBridge != null &&
                                        YapinMediaUrlBuilder.resolve(
                                              'attachments',
                                              msg.attachmentPath,
                                            ) !=
                                            null
                                    ? PikoVoiceMessagePlayer(
                                        messageId: msg.id,
                                        audioUrl: YapinMediaUrlBuilder.resolve(
                                          'attachments',
                                          msg.attachmentPath,
                                        )!,
                                        durationSecs: msg.voiceSecs ?? 1,
                                        waveform: msg.voiceWave,
                                        suggestedName: msg.attachmentName,
                                        bridge: widget.mediaBridge!,
                                        onSaveAudio: widget.onSaveImage,
                                      )
                                    : msg.isImageAttachment &&
                                          YapinMediaUrlBuilder.resolve(
                                                'attachments',
                                                msg.attachmentPath,
                                              ) !=
                                              null
                                    ? PikoImagePreview(
                                        imageUrl: YapinMediaUrlBuilder.resolve(
                                          'attachments',
                                          msg.attachmentPath,
                                        )!,
                                        suggestedName: msg.attachmentName,
                                        onSaveImage: widget.onSaveImage,
                                        onOpenLink: widget.onLinkTap,
                                      )
                                    : PikoFileAttachmentCard(
                                        name:
                                            msg.attachmentName ??
                                            msg.attachmentPath!.split('/').last,
                                        url: YapinMediaUrlBuilder.resolve(
                                          'attachments',
                                          msg.attachmentPath,
                                        ),
                                        sizeBytes: msg.attachmentSize,
                                        onSave: widget.onSaveImage,
                                        onOpenLink: widget.onLinkTap,
                                      ),
                              ),
                            for (final reply in ephemeralReplies)
                              PikoEphemeralReplyCard(
                                reply: reply,
                                onDismiss: () =>
                                    widget.onDismissEphemeral?.call(msg.id),
                                onPressButton: widget.onPressButton,
                                onOpenLink: widget.onLinkTap,
                                profiles: widget.state.profiles,
                                channels: widget.state.allChannels,
                                roles: serverRoles,
                                emojisById: widget.state.emojisById,
                                onUserMentionTap: widget.onUserMentionTap,
                                onChannelMentionTap: widget.onChannelMentionTap,
                                onChannelMentionInfoTap:
                                    widget.onChannelMentionInfoTap,
                                onRoleMentionTap: widget.onRoleMentionTap,
                                onSaveImage: widget.onSaveImage,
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
                                    PikoButton(
                                      label: 'Retry',
                                      variant: PikoButtonVariant.ghost,
                                      size: PikoButtonSize.sm,
                                      onPressed: widget.onRetry,
                                    ),
                                    const SizedBox(width: 4),
                                    PikoButton(
                                      label: 'Discard',
                                      variant: PikoButtonVariant.ghost,
                                      size: PikoButtonSize.sm,
                                      onPressed: widget.onDiscard,
                                    ),
                                  ],
                                ),
                              ),
                            if (groupedReactions.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(
                                  top: 5,
                                  bottom: 2,
                                ),
                                // Keep reaction controls out of the message
                                // SelectionArea so they always show a click
                                // cursor and never begin text selection.
                                child: SelectionContainer.disabled(
                                  child: Wrap(
                                    spacing: 5,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: <Widget>[
                                      ...groupedReactions.entries.map((entry) {
                                        final mine = entry.value.any(
                                          (r) =>
                                              r.userId ==
                                              widget.state.currentUserId,
                                        );
                                        final isSuper = entry.value.any(
                                          (r) => r.isSuper,
                                        );
                                        return PikoReactionPill(
                                          key: ValueKey<String>(
                                            'reaction-${msg.id}-${entry.key}',
                                          ),
                                          emoji: PikoEmojiDisplay(
                                            value: entry.key,
                                            emojis: widget
                                                .state
                                                .emojisById
                                                .values
                                                .toList(growable: false),
                                            size: 17,
                                          ),
                                          count: entry.value.length,
                                          reacted: mine,
                                          isSuper: isSuper,
                                          tooltipLabel: isSuper
                                              ? 'Super reaction'
                                              : pikoEmojiName(entry.key),
                                          tooltipDescription: isSuper
                                              ? 'Super reaction · click to ${mine ? 'remove' : 'add'}'
                                              : 'Click to ${mine ? 'remove' : 'add'} reaction',
                                          onTap: widget.canReact
                                              ? () => widget.onToggleReaction(
                                                  entry.key,
                                                )
                                              : null,
                                        );
                                      }),
                                      if (widget.canReact)
                                        Builder(
                                          builder: (btnCtx) => PikoIconButton(
                                            icon: LucideIcons.smilePlus,
                                            tooltip: 'Add reaction',
                                            size: 27,
                                            iconSize: 15,
                                            onPressed: () {
                                              final box =
                                                  btnCtx.findRenderObject()
                                                      as RenderBox?;
                                              final anchor = box != null
                                                  ? box.localToGlobal(
                                                          Offset.zero,
                                                        ) &
                                                        box.size
                                                  : Rect.zero;
                                              widget.onOpenReactionPicker(
                                                anchor,
                                              );
                                            },
                                          ),
                                        ),
                                    ],
                                  ),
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
                child: PikoPopoverSurface(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  child: SelectionContainer.disabled(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (widget.canReact)
                          for (final emoji in widget.quickReactionEmojis)
                            _QuickReactionButton(
                              key: ValueKey<String>('quick-$emoji'),
                              emoji: emoji,
                              emojis: widget.state.emojisById.values.toList(
                                growable: false,
                              ),
                              tooltipLabel: _quickReactionEmojiName(
                                emoji,
                                widget.state.emojisById.values,
                              ),
                              onTap: () => widget.onToggleReaction(emoji),
                            ),
                        if (widget.canReact)
                          Builder(
                            builder: (btnCtx) => PikoIconButton(
                              icon: LucideIcons.smilePlus,
                              tooltip: 'Add reaction',
                              size: 26,
                              iconSize: 15,
                              onPressed: () {
                                final box =
                                    btnCtx.findRenderObject() as RenderBox?;
                                final anchor = box != null
                                    ? box.localToGlobal(Offset.zero) & box.size
                                    : Rect.zero;
                                widget.onOpenReactionPicker(anchor);
                              },
                            ),
                          ),
                        PikoIconButton(
                          icon: LucideIcons.reply,
                          tooltip: 'Reply',
                          size: 26,
                          iconSize: 15,
                          onPressed: widget.onReply,
                        ),
                        if (widget.isOwn) ...<Widget>[
                          PikoIconButton(
                            icon: LucideIcons.edit,
                            tooltip: 'Edit',
                            size: 26,
                            iconSize: 15,
                            onPressed: widget.onEdit,
                          ),
                          PikoIconButton(
                            icon: LucideIcons.trash2,
                            tooltip: 'Delete',
                            danger: true,
                            size: 26,
                            iconSize: 15,
                            onPressed: widget.onDelete,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _JumpToLatestPill extends StatelessWidget {
  const _JumpToLatestPill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PikoButton(
      label: 'Jump to latest',
      icon: LucideIcons.arrowDown,
      size: PikoButtonSize.sm,
      pill: true,
      elevated: true,
      onPressed: onTap,
    );
  }
}

class _ReplyPreview extends StatefulWidget {
  const _ReplyPreview({required this.target, required this.state, this.onTap});

  final YapinMessage target;
  final WorkspaceState state;
  final VoidCallback? onTap;

  @override
  State<_ReplyPreview> createState() => _ReplyPreviewState();
}

class _ReplyPreviewState extends State<_ReplyPreview> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final profile = widget.state.profiles[widget.target.authorId];
    final tint = parseHexColor(profile?.accentColor) ?? colors.accent;
    final name = profile?.effectiveName ?? 'Unknown';
    final canTap = widget.onTap != null;

    return Padding(
      padding: const EdgeInsets.only(left: 17, bottom: 2),
      child: MouseRegion(
        cursor: canTap ? SystemMouseCursors.click : MouseCursor.defer,
        onEnter: canTap ? (_) => setState(() => _hovered = true) : null,
        onExit: canTap ? (_) => setState(() => _hovered = false) : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Container(
                width: 26,
                height: 11,
                margin: const EdgeInsets.only(right: 5),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: colors.textMuted.withValues(alpha: 0.55),
                      width: 1.5,
                    ),
                    left: BorderSide(
                      color: colors.textMuted.withValues(alpha: 0.55),
                      width: 1.5,
                    ),
                  ),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(6),
                  ),
                ),
              ),
              PikoAvatar(
                initials: profile != null
                    ? firstGraphemeCluster(profile.initials)
                    : '?',
                imageUrl: YapinMediaUrlBuilder.resolve(
                  'avatars',
                  profile?.avatarPath,
                ),
                radius: 7,
                tint: tint,
              ),
              const SizedBox(width: 5),
              Text(
                '@$name',
                style: TextStyle(
                  color: _hovered ? colors.textPrimary : colors.textSecondary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: PikoRichText(
                  text: widget.target.content,
                  profiles: widget.state.profiles,
                  channels: widget.state.allChannels,
                  roles: widget.state.rolesByServer.values
                      .expand((roles) => roles)
                      .toList(),
                  emojisById: widget.state.emojisById,
                  stickersById: widget.state.stickersById,
                  baseStyle: TextStyle(
                    color: _hovered ? colors.textSecondary : colors.textMuted,
                    fontSize: 11.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  interactive: false,
                ),
              ),
            ],
          ),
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

class _ComposerTextController extends TextEditingController {
  Map<String, String> emojiUrls = const <String, String>{};
  Map<String, String> mentionLabels = const <String, String>{};

  static final RegExp _composerTokenRegex = RegExp(
    r'(<a?:([A-Za-z0-9_-]+):([0-9a-fA-F-]{36})>)'
    r'|(<@!?([0-9a-fA-F-]{36})>)'
    r'|(<#([0-9a-fA-F-]{36})>)'
    r'|(<@&([0-9a-fA-F-]{36})>)'
    r'|(@everyone\b|@here\b)',
    caseSensitive: false,
  );
  static const String _atomicTokenPattern =
      r'<a?:[A-Za-z0-9_-]+:[0-9a-fA-F-]{36}>'
      r'|<sticker:[0-9a-fA-F-]{36}>'
      r'|<@!?[0-9a-fA-F-]{36}>'
      r'|<#([0-9a-fA-F-]{36})>'
      r'|<@&[0-9a-fA-F-]{36}>';
  static final RegExp atomicTokenBefore = RegExp(
    '($_atomicTokenPattern) ?\$',
    caseSensitive: false,
  );
  static final RegExp atomicTokenAfter = RegExp(
    '^($_atomicTokenPattern) ?',
    caseSensitive: false,
  );

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final matches = _composerTokenRegex.allMatches(text);
    if (matches.isEmpty) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    // Preserve exact UTF-16 character length parity so EditableText cursor and
    // backspace indices never drift or crash.
    final colors = context.pikoColors;
    final children = <InlineSpan>[];
    var cursor = 0;
    for (final match in matches) {
      if (match.start > cursor) {
        children.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      final raw = match.group(0)!;
      if (match.group(1) != null) {
        final hasUrl = emojiUrls.containsKey(match.group(3));
        children.add(
          TextSpan(
            text: raw,
            style: hasUrl
                ? style?.copyWith(
                    color: colors.accent,
                    backgroundColor: colors.codePillBg,
                  )
                : null,
          ),
        );
      } else {
        final label = mentionLabels[raw];
        final display = label == null
            ? raw
            : _fitMentionLabel(label, raw.length);
        final isGlobalMention = raw == '@everyone' || raw == '@here';
        if ((label != null && display != raw) || isGlobalMention) {
          children.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: colors.accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(PikoRadii.xs),
                ),
                child: Text(
                  display,
                  style: style?.copyWith(
                    color: colors.accent,
                    backgroundColor: null,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          );
          final hiddenPaddingLength = raw.length - 1;
          if (hiddenPaddingLength > 0) {
            children.add(
              TextSpan(
                text: List<String>.filled(hiddenPaddingLength, '\u200B').join(),
                style: style?.copyWith(
                  color: colors.chatBg,
                  backgroundColor: colors.chatBg,
                  letterSpacing: 0,
                ),
              ),
            );
          }
        } else {
          children.add(
            TextSpan(
              style: style?.copyWith(
                color: colors.accent,
                backgroundColor: colors.accent.withValues(alpha: 0.14),
                fontWeight: FontWeight.w600,
              ),
              text: raw,
            ),
          );
        }
      }
      cursor = match.end;
    }
    if (cursor < text.length) {
      children.add(TextSpan(text: text.substring(cursor)));
    }
    return TextSpan(style: style, children: children);
  }

  String _fitMentionLabel(String label, int maxLength) {
    if (label.length <= maxLength) return label;
    final visibleLength = maxLength - 1;
    if (visibleLength <= 0) return label.substring(0, maxLength);
    final buffer = StringBuffer();
    var codeUnits = 0;
    for (final rune in label.runes) {
      final runeLength = rune > 0xffff ? 2 : 1;
      if (codeUnits + runeLength > visibleLength) break;
      buffer.writeCharCode(rune);
      codeUnits += runeLength;
    }
    return '${buffer.toString()}…';
  }
}

class _MentionAutocompleteMenu extends StatelessWidget {
  const _MentionAutocompleteMenu({
    required this.choices,
    required this.selectedIndex,
    required this.onPick,
  });

  final List<_MentionComposeChoice> choices;
  final int selectedIndex;
  final ValueChanged<_MentionComposeChoice> onPick;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return PikoPopoverSurface(
      margin: const EdgeInsets.only(bottom: 6),
      borderRadius: PikoRadii.md,
      padding: const EdgeInsets.all(6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var i = 0; i < choices.length; i++)
            InkWell(
              borderRadius: BorderRadius.circular(7),
              mouseCursor: SystemMouseCursors.click,
              onTap: () => onPick(choices[i]),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                decoration: BoxDecoration(
                  color: i == selectedIndex
                      ? colors.activeItemBg
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Row(
                  children: <Widget>[
                    if (choices[i].profile case final profile?)
                      PikoAvatar(
                        initials: firstGraphemeCluster(profile.initials),
                        imageUrl: YapinMediaUrlBuilder.resolve(
                          'avatars',
                          profile.avatarPath,
                        ),
                        radius: 10,
                        tint: parseHexColor(profile.accentColor),
                      )
                    else
                      Icon(
                        choices[i].isChannel
                            ? LucideIcons.hash
                            : choices[i].isRole
                            ? LucideIcons.shield
                            : LucideIcons.atSign,
                        size: 15,
                        color: colors.textMuted,
                      ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        choices[i].label,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 13,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      choices[i].isChannel
                          ? 'Channel'
                          : choices[i].isRole
                          ? 'Role'
                          : 'Member',
                      style: TextStyle(color: colors.textMuted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MentionComposeChoice {
  const _MentionComposeChoice({
    required this.id,
    required this.label,
    this.profile,
    this.isRole = false,
    this.isChannel = false,
  });

  final String id;
  final String label;
  final YapinProfile? profile;
  final bool isRole;
  final bool isChannel;
}

class _EmojiAutocompleteMenu extends StatelessWidget {
  const _EmojiAutocompleteMenu({
    required this.emojis,
    required this.selectedIndex,
    required this.onPick,
  });

  final List<_EmojiComposeChoice> emojis;
  final int selectedIndex;
  final ValueChanged<_EmojiComposeChoice> onPick;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return PikoPopoverSurface(
      margin: const EdgeInsets.only(bottom: 6),
      borderRadius: PikoRadii.md,
      padding: const EdgeInsets.all(6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var i = 0; i < emojis.length; i++)
            InkWell(
              borderRadius: BorderRadius.circular(7),
              mouseCursor: SystemMouseCursors.click,
              onTap: () => onPick(emojis[i]),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: i == selectedIndex
                      ? colors.activeItemBg
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Row(
                  children: <Widget>[
                    emojis[i].custom == null
                        ? Text(
                            emojis[i].value,
                            style: const TextStyle(fontSize: 21),
                          )
                        : _emojiImage(emojis[i].custom!, colors),
                    const SizedBox(width: 9),
                    Text(
                      ':${emojis[i].name}:',
                      style: TextStyle(color: colors.textPrimary, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _EmojiComposeChoice {
  const _EmojiComposeChoice({
    required this.name,
    required this.value,
    this.custom,
  });

  final String name;
  final String value;
  final YapinEmoji? custom;
}

Widget _emojiImage(YapinEmoji emoji, PikoColors colors) {
  final url = YapinMediaUrlBuilder.resolve('emojis', emoji.path);
  if (url == null) {
    return Icon(LucideIcons.smile, size: 20, color: colors.textMuted);
  }
  return PikoMediaImage(
    url: url,
    width: 23,
    height: 23,
    cacheWidth: 64,
    errorWidget: Icon(LucideIcons.smile, size: 20, color: colors.textMuted),
  );
}

class _AttachmentNameDialog extends StatefulWidget {
  const _AttachmentNameDialog({required this.name});

  final String name;

  @override
  State<_AttachmentNameDialog> createState() => _AttachmentNameDialogState();
}

class _AttachmentNameDialogState extends State<_AttachmentNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.name);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final name = _controller.text.trim();
    if (name.isEmpty) return;
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) => PikoDialog(
    title: 'Edit file name',
    subtitle: 'Choose the name people will see with this attachment.',
    content: PikoInput(
      label: 'File name',
      controller: _controller,
      maxLength: 255,
      autofocus: true,
      onSubmitted: (_) => _save(),
    ),
    actions: <Widget>[
      PikoButton(
        label: 'Cancel',
        variant: PikoButtonVariant.secondary,
        onPressed: () => Navigator.of(context).pop(),
      ),
      PikoButton(
        label: 'Save',
        onPressed: _controller.text.trim().isEmpty ? null : _save,
      ),
    ],
  );
}

class _StagedAttachmentChip extends StatefulWidget {
  const _StagedAttachmentChip({
    required this.file,
    required this.sizeLabel,
    required this.onRemove,
    required this.onRename,
  });

  final PickedLocalFile file;
  final String sizeLabel;
  final VoidCallback? onRemove;
  final VoidCallback? onRename;

  @override
  State<_StagedAttachmentChip> createState() => _StagedAttachmentChipState();
}

class _StagedAttachmentChipState extends State<_StagedAttachmentChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final file = widget.file;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Container(
        width: 200,
        decoration: BoxDecoration(
          color: colors.composerBg,
          borderRadius: BorderRadius.circular(PikoRadii.md),
          border: Border.all(color: colors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              width: 200,
              height: 142,
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  if (file.isImage)
                    Image.file(
                      File(file.path),
                      cacheWidth: 480,
                      cacheHeight: 360,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => _filePreview(colors, file),
                    )
                  else
                    _filePreview(colors, file),
                  Positioned(
                    top: 7,
                    right: 7,
                    child: AnimatedOpacity(
                      opacity: _hovered ? 1 : 0.72,
                      duration: const Duration(milliseconds: 120),
                      child: Container(
                        decoration: BoxDecoration(
                          color: colors.sidebarBg.withValues(alpha: 0.96),
                          border: Border.all(color: colors.border),
                          borderRadius: BorderRadius.circular(PikoRadii.sm),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            PikoIconButton(
                              icon: LucideIcons.pencil,
                              tooltip: 'Edit file name for ${file.name}',
                              size: 32,
                              iconSize: 15,
                              onPressed: widget.onRename,
                            ),
                            PikoIconButton(
                              icon: LucideIcons.trash2,
                              tooltip: 'Remove ${file.name}',
                              size: 32,
                              iconSize: 15,
                              onPressed: widget.onRemove,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    file.name,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.sizeLabel,
                    style: TextStyle(color: colors.textMuted, fontSize: 10.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filePreview(PikoColors colors, PickedLocalFile file) => Container(
    color: colors.sidebarBg,
    alignment: Alignment.center,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(
          file.mime.startsWith('audio/')
              ? LucideIcons.audioLines
              : file.mime.startsWith('video/')
              ? LucideIcons.video
              : LucideIcons.file,
          size: 34,
          color: colors.accent,
        ),
        const SizedBox(height: 8),
        Text(
          file.name.split('.').last.toUpperCase(),
          style: TextStyle(
            color: colors.textSecondary,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.7,
          ),
        ),
      ],
    ),
  );
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.plusButtonKey,
    required this.controller,
    required this.focusNode,
    required this.placeholder,
    required this.replyingTo,
    required this.editingMessage,
    required this.state,
    required this.canSend,
    this.sendRestrictionReason,
    required this.onOpenPlusMenu,
    required this.onChanged,
    required this.onCancelContext,
    required this.onSubmit,
    this.slashMenu,
    this.emojiSuggestions = const <_EmojiComposeChoice>[],
    this.emojiSelectedIndex = 0,
    this.onPickEmojiSuggestion,
    this.mentionSuggestions = const <_MentionComposeChoice>[],
    this.mentionSelectedIndex = 0,
    this.onPickMentionSuggestion,
    this.stagedFiles = const <PickedLocalFile>[],
    this.onRemoveStagedFile,
    this.onRenameStagedFile,
    this.isRecordingVoice = false,
    this.recordingSecs = 0,
    this.recordingBars = const <double>[],
    this.onStartVoice,
    this.onCancelVoice,
    this.onSendVoice,
    required this.onOpenMediaPicker,
  });

  final GlobalKey plusButtonKey;
  final TextEditingController controller;
  final FocusNode focusNode;
  final String placeholder;
  final YapinMessage? replyingTo;
  final YapinMessage? editingMessage;
  final WorkspaceState state;
  final bool canSend;
  final String? sendRestrictionReason;
  final Widget? slashMenu;
  final List<_EmojiComposeChoice> emojiSuggestions;
  final int emojiSelectedIndex;
  final ValueChanged<_EmojiComposeChoice>? onPickEmojiSuggestion;
  final List<_MentionComposeChoice> mentionSuggestions;
  final int mentionSelectedIndex;
  final ValueChanged<_MentionComposeChoice>? onPickMentionSuggestion;
  final VoidCallback onOpenPlusMenu;
  final ValueChanged<String> onChanged;
  final VoidCallback onCancelContext;
  final VoidCallback onSubmit;
  final List<PickedLocalFile> stagedFiles;
  final ValueChanged<int>? onRemoveStagedFile;
  final ValueChanged<int>? onRenameStagedFile;
  final bool isRecordingVoice;
  final double recordingSecs;
  final List<double> recordingBars;
  final VoidCallback? onStartVoice;
  final VoidCallback? onCancelVoice;
  final VoidCallback? onSendVoice;
  final ValueChanged<MediaPickerTab> onOpenMediaPicker;

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String _formatSecs(double s) {
    final total = s.isFinite && s > 0 ? s.round() : 0;
    return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final hasTopTray =
        replyingTo != null || editingMessage != null || stagedFiles.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (mentionSuggestions.isNotEmpty)
            _MentionAutocompleteMenu(
              choices: mentionSuggestions,
              selectedIndex: mentionSelectedIndex.clamp(
                0,
                mentionSuggestions.length - 1,
              ),
              onPick: onPickMentionSuggestion ?? (_) {},
            )
          else if (emojiSuggestions.isNotEmpty)
            _EmojiAutocompleteMenu(
              emojis: emojiSuggestions,
              selectedIndex: emojiSelectedIndex.clamp(
                0,
                emojiSuggestions.length - 1,
              ),
              onPick: onPickEmojiSuggestion ?? (_) {},
            )
          else
            ?slashMenu,
          if (stagedFiles.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: colors.sidebarBg,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(10),
                ),
                border: Border(
                  top: BorderSide(color: colors.border),
                  left: BorderSide(color: colors.border),
                  right: BorderSide(color: colors.border),
                ),
              ),
              child: Wrap(
                alignment: WrapAlignment.start,
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  for (var index = 0; index < stagedFiles.length; index++)
                    _StagedAttachmentChip(
                      file: stagedFiles[index],
                      sizeLabel: _formatBytes(stagedFiles[index].size),
                      onRename: onRenameStagedFile == null
                          ? null
                          : () => onRenameStagedFile!(index),
                      onRemove: onRemoveStagedFile == null
                          ? null
                          : () => onRemoveStagedFile!(index),
                    ),
                ],
              ),
            ),
          if (replyingTo != null || editingMessage != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: colors.sidebarBg,
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(stagedFiles.isNotEmpty ? 0 : 10),
                ),
                border: Border(
                  top: BorderSide(color: colors.border),
                  left: BorderSide(color: colors.border),
                  right: BorderSide(color: colors.border),
                ),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    editingMessage != null
                        ? LucideIcons.edit
                        : LucideIcons.reply,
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
                  PikoIconButton(
                    icon: LucideIcons.x,
                    tooltip: 'Cancel',
                    size: 22,
                    iconSize: 14,
                    onPressed: onCancelContext,
                  ),
                ],
              ),
            ),
          if (!canSend)
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: colors.composerBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.border),
              ),
              child: Text(
                sendRestrictionReason ?? 'You do not have permission to send messages in this channel.',
                style: TextStyle(color: colors.textMuted, fontSize: 12.5),
              ),
            )
          else
            Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: colors.composerBg,
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(hasTopTray ? 0 : 10),
                  bottom: const Radius.circular(10),
                ),
                border: Border.all(
                  color: isRecordingVoice ? colors.danger : colors.border,
                ),
              ),
              child: isRecordingVoice
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        const SizedBox(width: 6),
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: colors.danger,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _formatSecs(recordingSecs),
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 13,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SizedBox(
                            height: 26,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: <Widget>[
                                for (final level in recordingBars.take(36))
                                  Container(
                                    width: 3,
                                    height: 4 + (level * 20),
                                    margin: const EdgeInsets.only(left: 2),
                                    decoration: BoxDecoration(
                                      color: colors.danger.withValues(
                                        alpha: 0.85,
                                      ),
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        PikoIconButton(
                          icon: LucideIcons.trash2,
                          tooltip: 'Cancel recording',
                          danger: true,
                          size: 32,
                          iconSize: 18,
                          onPressed: onCancelVoice,
                        ),
                        const SizedBox(width: 4),
                        PikoIconButton(
                          icon: LucideIcons.send,
                          tooltip: 'Send voice message',
                          color: colors.accent,
                          size: 32,
                          iconSize: 18,
                          onPressed: onSendVoice,
                        ),
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: PikoIconButton(
                            key: plusButtonKey,
                            icon: LucideIcons.plus,
                            tooltip: 'More actions',
                            size: 32,
                            iconSize: 20,
                            onPressed: onOpenPlusMenu,
                          ),
                        ),
                        Expanded(
                          child: PikoInput(
                            controller: controller,
                            focusNode: focusNode,
                            minLines: 1,
                            maxLines: 5,
                            isDense: true,
                            borderless: true,
                            fontSize: 14,
                            textHeight: 1.35,
                            hintText: placeholder,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 10,
                            ),
                            onChanged: onChanged,
                          ),
                        ),
                        if (onStartVoice != null && editingMessage == null)
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: PikoIconButton(
                              icon: LucideIcons.mic,
                              tooltip: 'Record voice message',
                              shortcuts: <String>[
                                PikoShortcutLabels.primary,
                                PikoShortcutLabels.alternate,
                                'V',
                              ],
                              size: 32,
                              iconSize: 18,
                              onPressed: onStartVoice,
                            ),
                          ),
                        if (editingMessage != null)
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: PikoIconButton(
                              icon: LucideIcons.check,
                              tooltip: 'Save edit',
                              color: colors.accent,
                              size: 32,
                              iconSize: 18,
                              onPressed: onSubmit,
                            ),
                          )
                        else ...<Widget>[
                          const SizedBox(width: 4),
                          PikoIconButton(
                            icon: LucideIcons.film,
                            tooltip: 'GIFs',
                            shortcuts: <String>[
                              PikoShortcutLabels.primary,
                              'G',
                            ],
                            size: 32,
                            iconSize: 20,
                            onPressed: () =>
                                onOpenMediaPicker(MediaPickerTab.gifs),
                          ),
                          PikoIconButton(
                            icon: LucideIcons.star,
                            tooltip: 'Favorites',
                            shortcuts: <String>[
                              PikoShortcutLabels.primary,
                              '⇧',
                              'F',
                            ],
                            size: 32,
                            iconSize: 19,
                            onPressed: () =>
                                onOpenMediaPicker(MediaPickerTab.favorites),
                          ),
                          PikoIconButton(
                            icon: LucideIcons.stickyNote,
                            tooltip: 'Stickers',
                            shortcuts: <String>[
                              PikoShortcutLabels.primary,
                              'S',
                            ],
                            size: 32,
                            iconSize: 18,
                            onPressed: () =>
                                onOpenMediaPicker(MediaPickerTab.stickers),
                          ),
                          PikoIconButton(
                            icon: LucideIcons.smile,
                            tooltip: 'Emojis',
                            shortcuts: <String>[
                              PikoShortcutLabels.primary,
                              'E',
                            ],
                            size: 32,
                            iconSize: 19,
                            onPressed: () =>
                                onOpenMediaPicker(MediaPickerTab.emojis),
                          ),
                        ],
                      ],
                    ),
            ),
        ],
      ),
    );
  }
}

class _CreatePollDialog extends StatefulWidget {
  const _CreatePollDialog({required this.onSubmit});

  final Future<void> Function(String question, List<String> options, bool multi)
  onSubmit;

  @override
  State<_CreatePollDialog> createState() => _CreatePollDialogState();
}

class _CreatePollDialogState extends State<_CreatePollDialog> {
  final _question = TextEditingController();
  final _options = <TextEditingController>[
    TextEditingController(),
    TextEditingController(),
  ];
  bool _multi = false;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _question.dispose();
    for (final option in _options) {
      option.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final question = _question.text.trim();
    final options = _options
        .map((option) => option.text.trim())
        .where((option) => option.isNotEmpty)
        .toList();
    if (question.isEmpty) {
      setState(() => _error = 'Add a question to continue.');
      return;
    }
    if (options.length < 2) {
      setState(() => _error = 'Add at least two answer options.');
      return;
    }
    if (options.toSet().length != options.length) {
      setState(() => _error = 'Answer options must be unique.');
      return;
    }
    setState(() {
      _error = null;
      _submitting = true;
    });
    try {
      await widget.onSubmit(question, options, _multi);
      if (mounted) Navigator.of(context).pop();
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _error = 'Could not create poll: $error';
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return PikoDialog(
      title: 'Create a poll',
      subtitle: 'Ask a question and let members vote.',
      maxWidth: 460,
      onClose: _submitting ? null : () => Navigator.of(context).pop(),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PikoInput(
            label: 'Question',
            hintText: 'What do you want to ask?',
            controller: _question,
            autofocus: true,
            enabled: !_submitting,
            maxLength: 300,
            showCounter: true,
          ),
          const SizedBox(height: 12),
          Text(
            'Answers',
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          for (var index = 0; index < _options.length; index++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: PikoInput(
                controller: _options[index],
                enabled: !_submitting,
                maxLength: 100,
                hintText: 'Option ${index + 1}',
                suffix: _options.length > 2
                    ? Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: PikoIconButton(
                          icon: LucideIcons.x,
                          tooltip: 'Remove option ${index + 1}',
                          danger: true,
                          size: 24,
                          iconSize: 14,
                          onPressed: _submitting
                              ? null
                              : () => setState(() {
                                  _options.removeAt(index).dispose();
                                }),
                        ),
                      )
                    : null,
              ),
            ),
          if (_options.length < 10)
            PikoButton(
              label: 'Add option',
              icon: LucideIcons.plus,
              variant: PikoButtonVariant.secondary,
              size: PikoButtonSize.sm,
              expand: true,
              onPressed: _submitting
                  ? null
                  : () => setState(() => _options.add(TextEditingController())),
            ),
          const SizedBox(height: 8),
          Divider(height: 1, color: colors.border),
          const SizedBox(height: 6),
          PikoSettingTile(
            compact: true,
            title: 'Allow multiple answers',
            description: 'Voters can pick more than one option.',
            trailing: PikoSwitch(
              value: _multi,
              onChanged: _submitting
                  ? null
                  : (value) => setState(() => _multi = value),
            ),
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 10),
            PikoBanner(message: _error!, variant: PikoBannerVariant.danger),
          ],
        ],
      ),
      actions: <Widget>[
        PikoButton(
          label: 'Cancel',
          variant: PikoButtonVariant.ghost,
          size: PikoButtonSize.sm,
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
        ),
        PikoButton(
          label: _submitting ? 'Creating…' : 'Create poll',
          size: PikoButtonSize.sm,
          loading: _submitting,
          onPressed: _submitting ? null : _submit,
        ),
      ],
    );
  }
}
