import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/channel.dart';
import '../../../core/models/emoji.dart';
import '../../../core/models/media_picker.dart';
import '../../../core/models/profile.dart';
import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../ui/piko_ui.dart';
import 'message_formatters.dart';

final RegExp _inviteLinkRegex = RegExp(
  r'https?://(?:www\.)?yapin\.gg/invite/([A-Za-z0-9_-]+)',
  caseSensitive: false,
);

List<String> extractInviteCodes(String text) {
  return _inviteLinkRegex
      .allMatches(text)
      .map((m) => m.group(1)!)
      .toSet()
      .toList();
}

List<String> extractMentionedUserIds(String text) {
  final re = RegExp(r'<@!?([0-9a-fA-F-]{36})>');
  return re.allMatches(text).map((m) => m.group(1)!).toSet().toList();
}

List<String> extractCustomEmojiIds(String text) {
  final re = RegExp(r'<a?:[A-Za-z0-9_]+:([0-9a-fA-F-]{36})>');
  return re.allMatches(text).map((m) => m.group(1)!).toSet().toList();
}

List<String> extractStickerIds(String text) {
  final re = RegExp(r'<sticker:([0-9a-fA-F-]{36})>', caseSensitive: false);
  return re.allMatches(text).map((match) => match.group(1)!).toSet().toList();
}

/// Renders Yapin' Markdown, mention pills (`@user`,
/// `#channel`, `@role`, `@everyone`, `@here`), custom inline emojis
/// (`<:name:id>`), code blocks, and clickable URLs.
class PikoRichText extends StatelessWidget {
  const PikoRichText({
    super.key,
    required this.text,
    this.profiles = const <String, YapinProfile>{},
    this.channels = const <YapinChannel>[],
    this.roles = const <YapinRole>[],
    this.emojisById = const <String, YapinEmoji>{},
    this.stickersById = const <String, YapinSticker>{},
    this.baseStyle,
    this.maxLines,
    this.overflow = TextOverflow.clip,
    this.selectable = false,
    this.onUserMentionTap,
    this.onChannelMentionTap,
    this.onChannelMentionInfoTap,
    this.onRoleMentionTap,
    this.onLinkTap,
  });

  final String text;
  final Map<String, YapinProfile> profiles;
  final List<YapinChannel> channels;
  final List<YapinRole> roles;
  final Map<String, YapinEmoji> emojisById;
  final Map<String, YapinSticker> stickersById;
  final TextStyle? baseStyle;
  final int? maxLines;
  final TextOverflow overflow;
  final bool selectable;
  final void Function(String userId, Offset position)? onUserMentionTap;
  final ValueChanged<String>? onChannelMentionTap;
  final void Function(String channelId, Offset position)?
  onChannelMentionInfoTap;
  final void Function(String roleId, Offset position)? onRoleMentionTap;
  final ValueChanged<String>? onLinkTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final effectiveBase =
        baseStyle ??
        TextStyle(color: colors.textPrimary, fontSize: 14, height: 1.38);

    if (text.contains('```')) {
      return _buildWithCodeBlocks(context, effectiveBase);
    }

    final lines = text.split('\n');
    if (lines.length == 1) {
      return _buildInlineText(context, lines.first, effectiveBase);
    }

