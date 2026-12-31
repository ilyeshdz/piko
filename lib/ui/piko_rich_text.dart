import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models/channel.dart';
import '../core/models/emoji.dart';
import '../core/models/media_picker.dart';
import '../core/models/profile.dart';
import '../core/models/server.dart';
import '../core/network/yapin_media_url.dart';
import 'piko_emoji_input.dart';
import 'piko_emoji_catalog.dart';
import 'piko_image_cache.dart';
import 'piko_media_image.dart';
import 'piko_dialog.dart';
import 'piko_tooltip.dart';
import 'tokens.dart';

/// Renders Yapin' Markdown, mention pills (`@user`,
/// `#channel`, `@role`, `@everyone`, `@here`), custom inline emojis
/// (`<:name:id>`), code blocks, and clickable URLs.
class PikoRichText extends StatefulWidget {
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
    this.interactive = true,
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
  final bool interactive;
  final void Function(String userId, Offset position)? onUserMentionTap;
  final ValueChanged<String>? onChannelMentionTap;
  final void Function(String channelId, Offset position)?
  onChannelMentionInfoTap;
  final void Function(String roleId, Offset position)? onRoleMentionTap;
  final ValueChanged<String>? onLinkTap;

  @override
  State<PikoRichText> createState() => _PikoRichTextState();
}

