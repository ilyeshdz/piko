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
import 'rich_text_renderer.dart';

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
  final void Function(String channelId, Offset position)? onChannelMentionInfoTap;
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
                                      if (embed.authorIconUrl != null) ...<Widget>[
                                        ClipOval(
                                          child: Image.network(
                                            embed.authorIconUrl!,
                                            width: 18,
                                            height: 18,
                                            cacheWidth: 64,
                                            cacheHeight: 64,
                                            fit: BoxFit.cover,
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
                                      onTap: embed.url != null && onLinkTap != null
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
                                          for (var i = 0;
                                              i < row.length;
                                              i++) ...<Widget>[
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
                              child: Image.network(
                                embed.thumbnailUrl!,
                                width: 68,
                                height: 68,
                                cacheWidth: 160,
                                cacheHeight: 160,
                                fit: BoxFit.cover,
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
                                child: Image.network(
                                  embed.footerIconUrl!,
                                  width: 14,
                                  height: 14,
                                  cacheWidth: 48,
                                  cacheHeight: 48,
                                  fit: BoxFit.cover,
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

/// Action rows of interactive bot component buttons.
class PikoComponentRows extends StatefulWidget {
  const PikoComponentRows({
    super.key,
    required this.messageId,
    required this.rows,
    required this.onPressButton,
    required this.onOpenLink,
  });

  final String messageId;
  final List<YapinComponentRow> rows;
  final Future<void> Function(String messageId, String customId) onPressButton;
  final ValueChanged<String> onOpenLink;

  @override
  State<PikoComponentRows> createState() => _PikoComponentRowsState();
}

class _PikoComponentRowsState extends State<PikoComponentRows> {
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
      if (mounted) {
        setState(() => _pending.remove(cid));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final row in widget.rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final btn in row.buttons)
                    PikoButton(
                      label: btn.emoji != null
                          ? '${btn.emoji} ${btn.label}'.trim()
                          : btn.label,
                      size: PikoButtonSize.sm,
                      variant: switch (btn.style) {
                        'primary' => PikoButtonVariant.primary,
                        'danger' => PikoButtonVariant.danger,
                        _ => PikoButtonVariant.secondary,
                      },
                      icon: btn.isLink ? Icons.open_in_new_rounded : null,
                      loading:
                          btn.customId != null && _pending.contains(btn.customId),
                      onPressed: btn.disabled ? null : () => _press(btn),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Interactive server invite card rendered for `yapin.gg/invite/<code>` links.
class PikoInviteCardView extends StatelessWidget {
  const PikoInviteCardView({
    super.key,
    required this.card,
    required this.onJoin,
  });

  final YapinInviteCard card;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final iconUrl = YapinMediaUrlBuilder.resolve('icons', card.iconPath);
    final initials = card.name.trim().isEmpty
        ? 'S'
        : card.name.trim().substring(0, 1).toUpperCase();

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.surfaceElevated,
          borderRadius: BorderRadius.circular(PikoRadii.lg),
          border: Border.all(color: colors.borderStrong),
        ),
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
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: colors.composerBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: iconUrl != null
                      ? Image.network(
                          iconUrl,
                          cacheWidth: 128,
                          cacheHeight: 128,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Center(
                            child: Text(
                              initials,
                              style: TextStyle(
                                color: colors.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        )
                      : Center(
                          child: Text(
                            initials,
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                        ),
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
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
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
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                PikoButton(
                  label: card.alreadyMember ? 'Joined' : 'Join',
                  size: PikoButtonSize.sm,
                  variant: card.alreadyMember
                      ? PikoButtonVariant.secondary
                      : PikoButtonVariant.primary,
                  onPressed: card.alreadyMember ? null : onJoin,
                ),
              ],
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
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.85),
      builder: (dlgCtx) => GestureDetector(
        onTap: () => Navigator.of(dlgCtx).pop(),
        onSecondaryTapDown: (d) =>
            _openImageMenu(dlgCtx, d.globalPosition, inLightbox: true),
        child: InteractiveViewer(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Image.network(imageUrl, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );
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
            icon: Icons.zoom_in_rounded,
            onTap: () => _openLightbox(context),
          ),
        if (onSaveImage != null)
          PikoMenuEntry(
            label: 'Save image…',
            icon: Icons.download_rounded,
            onTap: () => onSaveImage!(imageUrl, suggestedName: suggestedName),
          ),
        if (onOpenLink != null)
          PikoMenuEntry(
            label: 'Open in browser',
            icon: Icons.open_in_new_rounded,
            onTap: () => onOpenLink!(imageUrl),
          ),
        const PikoMenuEntry.divider(),
        PikoMenuEntry(
          label: 'Copy image URL',
          icon: Icons.link_rounded,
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
              child: Image.network(
                imageUrl,
                cacheWidth: 880,
                fit: BoxFit.contain,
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