    final widgets = <Widget>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.startsWith('### ')) {
        widgets.add(
          _buildInlineText(
            context,
            line.substring(4),
            effectiveBase.copyWith(
              fontSize: (effectiveBase.fontSize ?? 14) + 1.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        );
      } else if (line.startsWith('## ')) {
        widgets.add(
          _buildInlineText(
            context,
            line.substring(3),
            effectiveBase.copyWith(
              fontSize: (effectiveBase.fontSize ?? 14) + 3,
              fontWeight: FontWeight.w800,
            ),
          ),
        );
      } else if (line.startsWith('# ')) {
        widgets.add(
          _buildInlineText(
            context,
            line.substring(2),
            effectiveBase.copyWith(
              fontSize: (effectiveBase.fontSize ?? 14) + 4.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        );
      } else if (line.startsWith('- ') || line.startsWith('• ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('• ', style: effectiveBase),
                Expanded(
                  child: _buildInlineText(
                    context,
                    line.substring(2),
                    effectiveBase,
                  ),
                ),
              ],
            ),
          ),
        );
      } else if (line.isEmpty) {
        widgets.add(const SizedBox(height: 5));
      } else {
        widgets.add(_buildInlineText(context, line, effectiveBase));
      }
      if (i < lines.length - 1 && line.isNotEmpty) {
        widgets.add(const SizedBox(height: 2));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: widgets,
    );
  }

  Widget _buildWithCodeBlocks(BuildContext context, TextStyle effectiveBase) {
    final colors = context.pikoColors;
    final parts = text.split('```');
    final widgets = <Widget>[];
    for (var i = 0; i < parts.length; i++) {
      final chunk = parts[i];
      if (chunk.isEmpty) continue;
      if (i.isOdd) {
        final newline = chunk.indexOf('\n');
        final code =
            newline != -1 && chunk.substring(0, newline).trim().length <= 16
            ? chunk.substring(newline + 1)
            : chunk;
        widgets.add(
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.railBg,
              borderRadius: BorderRadius.circular(PikoRadii.sm),
              border: Border.all(color: colors.border),
            ),
            child: SelectableText(
              code.trimRight(),
              style: TextStyle(
                color: colors.textPrimary,
                fontFamily: 'monospace',
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ),
        );
      } else {
        final trimmed = chunk.replaceAll(RegExp(r'^\n|\n$'), '');
        if (trimmed.isNotEmpty) {
          widgets.add(
            PikoRichText(
              text: trimmed,
              profiles: profiles,
              channels: channels,
              roles: roles,
              emojisById: emojisById,
              baseStyle: effectiveBase,
              selectable: selectable,
              onUserMentionTap: onUserMentionTap,
              onChannelMentionTap: onChannelMentionTap,
              onChannelMentionInfoTap: onChannelMentionInfoTap,
              onRoleMentionTap: onRoleMentionTap,
              onLinkTap: onLinkTap,
            ),
          );
        }
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: widgets,
    );
  }

  Widget _buildInlineText(
    BuildContext context,
    String source,
    TextStyle effectiveBase,
  ) {
    final spans = _parseInlineSpans(context, source, effectiveBase);
    final span = TextSpan(children: spans, style: effectiveBase);
    if (selectable) {
      return SelectableText.rich(span, maxLines: maxLines);
    }
    return Text.rich(span, maxLines: maxLines, overflow: overflow);
  }

  static final RegExp _tokenRegex = RegExp(
    r'(`[^`]+`)'
    r'|(<@!?([0-9a-fA-F-]{36})>)'
    r'|(<#([0-9a-fA-F-]{36})>)'
    r'|(<@&([0-9a-fA-F-]{36})>)'
    r'|(<a?:([A-Za-z0-9_]+):([0-9a-fA-F-]{36})>)'
    r'|(\[([^\]]+)\]\((https?://[^\s)]+)\))'
    r'|(https?://[^\s<>)\]]+)'
    r'|(\*\*[^*]+\*\*)'
    r'|(~~[^~]+~~)'
    r'|(\*[^*\s][^*]*\*)'
    r'|(@everyone\b|@here\b)'
    r'|(<sticker:([0-9a-fA-F-]{36})>)',
  );

  List<InlineSpan> _parseInlineSpans(
    BuildContext context,
    String source,
    TextStyle effectiveBase,
  ) {
    final colors = context.pikoColors;
    final spans = <InlineSpan>[];
    var cursor = 0;

    for (final match in _tokenRegex.allMatches(source)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(
            text: source.substring(cursor, match.start),
            style: effectiveBase,
          ),
        );
      }

      if (match.group(1) != null) {
        // Inline code
        final raw = match.group(1)!;
        spans.add(
          TextSpan(
            text: raw.substring(1, raw.length - 1),
            style: effectiveBase.copyWith(
              fontFamily: 'monospace',
              fontSize: (effectiveBase.fontSize ?? 14) - 1.5,
              backgroundColor: colors.codePillBg,
            ),
          ),
        );
      } else if (match.group(3) != null) {
        // User mention <@uuid>
        final uid = match.group(3)!;
        final profile = profiles[uid];
        final label = '@${profile?.effectiveName ?? 'unknown'}';
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: _MentionPill(
              label: label,
              color: colors.accent,
              onTapDown: onUserMentionTap != null
                  ? (pos) => onUserMentionTap!(uid, pos)
                  : null,
            ),
          ),
        );
      } else if (match.group(5) != null) {
        // Channel mention <#uuid>
        final cid = match.group(5)!;
        final ch = channels.where((c) => c.id == cid).firstOrNull;
        final label = '#${ch?.name ?? 'channel'}';
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: _MentionPill(
              label: label,
              color: colors.accent,
              onTapDown: onChannelMentionInfoTap != null
                  ? (pos) => onChannelMentionInfoTap!(cid, pos)
                  : (onChannelMentionTap != null
                        ? (_) => onChannelMentionTap!(cid)
                        : null),
            ),
          ),
        );
      } else if (match.group(7) != null) {
        // Role mention <@&uuid>
        final rid = match.group(7)!;
        final role = roles.where((r) => r.id == rid).firstOrNull;
        final roleColor = parseHexColor(role?.color) ?? colors.accent;
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: _MentionPill(
              label: '@${role?.name ?? 'role'}',
              color: roleColor,
              onTapDown: onRoleMentionTap != null
                  ? (pos) => onRoleMentionTap!(rid, pos)
                  : null,
            ),
          ),
        );
      } else if (match.group(10) != null) {
        // Custom emoji <:name:uuid>
        final name = match.group(9)!;
        final emojiId = match.group(10)!;
        final emoji = emojisById[emojiId];
        final url = emoji != null
            ? YapinMediaUrlBuilder.resolve('emojis', emoji.path)
            : null;
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: _CustomMediaInteraction(
              name: emoji?.name ?? name,
              serverId: emoji?.serverId,
              imageUrl: url,
              fallback: ':$name:',
              child: url != null
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1),
                      child: Image.network(
                        url,
                        width: 19,
                        height: 19,
                        cacheWidth: 64,
                        cacheHeight: 64,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => Text(
                          ':$name:',
                          style: effectiveBase.copyWith(
                            color: colors.textMuted,
                          ),
                        ),
                      ),
                    )
                  : Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: colors.codePillBg,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        ':$name:',
                        style: effectiveBase.copyWith(
                          color: colors.textSecondary,
                          fontSize: (effectiveBase.fontSize ?? 14) - 2,
                        ),
                      ),
                    ),
            ),
          ),
        );
      } else if (match.group(11) != null) {
        // Markdown link [label](url)
        final label = match.group(12)!;
        final url = match.group(13)!;
        spans.add(
          TextSpan(
            text: label,
            style: effectiveBase.copyWith(
              color: colors.link,
              decoration: TextDecoration.underline,
              decorationColor: colors.link,
            ),
            recognizer: onLinkTap != null
                ? (TapGestureRecognizer()..onTap = () => onLinkTap!(url))
                : null,
          ),
        );
      } else if (match.group(14) != null) {
        // Raw URL
        final url = match.group(14)!;
        final uri = Uri.tryParse(url);
        final isGif =
            uri != null &&
            (uri.path.toLowerCase().endsWith('.gif') ||
                uri.host.toLowerCase() == 'static.klipy.com' &&
                    uri.path.contains('/i/'));
        if (isGif) {
          spans.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: GestureDetector(
                onTap: onLinkTap == null ? null : () => onLinkTap!(url),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: Image.network(
                      url,
                      width: 280,
                      height: 158,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Text(
                        url,
                        style: effectiveBase.copyWith(color: colors.link),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        } else {
          spans.add(
            TextSpan(
              text: url,
              style: effectiveBase.copyWith(
                color: colors.link,
                decoration: TextDecoration.underline,
                decorationColor: colors.link,
              ),
              recognizer: onLinkTap != null
                  ? (TapGestureRecognizer()..onTap = () => onLinkTap!(url))
                  : null,
            ),
          );
        }
      } else if (match.group(15) != null) {
        final raw = match.group(15)!;
        spans.add(
          TextSpan(
            text: raw.substring(2, raw.length - 2),
            style: effectiveBase.copyWith(fontWeight: FontWeight.w700),
          ),
        );
      } else if (match.group(16) != null) {
        final raw = match.group(16)!;
        spans.add(
          TextSpan(
            text: raw.substring(2, raw.length - 2),
            style: effectiveBase.copyWith(
              decoration: TextDecoration.lineThrough,
            ),
          ),
        );
      } else if (match.group(17) != null) {
        final raw = match.group(17)!;
        spans.add(
          TextSpan(
            text: raw.substring(1, raw.length - 1),
            style: effectiveBase.copyWith(fontStyle: FontStyle.italic),
          ),
        );
      } else if (match.group(18) != null) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: _MentionPill(label: match.group(18)!, color: colors.idle),
          ),
        );
      } else if (match.group(19) != null) {
        final sticker = stickersById[match.group(20)!];
        final url = sticker != null
            ? YapinMediaUrlBuilder.resolve('stickers', sticker.path)
            : null;
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: _CustomMediaInteraction(
              name: sticker?.name ?? 'Sticker',
              serverId: sticker?.serverId,
              imageUrl: url,
              fallback: '[Sticker]',
              child: url == null
                  ? Text('[Sticker]', style: effectiveBase)
                  : Image.network(
                      url,
                      width: 168,
                      height: 168,
                      cacheWidth: 384,
                      cacheHeight: 384,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) =>
                          Text(sticker!.name, style: effectiveBase),
                    ),
            ),
          ),
        );
      }

      cursor = match.end;
    }

    if (cursor < source.length) {
      spans.add(TextSpan(text: source.substring(cursor), style: effectiveBase));
    }
    return spans;
  }
}

