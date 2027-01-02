import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/channel.dart';
import '../../../core/models/emoji.dart';
import '../../../core/models/message.dart';
import '../../../core/models/profile.dart';
import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../ui/piko_ui.dart';
import 'message_formatters.dart';

/// Rich embed card with colored
/// left accent bar, inline field grid, thumbnail, full image, and footer.
class PikoEmbedCard extends StatelessWidget {
  const PikoEmbedCard({
    super.key,
    required this.embed,
    required this.profiles,
    required this.channels,
    required this.roles,
    required this.emojisById,
    this.onLinkTap,
    this.onUserMentionTap,
    this.onChannelMentionTap,
    this.onChannelMentionInfoTap,
    this.onRoleMentionTap,
    this.onSaveImage,
  });

  final YapinEmbed embed;
  final Map<String, YapinProfile> profiles;
  final List<YapinChannel> channels;
  final List<YapinRole> roles;
  final Map<String, YapinEmoji> emojisById;
  final ValueChanged<String>? onLinkTap;
  final void Function(String userId, Offset position)? onUserMentionTap;
  final ValueChanged<String>? onChannelMentionTap;
  final void Function(String channelId, Offset position)?
  onChannelMentionInfoTap;
  final void Function(String roleId, Offset position)? onRoleMentionTap;
  final Future<void> Function(String url, {String? suggestedName})? onSaveImage;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final barColor = parseHexColor(embed.color) ?? colors.accent;

