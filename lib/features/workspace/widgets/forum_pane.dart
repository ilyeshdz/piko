import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/channel.dart';
import '../../../core/models/forum_post.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../ui/piko_ui.dart';
import '../workspace_controller.dart';
import 'message_formatters.dart';

class ForumPane extends ConsumerStatefulWidget {
  const ForumPane({super.key, required this.channel, this.onSettings});

  final YapinChannel channel;
  final VoidCallback? onSettings;

  @override
  ConsumerState<ForumPane> createState() => _ForumPaneState();
}

class _ForumPaneState extends ConsumerState<ForumPane> {
  final _tags = <String>{};
  var _sort = YapinForumSort.activity;
  var _query = '';
  var _loading = true;
  var _hasMore = false;
  var _gallery = true;
  var _request = 0;
  Timer? _debounce;
  Object? _error;
  List<YapinForumPost> _posts = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    _debounce?.cancel();
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(workspaceControllerProvider.notifier)
          .fetchForumPosts(
            widget.channel.id,
            sort: _sort,
            query: _query,
            tagIds: _tags.toList(),
            before: more ? _posts.lastOrNull : null,
          );
      if (!mounted || request != _request) return;
      setState(() {
        final previousIds = more
            ? _posts.map((post) => post.id).toSet()
            : <String>{};
        _posts = [
          if (more) ..._posts,
          ...result.where((post) => previousIds.add(post.id)),
        ];
        _hasMore = result.length == 25;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  void _search(String text) {
    _query = text;
    ++_request;
    _debounce?.cancel();
    setState(() => _loading = true);
    _debounce = Timer(const Duration(milliseconds: 260), _load);
  }

  void _compose() {
    final controller = ref.read(workspaceControllerProvider.notifier);
    showPikoDialog<void>(
      context: context,
      barrierLabel: 'New forum post',
      builder: (_) => _ForumPostDialog(
        channel: widget.channel,
        onSubmit: (title, content, tags) => controller.createThread(
          channelId: widget.channel.id,
          title: title,
          content: content,
          tagIds: tags,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(workspaceControllerProvider);
    final controller = ref.read(workspaceControllerProvider.notifier);
    final channel = widget.channel;
    final colors = context.pikoColors;
    return ColoredBox(
      color: colors.chatBg,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                PikoChannelIcon(channel: channel, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    channel.name ?? 'Forum',
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (state.hasPermission(
                      channel.serverId ?? '',
                      'manage_channels',
                    ) &&
                    widget.onSettings != null)
                  PikoIconButton(
                    icon: LucideIcons.settings,
                    tooltip: 'Channel settings',
                    onPressed: widget.onSettings,
                  ),
                PikoIconButton(
                  icon: LucideIcons.refreshCw,
                  tooltip: 'Refresh posts',
                  onPressed: _loading ? null : () => _load(),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: PikoInput(
                    prefixIcon: LucideIcons.search,
                    hintText: 'Search posts',
                    onChanged: _search,
                  ),
                ),
                if (state.canCreateForumPost(channel)) ...[
                  const SizedBox(width: 10),
                  PikoButton(
                    label: 'New post',
                    icon: LucideIcons.plus,
                    onPressed: _compose,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  SizedBox(
                    width: 154,
                    child: PikoDropdown<YapinForumSort>(
                      value: _sort,
                      items: YapinForumSort.values,
                      labelBuilder: (sort) => sort == YapinForumSort.activity
                          ? 'Recent activity'
                          : 'Newest',
                      onChanged: (sort) {
                        setState(() => _sort = sort);
                        _load();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  PikoIconButton(
                    icon: _gallery ? LucideIcons.list : LucideIcons.layoutGrid,
                    tooltip: _gallery ? 'List view' : 'Grid view',
                    onPressed: () => setState(() => _gallery = !_gallery),
                  ),
                  for (final tag in channel.forumTags)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 6),
                      child: PikoButton(
                        label: tag.name,
                        pill: true,
                        size: PikoButtonSize.sm,
                        variant: _tags.contains(tag.id)
                            ? PikoButtonVariant.primary
                            : PikoButtonVariant.secondary,
                        onPressed: () {
                          setState(() {
                            if (!_tags.add(tag.id)) _tags.remove(tag.id);
                          });
                          _load();
                        },
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_error != null) ...[
              PikoBanner(
                message: 'Could not load posts. $_error',
                variant: PikoBannerVariant.danger,
              ),
              Align(
                alignment: Alignment.centerRight,
                child: PikoButton(label: 'Retry', onPressed: () => _load()),
              ),
            ],
            Expanded(
              child: _posts.isEmpty
                  ? Center(
                      child: _loading
                          ? const PikoSpinner()
                          : Text(
                              _error != null
                                  ? 'Posts unavailable'
                                  : _query.trim().isNotEmpty || _tags.isNotEmpty
                                  ? 'No matching posts'
                                  : 'No posts yet',
                              style: TextStyle(color: colors.textMuted),
                            ),
                    )
                  : CustomScrollView(
                      slivers: [
                        SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: _gallery
                                    ? 385
                                    : double.infinity,
                                mainAxisExtent: _gallery ? 268 : 154,
                                mainAxisSpacing: 12,
                                crossAxisSpacing: 12,
                              ),
                          delegate: SliverChildBuilderDelegate((
                            context,
                            index,
                          ) {
                            final post = _posts[index];
                            final author =
                                state.profiles[post.authorId ??
                                    post.firstMessage?.authorId];
                            return _ForumPostCard(
                              post: post,
                              author: author?.effectiveName ?? 'Unknown author',
                              tags: channel.forumTags
                                  .where((tag) => post.tagIds.contains(tag.id))
                                  .map((tag) => tag.name)
                                  .toList(),
                              onOpen: () =>
                                  controller.openForumPost(channel, post),
                            );
                          }, childCount: _posts.length),
                        ),
                        if (_loading || _hasMore)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Center(
                                child: _loading
                                    ? const PikoSpinner()
                                    : PikoButton(
                                        label: 'Load more',
                                        onPressed: () => _load(more: true),
                                      ),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ForumPostCard extends StatelessWidget {
  const _ForumPostCard({
    required this.post,
    required this.author,
    required this.tags,
    required this.onOpen,
  });

  final YapinForumPost post;
  final String author;
  final List<String> tags;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final first = post.firstMessage;
    final image = first?.isImageAttachment == true
        ? YapinMediaUrlBuilder.resolve('attachments', first?.attachmentPath)
        : null;
    final radius = BorderRadius.circular(PikoRadii.lg);
    return Material(
      color: colors.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  Text(
                    formatMessageTimestamp(post.createdAt),
                    style: TextStyle(color: colors.textMuted, fontSize: 11),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                post.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 9),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(PikoRadii.sm),
                  child: ColoredBox(
                    color: colors.chatBg,
                    child: image != null
                        ? Image(
                            image: PikoImageCache.boundedNetworkProvider(
                              image,
                              maxWidth: 320,
                              maxHeight: 256,
                            ),
                            fit: BoxFit.cover,
                            filterQuality: FilterQuality.low,
                            errorBuilder: (_, _, _) => _preview(colors),
                          )
                        : _preview(colors),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    LucideIcons.messageCircle,
                    color: colors.textMuted,
                    size: 14,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '${post.replyCount}',
                    style: TextStyle(color: colors.textMuted, fontSize: 12),
                  ),
                  if (post.locked || post.closedAt != null) ...[
                    const SizedBox(width: 8),
                    Icon(
                      LucideIcons.lockKeyhole,
                      color: colors.textMuted,
                      size: 13,
                    ),
                  ],
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tags.join(' · '),
                      textAlign: TextAlign.end,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.textMuted, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _preview(PikoColors colors) => Padding(
    padding: const EdgeInsets.all(9),
    child: PikoRichText(
      text: post.firstMessage?.content ?? '',
      interactive: false,
      maxLines: 6,
      overflow: TextOverflow.ellipsis,
      baseStyle: TextStyle(
        color: colors.textSecondary,
        fontSize: 13,
        height: 1.4,
      ),
    ),
  );
}

class _ForumPostDialog extends StatefulWidget {
  const _ForumPostDialog({required this.channel, required this.onSubmit});
  final YapinChannel channel;
  final Future<String?> Function(String, String, List<String>) onSubmit;

  @override
  State<_ForumPostDialog> createState() => _ForumPostDialogState();
}

class _ForumPostDialogState extends State<_ForumPostDialog> {
  final _tags = <String>{};
  String _title = '', _content = '';
  String? _error;
  bool _saving = false;

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.onSubmit(_title, _content, _tags.toList());
    if (!mounted) return;
    if (error == null) {
      if (ModalRoute.of(context)?.isCurrent ?? false) {
        Navigator.of(context).pop();
      }
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => PikoDialog(
    title: 'New post',
    subtitle: widget.channel.name,
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          PikoBanner(message: _error!, variant: PikoBannerVariant.danger),
        PikoInput(
          label: 'Title',
          autofocus: true,
          maxLength: 100,
          enabled: !_saving,
          onChanged: (value) => setState(() => _title = value),
        ),
        const SizedBox(height: 12),
        PikoInput(
          label: 'Message',
          minLines: 4,
          maxLines: 8,
          maxLength: 4000,
          enabled: !_saving,
          onChanged: (value) => setState(() => _content = value),
        ),
        if (widget.channel.forumTags.isNotEmpty) ...[
          const SizedBox(height: 12),
          PikoSettingsField(
            label: widget.channel.requireForumTag ? 'Tags (required)' : 'Tags',
            stackControl: true,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final tag in widget.channel.forumTags)
                  PikoButton(
                    label: tag.name,
                    size: PikoButtonSize.sm,
                    pill: true,
                    variant: _tags.contains(tag.id)
                        ? PikoButtonVariant.primary
                        : PikoButtonVariant.secondary,
                    onPressed: _saving
                        ? null
                        : () => setState(() {
                            if (!_tags.add(tag.id)) _tags.remove(tag.id);
                          }),
                  ),
              ],
            ),
          ),
        ],
      ],
    ),
    actions: [
      PikoButton(
        label: 'Cancel',
        variant: PikoButtonVariant.secondary,
        onPressed: _saving ? null : () => Navigator.of(context).pop(),
      ),
      PikoButton(
        label: 'Post',
        loading: _saving,
        onPressed:
            _saving ||
                _title.trim().isEmpty ||
                _content.trim().isEmpty ||
                (widget.channel.requireForumTag && _tags.isEmpty)
            ? null
            : _submit,
      ),
    ],
  );
}