class _PikoRichTextState extends State<PikoRichText> {
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  TapGestureRecognizer? _linkRecognizer(String url) {
    final handler = widget.onLinkTap;
    if (handler == null) return null;
    final recognizer = TapGestureRecognizer()..onTap = () => handler(url);
    _recognizers.add(recognizer);
    return recognizer;
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final colors = context.pikoColors;
    final effectiveBase =
        widget.baseStyle ??
        TextStyle(color: colors.textPrimary, fontSize: 14, height: 1.38);

    if (widget.text.contains('```')) {
      return _buildWithCodeBlocks(context, effectiveBase);
    }

    final lines = widget.text.split('\n');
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
    final parts = widget.text.split('```');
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
            child: Text(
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
              profiles: widget.profiles,
              channels: widget.channels,
              roles: widget.roles,
              emojisById: widget.emojisById,
              stickersById: widget.stickersById,
              baseStyle: effectiveBase,
              selectable: widget.selectable,
              interactive: widget.interactive,
              onUserMentionTap: widget.onUserMentionTap,
              onChannelMentionTap: widget.onChannelMentionTap,
              onChannelMentionInfoTap: widget.onChannelMentionInfoTap,
              onRoleMentionTap: widget.onRoleMentionTap,
              onLinkTap: widget.onLinkTap,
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
    // Selection is provided by an ancestor SelectionArea (chat message list,
    // profile popovers) so every line is a lightweight Text instead of a full
    // EditableText subtree.
    return Text.rich(
      span,
      maxLines: widget.maxLines,
      overflow: widget.overflow,
    );
  }

  static final RegExp _tokenRegex = RegExp(
    r'(`[^`]+`)'
    r'|(<@!?([0-9a-fA-F-]{36})>)'
    r'|(<#([0-9a-fA-F-]{36})>)'
    r'|(<@&([0-9a-fA-F-]{36})>)'
    r'|(<a?:([A-Za-z0-9_-]+):([0-9a-fA-F-]{36})>)'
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
        _appendPlainTextSpans(
          spans,
          source.substring(cursor, match.start),
          effectiveBase,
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
        final profile = widget.profiles[uid];
        final label = '@${profile?.effectiveName ?? 'unknown'}';
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: _MentionPill(
              label: label,
              color: colors.accent,
              fontSize: effectiveBase.fontSize ?? 14,
              height: effectiveBase.height ?? 1.38,
              onTapDown: widget.onUserMentionTap != null
                  ? (pos) => widget.onUserMentionTap!(uid, pos)
                  : null,
            ),
          ),
        );
      } else if (match.group(5) != null) {
        // Channel mention <#uuid>
        final cid = match.group(5)!;
        final ch = widget.channels.where((c) => c.id == cid).firstOrNull;
        final label = '#${ch?.name ?? 'channel'}';
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: _MentionPill(
              label: label,
              color: colors.accent,
              fontSize: effectiveBase.fontSize ?? 14,
              height: effectiveBase.height ?? 1.38,
              onTapDown: widget.onChannelMentionInfoTap != null
                  ? (pos) => widget.onChannelMentionInfoTap!(cid, pos)
                  : (widget.onChannelMentionTap != null
                        ? (_) => widget.onChannelMentionTap!(cid)
                        : null),
            ),
          ),
        );
      } else if (match.group(7) != null) {
        // Role mention <@&uuid>
        final rid = match.group(7)!;
        final role = widget.roles.where((r) => r.id == rid).firstOrNull;
        final roleColor = _parseHexColor(role?.color) ?? colors.accent;
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: _MentionPill(
              label: '@${role?.name ?? 'role'}',
              color: roleColor,
              fontSize: effectiveBase.fontSize ?? 14,
              height: effectiveBase.height ?? 1.38,
              onTapDown: widget.onRoleMentionTap != null
                  ? (pos) => widget.onRoleMentionTap!(rid, pos)
                  : null,
            ),
          ),
        );
      } else if (match.group(10) != null) {
        // Custom emoji <:name:uuid> or <a:name:uuid>
        final name = match.group(9)!;
        final emojiId = match.group(10)!;
        final emoji = _lookupEmoji(emojiId);
        final url = emoji != null
            ? YapinMediaUrlBuilder.resolve('emojis', emoji.path)
            : null;
        final visual = url != null
            ? Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1),
                child: PikoMediaImage(
                  url: url,
                  width: 19,
                  height: 19,
                  cacheWidth: 64,
                  errorWidget: Text(
                    ':$name:',
                    style: effectiveBase.copyWith(color: colors.textMuted),
                  ),
                ),
              )
            : Container(
                margin: const EdgeInsets.symmetric(horizontal: 1),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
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
              );
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: widget.interactive
                ? _CustomMediaInteraction(
                    name: emoji?.name ?? name,
                    serverId: emoji?.serverId,
                    imageUrl: url,
                    child: visual,
                  )
                : visual,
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
            recognizer: _linkRecognizer(url),
          ),
        );
      } else if (match.group(14) != null) {
        // Raw URL
        final url = match.group(14)!;
        final uri = Uri.tryParse(url);
        final path = uri?.path.toLowerCase() ?? '';
        final isDirectImage =
            uri != null &&
            uri.hasAuthority &&
            const {'http', 'https'}.contains(uri.scheme) &&
            (const [
                  '.gif',
                  '.webp',
                  '.png',
                  '.jpg',
                  '.jpeg',
                  '.avif',
                ].any(path.endsWith) ||
                uri.host.toLowerCase() == 'static.klipy.com' &&
                    path.contains('/i/'));
        if (isDirectImage) {
          spans.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: GestureDetector(
                onTap: widget.onLinkTap == null
                    ? null
                    : () => widget.onLinkTap!(url),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(PikoRadii.md),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 280,
                        maxHeight: 210,
                      ),
                      child: Image(
                        image: PikoImageCache.boundedNetworkProvider(
                          url,
                          maxWidth: 560,
                          maxHeight: 420,
                        ),
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.low,
                        errorBuilder: (_, _, _) => Text(
                          url,
                          style: effectiveBase.copyWith(
                            color: colors.link,
                            decoration: TextDecoration.underline,
                            decorationColor: colors.link,
                          ),
                        ),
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
              recognizer: _linkRecognizer(url),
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
            child: _MentionPill(
              label: match.group(18)!,
              color: colors.idle,
              fontSize: effectiveBase.fontSize ?? 14,
              height: effectiveBase.height ?? 1.38,
            ),
          ),
        );
      } else if (match.group(19) != null) {
        final sticker = widget.stickersById[match.group(20)!];
        final url = sticker != null
            ? YapinMediaUrlBuilder.resolve('stickers', sticker.path)
            : null;
        final visual = url == null
            ? Text('[Sticker]', style: effectiveBase)
            : PikoMediaImage(
                url: url,
                width: 168,
                height: 168,
                cacheWidth: 384,
                errorWidget: Text(sticker!.name, style: effectiveBase),
              );
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: widget.interactive
                ? _CustomMediaInteraction(
                    name: sticker?.name ?? 'Sticker',
                    serverId: sticker?.serverId,
                    imageUrl: url,
                    child: visual,
                  )
                : visual,
          ),
        );
      }

      cursor = match.end;
    }

    if (cursor < source.length) {
      _appendPlainTextSpans(spans, source.substring(cursor), effectiveBase);
    }
    return spans;
  }

  void _appendPlainTextSpans(
    List<InlineSpan> spans,
    String text,
    TextStyle style,
  ) {
    for (final run in pikoSplitEmojiText(text)) {
      if (!run.isEmoji) {
        spans.add(TextSpan(text: run.text, style: style));
        continue;
      }
      final fontSize = style.fontSize ?? 14;
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 0.5),
            child: PikoFluentEmoji(value: run.text, size: fontSize + 1.5),
          ),
        ),
      );
    }
  }

  YapinEmoji? _lookupEmoji(String id) {
    final direct = widget.emojisById[id];
    if (direct != null) return direct;
    final lower = id.toLowerCase();
    final lowerMatch = widget.emojisById[lower];
    if (lowerMatch != null) return lowerMatch;
    for (final entry in widget.emojisById.entries) {
      if (entry.key.toLowerCase() == lower) return entry.value;
    }
    return null;
  }
}