class _CustomMediaInteraction extends StatelessWidget {
  const _CustomMediaInteraction({
    required this.name,
    required this.serverId,
    required this.imageUrl,
    required this.fallback,
    required this.child,
  });

  final String name;
  final String? serverId;
  final String? imageUrl;
  final String fallback;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final contextLabel = serverId == null || serverId!.isEmpty
        ? 'Global'
        : 'Server $serverId';
    return Semantics(
      button: true,
      label: '$name, $contextLabel. Open details.',
      child: PikoTooltip(
        label: '$name · $contextLabel',
        leading: imageUrl == null
            ? null
            : ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Image.network(
                  imageUrl!,
                  width: 22,
                  height: 22,
                  fit: BoxFit.contain,
                ),
              ),
        child: GestureDetector(
          onTap: () => showPikoDialog<void>(
            context: context,
            barrierLabel: name,
            builder: (dialogContext) => PikoDialog(
              title: name,
              subtitle: contextLabel,
              maxWidth: 360,
              scrollable: false,
              content: imageUrl != null
                  ? Center(
                      child: Image.network(
                        imageUrl!,
                        width: 180,
                        height: 180,
                        fit: BoxFit.contain,
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _MentionPill extends StatefulWidget {
  const _MentionPill({
    required this.label,
    required this.color,
    this.onTapDown,
  });

  final String label;
  final Color color;
  final ValueChanged<Offset>? onTapDown;

  @override
  State<_MentionPill> createState() => _MentionPillState();
}

class _MentionPillState extends State<_MentionPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      margin: const EdgeInsets.symmetric(horizontal: 1),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: widget.color.withValues(alpha: _hovered ? 0.34 : 0.2),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        widget.label,
        style: TextStyle(
          color: widget.color.withValues(alpha: 0.96),
          fontSize: 13,
          fontWeight: FontWeight.w600,
          height: 1.25,
          decoration: widget.onTapDown != null && _hovered
              ? TextDecoration.underline
              : null,
          decorationColor: widget.color,
        ),
      ),
    );
    if (widget.onTapDown == null) return pill;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTapDown: (d) => widget.onTapDown!(d.globalPosition),
        child: pill,
      ),
    );
  }
}