    final fieldRows = <List<YapinEmbedField>>[];
    var currentRow = <YapinEmbedField>[];
    for (final field in embed.fields) {
      if (field.inline) {
        currentRow.add(field);
        if (currentRow.length == 3) {
          fieldRows.add(currentRow);
          currentRow = <YapinEmbedField>[];
        }
      } else {
        if (currentRow.isNotEmpty) {
          fieldRows.add(currentRow);
          currentRow = <YapinEmbedField>[];
        }
        fieldRows.add(<YapinEmbedField>[field]);
      }
    }
    if (currentRow.isNotEmpty) {
      fieldRows.add(currentRow);
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: Container(
        margin: const EdgeInsets.only(top: 6),
        decoration: BoxDecoration(
          color: colors.surfaceElevated,
          borderRadius: BorderRadius.circular(PikoRadii.md),
          border: Border.all(color: colors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Container(width: 4, color: barColor),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                if (embed.authorName != null &&
                                    embed.authorName!.isNotEmpty) ...<Widget>[
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      if (embed.authorIconUrl !=
                                          null) ...<Widget>[
                                        ClipOval(
                                          child: Image(
                                            image: PikoImageCache
                                                .boundedNetworkProvider(
                                                  embed.authorIconUrl!,
                                                  maxWidth: PikoImageCache
                                                      .quantize(64),
                                                  maxHeight: PikoImageCache
                                                      .quantize(64),
                                                ),
                                            width: 18,
                                            height: 18,
                                            fit: BoxFit.cover,
                                            filterQuality: FilterQuality.low,
                                            errorBuilder: (_, _, _) =>
                                                const SizedBox.shrink(),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                      ],
                                      Flexible(
                                        child: Text(
                                          embed.authorName!,
                                          style: TextStyle(
                                            color: colors.textPrimary,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                ],
                                if (embed.title != null &&
                                    embed.title!.isNotEmpty) ...<Widget>[
                                  MouseRegion(
                                    cursor: embed.url != null
                                        ? SystemMouseCursors.click
                                        : SystemMouseCursors.basic,
                                    child: GestureDetector(
                                      onTap:
                                          embed.url != null && onLinkTap != null
                                          ? () => onLinkTap!(embed.url!)
                                          : null,
                                      child: Text(
                                        embed.title!,
                                        style: TextStyle(
                                          color: embed.url != null
                                              ? barColor
                                              : colors.textPrimary,
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                ],
                                if (embed.description != null &&
                                    embed.description!.isNotEmpty)
                                  PikoRichText(
                                    text: embed.description!,
                                    profiles: profiles,
                                    channels: channels,
                                    roles: roles,
                                    emojisById: emojisById,
                                    baseStyle: TextStyle(
                                      color: colors.textSecondary,
                                      fontSize: 13,
                                      height: 1.38,
                                    ),
                                    onLinkTap: onLinkTap,
                                    onUserMentionTap: onUserMentionTap,
                                    onChannelMentionTap: onChannelMentionTap,
                                    onChannelMentionInfoTap:
                                        onChannelMentionInfoTap,
                                    onRoleMentionTap: onRoleMentionTap,
                                  ),
                                if (fieldRows.isNotEmpty) ...<Widget>[
                                  const SizedBox(height: 8),
                                  for (final row in fieldRows)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 7),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          for (
                                            var i = 0;
                                            i < row.length;
                                            i++
                                          ) ...<Widget>[
                                            if (i > 0)
                                              const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: <Widget>[
                                                  Text(
                                                    row[i].name,
                                                    style: TextStyle(
                                                      color: colors.textPrimary,
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  PikoRichText(
                                                    text: row[i].value,
                                                    profiles: profiles,
                                                    channels: channels,
                                                    roles: roles,
                                                    emojisById: emojisById,
                                                    baseStyle: TextStyle(
                                                      color:
                                                          colors.textSecondary,
                                                      fontSize: 12.5,
                                                      height: 1.35,
                                                    ),
                                                    onLinkTap: onLinkTap,
                                                    onUserMentionTap:
                                                        onUserMentionTap,
                                                    onChannelMentionTap:
                                                        onChannelMentionTap,
                                                    onChannelMentionInfoTap:
                                                        onChannelMentionInfoTap,
                                                    onRoleMentionTap:
                                                        onRoleMentionTap,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                ],
                              ],
                            ),
                          ),
                          if (embed.thumbnailUrl != null) ...<Widget>[
                            const SizedBox(width: 12),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(PikoRadii.sm),
                              child: Image(
                                image: PikoImageCache.boundedNetworkProvider(
                                  embed.thumbnailUrl!,
                                  maxWidth: PikoImageCache.quantize(160),
                                  maxHeight: PikoImageCache.quantize(160),
                                ),
                                width: 68,
                                height: 68,
                                fit: BoxFit.cover,
                                filterQuality: FilterQuality.low,
                                errorBuilder: (_, _, _) =>
                                    const SizedBox.shrink(),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (embed.imageUrl != null) ...<Widget>[
                        const SizedBox(height: 8),
                        PikoImagePreview(
                          imageUrl: embed.imageUrl!,
                          onSaveImage: onSaveImage,
                          onOpenLink: onLinkTap,
                        ),
                      ],
                      if (embed.footerText != null ||
                          embed.timestamp != null) ...<Widget>[
                        const SizedBox(height: 6),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (embed.footerIconUrl != null) ...<Widget>[
                              ClipOval(
                                child: Image(
                                  image: PikoImageCache.boundedNetworkProvider(
                                    embed.footerIconUrl!,
                                    maxWidth: PikoImageCache.quantize(48),
                                    maxHeight: PikoImageCache.quantize(48),
                                  ),
                                  width: 14,
                                  height: 14,
                                  fit: BoxFit.cover,
                                  filterQuality: FilterQuality.low,
                                  errorBuilder: (_, _, _) =>
                                      const SizedBox.shrink(),
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            Flexible(
                              child: Text(
                                <String>[
                                  if (embed.footerText != null &&
                                      embed.footerText!.isNotEmpty)
                                    embed.footerText!,
                                  if (embed.timestamp != null)
                                    formatMessageTimestamp(embed.timestamp!),
                                ].join(' · '),
                                style: TextStyle(
                                  color: colors.textMuted,
                                  fontSize: 11,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Unified component renderer supporting V1 action rows (`type: 1`) and
/// V2 container/section/display/media/separator layouts (`type: 17/9/10/12/14`).
class PikoComponentsView extends StatefulWidget {
  const PikoComponentsView({
    super.key,
    required this.messageId,
    required this.rawComponents,
    this.fallbackRows = const <YapinComponentRow>[],
    required this.onPressButton,
    required this.onOpenLink,
    this.profiles = const <String, YapinProfile>{},
    this.channels = const <YapinChannel>[],
    this.roles = const <YapinRole>[],
    this.emojisById = const <String, YapinEmoji>{},
    this.onUserMentionTap,
    this.onChannelMentionTap,
    this.onChannelMentionInfoTap,
    this.onRoleMentionTap,
    this.onSaveImage,
  });

  final String messageId;
  final List<Map<String, dynamic>> rawComponents;
  final List<YapinComponentRow> fallbackRows;
  final Future<void> Function(String messageId, String customId) onPressButton;
  final ValueChanged<String> onOpenLink;
  final Map<String, YapinProfile> profiles;
  final List<YapinChannel> channels;
  final List<YapinRole> roles;
  final Map<String, YapinEmoji> emojisById;
  final void Function(String userId, Offset position)? onUserMentionTap;
  final ValueChanged<String>? onChannelMentionTap;
  final void Function(String channelId, Offset position)?
  onChannelMentionInfoTap;
  final void Function(String roleId, Offset position)? onRoleMentionTap;
  final Future<void> Function(String url, {String? suggestedName})? onSaveImage;

  @override
  State<PikoComponentsView> createState() => _PikoComponentsViewState();
}

class _PikoComponentsViewState extends State<PikoComponentsView> {
  final Set<String> _pending = <String>{};

  Future<void> _press(YapinComponentButton button) async {
    if (button.isLink) {
      widget.onOpenLink(button.url!);
      return;
    }
    final cid = button.customId;
    if (cid == null || _pending.contains(cid)) return;
    setState(() => _pending.add(cid));
    try {
      await widget.onPressButton(widget.messageId, cid);
    } finally {
      if (mounted) setState(() => _pending.remove(cid));
    }
  }

  Widget _buildButton(YapinComponentButton btn) {
    return PikoButton(
      label: btn.emoji != null ? '${btn.emoji} ${btn.label}'.trim() : btn.label,
      size: PikoButtonSize.sm,
      variant: switch (btn.style) {
        'primary' => PikoButtonVariant.primary,
        'danger' => PikoButtonVariant.danger,
        _ => PikoButtonVariant.secondary,
      },
      icon: btn.isLink ? LucideIcons.externalLink : null,
      loading: btn.customId != null && _pending.contains(btn.customId),
      onPressed: btn.disabled ? null : () => _press(btn),
    );
  }

  Widget _buildRichText(String text, TextStyle? style) {
    return PikoRichText(
      text: text,
      profiles: widget.profiles,
      channels: widget.channels,
      roles: widget.roles,
      emojisById: widget.emojisById,
      baseStyle: style,
      onLinkTap: widget.onOpenLink,
      onUserMentionTap: widget.onUserMentionTap,
      onChannelMentionTap: widget.onChannelMentionTap,
      onChannelMentionInfoTap: widget.onChannelMentionInfoTap,
      onRoleMentionTap: widget.onRoleMentionTap,
    );
  }

  Widget? _buildNode(BuildContext context, Map<String, dynamic> node) {
    final colors = context.pikoColors;
    final type = node['type'];

    // Action row (type 1)
    if (type == 1 || type == 'action_row') {
      final children = node['components'];
      if (children is! List) return null;
      final widgets = <Widget>[];
      for (final c in children.whereType<Map>()) {
        final cmap = Map<String, dynamic>.from(c);
        final ct = cmap['type'];
        if (ct == 3 || ct == 'select') {
          final placeholder = (cmap['placeholder'] ?? 'Select an option…')
              .toString();
          widgets.add(
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: colors.composerBg,
                borderRadius: BorderRadius.circular(PikoRadii.sm),
                border: Border.all(color: colors.borderStrong),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    placeholder,
                    style: TextStyle(color: colors.textMuted, fontSize: 12),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    LucideIcons.chevronDown,
                    size: 14,
                    color: colors.textMuted,
                  ),
                ],
              ),
            ),
          );
        } else {
          final btn = YapinComponentButton.fromJson(cmap);
          if (btn.label.isNotEmpty || btn.emoji != null) {
            widgets.add(_buildButton(btn));
          }
        }
      }
      if (widgets.isEmpty) return null;
      return Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Wrap(spacing: 6, runSpacing: 6, children: widgets),
      );
    }

    // Standalone button (type 2)
    if (type == 2 || type == 'button') {
      final btn = YapinComponentButton.fromJson(node);
      if (btn.label.isEmpty && btn.emoji == null) return null;
      return _buildButton(btn);
    }

    // Text display (type 10)
    if (type == 10 || type == 'text_display') {
      final content = (node['content'] ?? '').toString();
      if (content.isEmpty) return null;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: _buildRichText(
          content,
          TextStyle(color: colors.textPrimary, fontSize: 13.5, height: 1.38),
        ),
      );
    }

    // Separator (type 14)
    if (type == 14 || type == 'separator') {
      final divider = node['divider'] != false;
      final spacing = node['spacing'] == 2 ? 10.0 : 6.0;
      return Padding(
        padding: EdgeInsets.symmetric(vertical: spacing),
        child: divider
            ? Divider(height: 1, color: colors.borderStrong)
            : const SizedBox.shrink(),
      );
    }

    // Media gallery (type 12)
    if (type == 12 || type == 'media_gallery') {
      final items = node['items'];
      if (items is! List || items.isEmpty) return null;
      final urls = <String>[];
      for (final it in items.whereType<Map>()) {
        final media = it['media'] is Map ? it['media'] as Map : it;
        final url = media['url'] ?? media['proxy_url'];
        if (url is String && url.isNotEmpty) urls.add(url);
      }
      if (urls.isEmpty) return null;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: <Widget>[
            for (final url in urls.take(4))
              PikoImagePreview(
                imageUrl: url,
                maxWidth: urls.length == 1 ? 420 : 200,
                maxHeight: urls.length == 1 ? 260 : 160,
                onSaveImage: widget.onSaveImage,
                onOpenLink: widget.onOpenLink,
              ),
          ],
        ),
      );
    }

    // Section (type 9) with text blocks + optional accessory
    if (type == 9 || type == 'section') {
      final inner = node['components'] is List
          ? (node['components'] as List)
                .whereType<Map>()
                .map((c) => _buildNode(context, Map<String, dynamic>.from(c)))
                .whereType<Widget>()
                .toList()
          : const <Widget>[];
      final accessory = node['accessory'] is Map
          ? Map<String, dynamic>.from(node['accessory'] as Map)
          : null;
      Widget? accWidget;
      if (accessory != null) {
        final at = accessory['type'];
        if (at == 11 || at == 'thumbnail') {
          final media = accessory['media'] is Map
              ? accessory['media'] as Map
              : accessory;
          final url = media['url'] ?? media['proxy_url'];
          if (url is String && url.isNotEmpty) {
            accWidget = ClipRRect(
              borderRadius: BorderRadius.circular(PikoRadii.sm),
              child: Image(
                image: PikoImageCache.boundedNetworkProvider(
                  url,
                  maxWidth: PikoImageCache.quantize(160),
                  maxHeight: PikoImageCache.quantize(160),
                ),
                width: 64,
                height: 64,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.low,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            );
          }
        } else {
          final btn = YapinComponentButton.fromJson(accessory);
          if (btn.label.isNotEmpty || btn.emoji != null) {
            accWidget = _buildButton(btn);
          }
        }
      }
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: inner,
              ),
            ),
            if (accWidget != null) ...<Widget>[
              const SizedBox(width: 12),
              accWidget,
            ],
          ],
        ),
      );
    }

    // Container (type 17)
    if (type == 17 || type == 'container') {
      final rawColor = node['accent_color'];
      final accent = rawColor is int
          ? Color(0xFF000000 | (rawColor & 0xFFFFFF))
          : (rawColor is String ? parseHexColor(rawColor) : null);
      final inner = node['components'] is List
          ? (node['components'] as List)
                .whereType<Map>()
                .map((c) => _buildNode(context, Map<String, dynamic>.from(c)))
                .whereType<Widget>()
                .toList()
          : const <Widget>[];
      if (inner.isEmpty) return null;
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Container(
          margin: const EdgeInsets.only(top: 4, bottom: 4),
          decoration: BoxDecoration(
            color: colors.surfaceElevated,
            borderRadius: BorderRadius.circular(PikoRadii.md),
            border: Border.all(color: colors.borderStrong),
          ),
          clipBehavior: Clip.antiAlias,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (accent != null) Container(width: 4, color: accent),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: inner,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.rawComponents.isEmpty && widget.fallbackRows.isEmpty) {
      return const SizedBox.shrink();
    }
    final nodes = widget.rawComponents.isNotEmpty
        ? widget.rawComponents
              .map((c) => _buildNode(context, c))
              .whereType<Widget>()
              .toList()
        : <Widget>[
            for (final row in widget.fallbackRows)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final btn in row.buttons) _buildButton(btn),
                  ],
                ),
              ),
          ];
    if (nodes.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: nodes,
      ),
    );
  }
}

/// Ephemeral/follow-up bot interaction reply card ("Only you can see this").
class PikoEphemeralReplyCard extends StatelessWidget {
  const PikoEphemeralReplyCard({
    super.key,
    required this.reply,
    required this.onDismiss,
    required this.onPressButton,
    required this.onOpenLink,
    this.profiles = const <String, YapinProfile>{},
    this.channels = const <YapinChannel>[],
    this.roles = const <YapinRole>[],
    this.emojisById = const <String, YapinEmoji>{},
    this.onUserMentionTap,
    this.onChannelMentionTap,
    this.onChannelMentionInfoTap,
    this.onRoleMentionTap,
    this.onSaveImage,
  });

  final YapinInteractionReply reply;
  final VoidCallback onDismiss;
  final Future<void> Function(String messageId, String customId) onPressButton;
  final ValueChanged<String> onOpenLink;
  final Map<String, YapinProfile> profiles;
  final List<YapinChannel> channels;
  final List<YapinRole> roles;
  final Map<String, YapinEmoji> emojisById;
  final void Function(String userId, Offset position)? onUserMentionTap;
  final ValueChanged<String>? onChannelMentionTap;
  final void Function(String channelId, Offset position)?
  onChannelMentionInfoTap;
  final void Function(String roleId, Offset position)? onRoleMentionTap;
  final Future<void> Function(String url, {String? suggestedName})? onSaveImage;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: colors.accentSoft.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(PikoRadii.md),
          border: Border.all(color: colors.accent.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(LucideIcons.eyeOff, size: 13, color: colors.accent),
                const SizedBox(width: 5),
                Text(
                  reply.botName != null && reply.botName!.isNotEmpty
                      ? '${reply.botName} · Only you can see this'
                      : 'Only you can see this',
                  style: TextStyle(
                    color: colors.accent,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                PikoButton(
                  label: 'Dismiss',
                  variant: PikoButtonVariant.ghost,
                  size: PikoButtonSize.sm,
                  onPressed: onDismiss,
                ),
              ],
            ),
            if (reply.content.isNotEmpty) ...<Widget>[
              const SizedBox(height: 5),
              PikoRichText(
                text: reply.content,
                profiles: profiles,
                channels: channels,
                roles: roles,
                emojisById: emojisById,
                baseStyle: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 13,
                  height: 1.35,
                ),
                onLinkTap: onOpenLink,
                onUserMentionTap: onUserMentionTap,
                onChannelMentionTap: onChannelMentionTap,
                onChannelMentionInfoTap: onChannelMentionInfoTap,
                onRoleMentionTap: onRoleMentionTap,
              ),
            ],
            for (final embed in reply.embeds)
              PikoEmbedCard(
                embed: embed,
                profiles: profiles,
                channels: channels,
                roles: roles,
                emojisById: emojisById,
                onLinkTap: onOpenLink,
                onUserMentionTap: onUserMentionTap,
                onChannelMentionTap: onChannelMentionTap,
                onChannelMentionInfoTap: onChannelMentionInfoTap,
                onRoleMentionTap: onRoleMentionTap,
                onSaveImage: onSaveImage,
              ),
            if (reply.rawComponents.isNotEmpty)
              PikoComponentsView(
                messageId: reply.id,
                rawComponents: reply.rawComponents,
                onPressButton: onPressButton,
                onOpenLink: onOpenLink,
                profiles: profiles,
                channels: channels,
                roles: roles,
                emojisById: emojisById,
                onUserMentionTap: onUserMentionTap,
                onChannelMentionTap: onChannelMentionTap,
                onChannelMentionInfoTap: onChannelMentionInfoTap,
                onRoleMentionTap: onRoleMentionTap,
                onSaveImage: onSaveImage,
              ),
          ],
        ),
      ),
    );
  }
}

/// Interactive poll card with animated vote distribution bars.
class PikoPollCard extends StatelessWidget {
  const PikoPollCard({super.key, required this.poll, required this.onVote});

  final YapinPoll poll;
  final ValueChanged<List<String>> onVote;

  void _toggleOption(YapinPollOption opt) {
    if (poll.isClosed) return;
    if (poll.multi) {
      final selected = poll.options
          .where((o) => o.mine)
          .map((o) => o.id)
          .toSet();
      if (!selected.add(opt.id)) selected.remove(opt.id);
      onVote(selected.toList());
    } else {
      onVote(opt.mine ? const <String>[] : <String>[opt.id]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final total = poll.totalVotes;
    final closed = poll.isClosed;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.surfaceElevated,
          borderRadius: BorderRadius.circular(PikoRadii.md),
          border: Border.all(color: colors.borderStrong),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    poll.question,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                if (poll.quiz)
                  PikoBadgePill(
                    label: 'QUIZ',
                    backgroundColor: colors.accentSoft,
                    foregroundColor: colors.accent,
                    compact: true,
                  )
                else if (poll.multi)
                  PikoBadgePill(
                    label: 'MULTI',
                    backgroundColor: colors.composerBg,
                    foregroundColor: colors.textMuted,
                    borderColor: colors.border,
                    compact: true,
                  ),
                if (closed) ...<Widget>[
                  const SizedBox(width: 4),
                  PikoBadgePill(
                    label: 'CLOSED',
                    backgroundColor: colors.danger.withValues(alpha: 0.16),
                    foregroundColor: colors.danger,
                    compact: true,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            for (final opt in poll.options) ...<Widget>[
              Builder(
                builder: (_) {
                  final frac = total > 0 ? opt.votes / total : 0.0;
                  final pct = (frac * 100).round();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(PikoRadii.sm),
                      onTap: closed ? null : () => _toggleOption(opt),
                      child: Container(
                        decoration: BoxDecoration(
                          color: colors.composerBg,
                          borderRadius: BorderRadius.circular(PikoRadii.sm),
                          border: Border.all(
                            color: opt.mine ? colors.accent : colors.border,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          children: <Widget>[
                            Positioned.fill(
                              child: FractionallySizedBox(
                                alignment: Alignment.centerLeft,
                                widthFactor: frac.clamp(0.0, 1.0),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 220),
                                  color: opt.mine
                                      ? colors.accent.withValues(alpha: 0.25)
                                      : colors.textMuted.withValues(
                                          alpha: 0.12,
                                        ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              child: Row(
                                children: <Widget>[
                                  Icon(
                                    opt.mine
                                        ? (poll.multi
                                              ? LucideIcons.squareCheck
                                              : LucideIcons.checkCircle)
                                        : (poll.multi
                                              ? LucideIcons.square
                                              : LucideIcons.circle),
                                    size: 16,
                                    color: opt.mine
                                        ? colors.accent
                                        : colors.textMuted,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      opt.emoji != null
                                          ? '${opt.emoji} ${opt.text}'
                                          : opt.text,
                                      style: TextStyle(
                                        color: colors.textPrimary,
                                        fontSize: 12.5,
                                        fontWeight: opt.mine
                                            ? FontWeight.w600
                                            : FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '$pct% (${opt.votes})',
                                    style: TextStyle(
                                      color: opt.mine
                                          ? colors.textPrimary
                                          : colors.textMuted,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
            const SizedBox(height: 2),
            Text(
              '$total vote${total == 1 ? '' : 's'}'
              '${poll.anonymous ? ' · Anonymous' : ''}'
              '${closed ? ' · Ended' : (poll.closesAt != null ? ' · Closes ${formatMessageTimestamp(poll.closesAt!)}' : '')}',
              style: TextStyle(color: colors.textMuted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

/// Downloadable non-image file attachment card.
class PikoFileAttachmentCard extends StatelessWidget {
  const PikoFileAttachmentCard({
    super.key,
    required this.name,
    required this.url,
    this.sizeBytes,
    this.onSave,
    this.onOpenLink,
  });

  final String name;
  final String? url;
  final int? sizeBytes;
  final Future<void> Function(String url, {String? suggestedName})? onSave;
  final ValueChanged<String>? onOpenLink;

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: colors.surfaceElevated,
          borderRadius: BorderRadius.circular(PikoRadii.md),
          border: Border.all(color: colors.borderStrong),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: colors.accentSoft,
                borderRadius: BorderRadius.circular(PikoRadii.sm),
              ),
              child: Icon(LucideIcons.file, size: 18, color: colors.accent),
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
                  if (sizeBytes != null && sizeBytes! > 0)
                    Text(
                      _formatSize(sizeBytes!),
                      style: TextStyle(color: colors.textMuted, fontSize: 11),
                    ),
                ],
              ),
            ),
            if (url != null) ...<Widget>[
              const SizedBox(width: 8),
              PikoIconButton(
                icon: LucideIcons.download,
                tooltip: 'Save file',
                size: 28,
                iconSize: 16,
                onPressed: () {
                  if (onSave != null) {
                    onSave!(url!, suggestedName: name);
                  } else {
                    onOpenLink?.call(url!);
                  }
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Interactive server invite card rendered for `yapin.gg/invite/<code>` links,
/// featuring optional banner image, larger icon, created date, and large join button.
class PikoInviteCardView extends StatelessWidget {
  const PikoInviteCardView({
    super.key,
    required this.card,
    required this.onJoin,
  });

  final YapinInviteCard card;
  final VoidCallback onJoin;

  String _formatCreated(DateTime dt) {
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final l = dt.toLocal();
    return 'Created ${months[l.month - 1]} ${l.year}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final iconUrl = YapinMediaUrlBuilder.resolve('icons', card.iconPath);
    final bannerUrl = YapinMediaUrlBuilder.resolve('banners', card.bannerPath);
    final initials = card.name.trim().isEmpty
        ? 'S'
        : card.name.trim().substring(0, 1).toUpperCase();

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Container(
        margin: const EdgeInsets.only(top: 6),
        decoration: BoxDecoration(
          color: colors.surfaceElevated,
          borderRadius: BorderRadius.circular(PikoRadii.lg),
          border: Border.all(color: colors.borderStrong),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (bannerUrl != null)
              SizedBox(
                height: 96,
                child: Image(
                  image: PikoImageCache.boundedNetworkProvider(
                    bannerUrl,
                    maxWidth: 384,
                    maxHeight: 128,
                  ),
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.low,
                  alignment: Alignment(
                    card.bannerX.clamp(-1.0, 1.0),
                    card.bannerY.clamp(-1.0, 1.0),
                  ),
                  errorBuilder: (_, _, _) =>
                      Container(color: colors.composerBg),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'YOU\'VE BEEN INVITED TO JOIN A SERVER',
                    style: TextStyle(
                      color: colors.textMuted,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      PikoServerIcon(
                        initials: initials,
                        imageUrl: iconUrl,
                        size: 52,
                        borderRadius: 14,
                        fontSize: 18,
                        backgroundColor: colors.composerBg,
                        borderColor: colors.border,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                if (card.partner) ...<Widget>[
                                  const PartnerHomeBadge(size: 14),
                                  const SizedBox(width: 5),
                                ],
                                Flexible(
                                  child: Text(
                                    card.name,
                                    style: TextStyle(
                                      color: colors.textPrimary,
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 10,
                              runSpacing: 2,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: <Widget>[
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Container(
                                      width: 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                        color: colors.online,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${card.onlineCount} Online',
                                      style: TextStyle(
                                        color: colors.textMuted,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Container(
                                      width: 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                        color: colors.offline,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${card.memberCount} Members',
                                      style: TextStyle(
                                        color: colors.textMuted,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                                if (card.createdAt != null)
                                  Text(
                                    _formatCreated(card.createdAt!),
                                    style: TextStyle(
                                      color: colors.textMuted,
                                      fontSize: 11.5,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  PikoButton(
                    label: card.alreadyMember ? 'Joined' : 'Join Server',
                    size: PikoButtonSize.md,
                    expand: true,
                    variant: card.alreadyMember
                        ? PikoButtonVariant.secondary
                        : PikoButtonVariant.primary,
                    onPressed: card.alreadyMember ? null : onJoin,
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

/// Inline image preview with click-to-zoom lightbox dialog and right-click
/// actions (`View full size`, `Save image…`, `Open in browser`, `Copy image URL`).
class PikoImagePreview extends StatelessWidget {
  const PikoImagePreview({
    super.key,
    required this.imageUrl,
    this.suggestedName,
    this.onSaveImage,
    this.onOpenLink,
    this.maxWidth = 440,
    this.maxHeight = 320,
  });

  final String imageUrl;
  final String? suggestedName;
  final Future<void> Function(String url, {String? suggestedName})? onSaveImage;
  final ValueChanged<String>? onOpenLink;
  final double maxWidth;
  final double maxHeight;

  void _openLightbox(BuildContext context) {
    ImageProvider<Object>? lightboxProvider;
    showPikoDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.85),
      barrierLabel: 'Close image preview',
      builder: (dlgCtx) {
        final size = MediaQuery.sizeOf(dlgCtx);
        final dpr = MediaQuery.devicePixelRatioOf(dlgCtx);
        final maxW = (size.width * dpr).round().clamp(512, 1600);
        final maxH = (size.height * dpr).round().clamp(512, 1200);
        final provider = lightboxProvider ??=
            PikoImageCache.boundedNetworkProvider(
              imageUrl,
              maxWidth: maxW,
              maxHeight: maxH,
            );
        return Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                onTap: () => Navigator.of(dlgCtx).pop(),
                onSecondaryTapDown: (d) =>
                    _openImageMenu(dlgCtx, d.globalPosition, inLightbox: true),
                child: InteractiveViewer(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Image(
                        image: provider,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 20,
              right: 20,
              child: PikoIconButton(
                icon: LucideIcons.x,
                tooltip: 'Close',
                shortcuts: const <String>['ESC'],
                color: Colors.white,
                tooltipDirection: PikoTooltipDirection.bottom,
                onPressed: () => Navigator.of(dlgCtx).pop(),
              ),
            ),
          ],
        );
      },
    ).whenComplete(() {
      final provider = lightboxProvider;
      if (provider != null) {
        provider.evict();
      }
      PikoImageCache.scheduleTrimKeepAlive();
    });
  }

  void _openImageMenu(
    BuildContext context,
    Offset pos, {
    bool inLightbox = false,
  }) {
    showPikoPopoverMenu(
      context: context,
      position: pos,
      width: 210,
      entries: <PikoMenuEntry>[
        if (!inLightbox)
          PikoMenuEntry(
            label: 'View full size',
            icon: LucideIcons.zoomIn,
            onTap: () => _openLightbox(context),
          ),
        if (onSaveImage != null)
          PikoMenuEntry(
            label: 'Save image…',
            icon: LucideIcons.download,
            onTap: () => onSaveImage!(imageUrl, suggestedName: suggestedName),
          ),
        if (onOpenLink != null)
          PikoMenuEntry(
            label: 'Open in browser',
            icon: LucideIcons.externalLink,
            onTap: () => onOpenLink!(imageUrl),
          ),
        const PikoMenuEntry.divider(),
        PikoMenuEntry(
          label: 'Copy image URL',
          icon: LucideIcons.link,
          onTap: () => Clipboard.setData(ClipboardData(text: imageUrl)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return MouseRegion(
      cursor: SystemMouseCursors.zoomIn,
      child: GestureDetector(
        onTap: () => _openLightbox(context),
        onSecondaryTapDown: (d) => _openImageMenu(context, d.globalPosition),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(PikoRadii.md),
            child: Container(
              color: colors.railBg,
              child: Image(
                image: PikoImageCache.previewProvider(
                  imageUrl,
                  displayWidth: maxWidth,
                  displayHeight: maxHeight,
                  maxLongEdge: 320,
                ),
                fit: BoxFit.contain,
                filterQuality: FilterQuality.low,
                errorBuilder: (_, _, _) => Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(
                    'Image unavailable',
                    style: TextStyle(color: colors.textMuted, fontSize: 12),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