Color? _parseHexColor(String? raw) {
  if (raw == null) return null;
  final cleaned = raw.trim().replaceFirst('#', '');
  final normalized = switch (cleaned.length) {
    6 => 'FF$cleaned',
    8 => cleaned,
    _ => null,
  };
  if (normalized == null) return null;
  final value = int.tryParse(normalized, radix: 16);
  return value == null ? null : Color(value);
}

class _CustomMediaInteraction extends StatelessWidget {
  const _CustomMediaInteraction({
    required this.name,
    required this.serverId,
    required this.imageUrl,
    required this.child,
  });

  final String name;
  final String? serverId;
  final String? imageUrl;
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
                child: PikoMediaImage(
                  url: imageUrl!,
                  width: 22,
                  height: 22,
                  cacheWidth: 64,
                  errorWidget: Text(':$name:'),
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
                      child: PikoMediaImage(
                        url: imageUrl!,
                        width: 180,
                        height: 180,
                        cacheWidth: 360,
                        errorWidget: Text(':$name:'),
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
    required this.fontSize,
    required this.height,
    this.onTapDown,
  });

  final String label;
  final Color color;
  final double fontSize;
  final double height;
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
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 0),
      decoration: BoxDecoration(
        color: widget.color.withValues(alpha: _hovered ? 0.34 : 0.2),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        widget.label,
        style: TextStyle(
          color: widget.color.withValues(alpha: 0.96),
          fontSize: widget.fontSize,
          fontWeight: FontWeight.w500,
          height: widget.height,
        ),
      ),
    );
    if (widget.onTapDown == null) return pill;
    // Clickable mention labels live inside the chat's SelectionArea. Excluding
    // this small subtree keeps selectable Text's default I-beam cursor from
    // taking precedence over the mention's click cursor.
    return SelectionContainer.disabled(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTapDown: (d) => widget.onTapDown!(d.globalPosition),
          child: pill,
        ),
      ),
    );
  }
}
