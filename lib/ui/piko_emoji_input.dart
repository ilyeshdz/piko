import 'dart:math' as math;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models/emoji.dart';
import '../core/network/yapin_media_url.dart';
import 'piko_button.dart';
import 'piko_dialog.dart';
import 'piko_emoji_assets.dart';
import 'piko_emoji_catalog.dart';
import 'piko_image_cache.dart';
import 'piko_input.dart';
import 'piko_tooltip.dart';
import 'tokens.dart';

enum PikoEmojiSet { fluent, twemoji, system }

class PikoEmojiSetScope extends InheritedWidget {
  const PikoEmojiSetScope({
    super.key,
    required this.emojiSet,
    required super.child,
  });

  final PikoEmojiSet emojiSet;

  static PikoEmojiSet maybeOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<PikoEmojiSetScope>()
          ?.emojiSet ??
      PikoEmojiSet.fluent;

  @override
  bool updateShouldNotify(PikoEmojiSetScope oldWidget) =>
      emojiSet != oldWidget.emojiSet;
}

/// Renders a standard emoji in the selected app-wide emoji style.
///
/// Unbundled emoji fall back to the platform glyph so arbitrary text still
/// remains visible. The class name is retained for compatibility with callers.
class PikoFluentEmoji extends StatelessWidget {
  const PikoFluentEmoji({
    super.key,
    required this.value,
    this.size = 22,
    this.semanticLabel,
  });

  final String value;
  final double size;
  final String? semanticLabel;

  static String assetPathFor(String value) =>
      'assets/emojis/fluent/${pikoEmojiAssetKey(value)}.svg';

  static bool hasAsset(String value) =>
      kPikoFluentEmojiAssetKeys.contains(pikoEmojiAssetKey(value));

  static String twemojiAssetPathFor(String value) =>
      'assets/emojis/twemoji/${pikoEmojiAssetKey(value).replaceAll('-fe0f', '')}.svg';

  static bool hasTwemojiAsset(String value) => kPikoTwemojiEmojiAssetKeys
      .contains(pikoEmojiAssetKey(value).replaceAll('-fe0f', ''));

  @override
  Widget build(BuildContext context) {
    final label = semanticLabel ?? pikoEmojiName(value);
    final emojiSet = PikoEmojiSetScope.maybeOf(context);
    final assetPath = switch (emojiSet) {
      PikoEmojiSet.fluent when hasAsset(value) => assetPathFor(value),
      PikoEmojiSet.twemoji when hasTwemojiAsset(value) => twemojiAssetPathFor(
        value,
      ),
      _ => null,
    };
    if (assetPath == null) {
      return Semantics(
        label: label,
        image: true,
        child: ExcludeSemantics(
          child: Text(
            value,
            style: DefaultTextStyle.of(context).style
                .copyWith(fontSize: size, height: 1.0),
          ),
        ),
      );
    }
    return Semantics(
      image: true,
      label: label,
      child: ExcludeSemantics(
        child: SvgPicture.asset(
          assetPath,
          width: size,
          height: size,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}

/// Renders a standard emoji or a custom Yapin emoji token.
class PikoEmojiDisplay extends StatelessWidget {
  const PikoEmojiDisplay({
    super.key,
    required this.value,
    this.emojis = const [],
    this.emojiById = const {},
    this.size = 22,
  });
  final String value;
  final List<YapinEmoji> emojis;
  final Map<String, YapinEmoji> emojiById;
  final double size;

  @override
  Widget build(BuildContext context) {
    final match = RegExp(r'^<a?:([^:]+):([^>]+)>$').firstMatch(value);
    if (match == null) return PikoFluentEmoji(value: value, size: size);
    final emoji =
        emojiById[match.group(2)] ??
        emojis.where((item) => item.id == match.group(2)).firstOrNull;
    final url = emoji == null
        ? null
        : YapinMediaUrlBuilder.resolve('emojis', emoji.path);
    if (url == null) {
      return Text(':${match.group(1)}:', style: TextStyle(fontSize: size * .6));
    }
    return Semantics(
      image: true,
      label: ':${emoji?.name ?? match.group(1)}:',
      child: Image(
        image: PikoImageCache.boundedNetworkProvider(
          url,
          maxWidth: 96,
          maxHeight: 96,
        ),
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) =>
            Text(':${match.group(1)}:', style: TextStyle(fontSize: size * .6)),
      ),
    );
  }
}

/// Theme-aware emoji selector, accepting plain emoji data and callbacks.
class PikoEmojiInput extends StatelessWidget {
  const PikoEmojiInput({
    super.key,
    required this.value,
    required this.onChanged,
    this.emojis = const [],
    this.enabled = true,
  });
  final String? value;
  final ValueChanged<String?> onChanged;
  final List<YapinEmoji> emojis;
  final bool enabled;

  Future<void> _open(BuildContext context) async {
    final result = await showPikoDialog<String>(
      context: context,
      barrierLabel: 'Choose emoji',
      builder: (_) => _EmojiPicker(
        emojis: emojis,
        allowClear: value != null && value!.isNotEmpty,
      ),
    );
    if (!context.mounted || result == null) return;
    onChanged(result.isEmpty ? null : result);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return PikoTooltip(
      label: 'Choose emoji',
      child: Semantics(
        button: true,
        enabled: enabled,
        label: value == null || value!.isEmpty
            ? 'Choose emoji'
            : 'Change emoji',
        child: Material(
          color: colors.composerBg,
          borderRadius: BorderRadius.circular(PikoRadii.md),
          child: InkWell(
            borderRadius: BorderRadius.circular(PikoRadii.md),
            onTap: enabled ? () => _open(context) : null,
            mouseCursor: enabled
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                border: Border.all(color: colors.borderStrong),
                borderRadius: BorderRadius.circular(PikoRadii.md),
              ),
              child: value == null || value!.isEmpty
                  ? Icon(
                      LucideIcons.smile,
                      size: 20,
                      color: colors.textSecondary,
                    )
                  : PikoEmojiDisplay(value: value!, emojis: emojis),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmojiPicker extends StatefulWidget {
  const _EmojiPicker({required this.emojis, required this.allowClear});
  final List<YapinEmoji> emojis;
  final bool allowClear;
  @override
  State<_EmojiPicker> createState() => _EmojiPickerState();
}

class _EmojiPickerState extends State<_EmojiPicker> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final items =
        <({String name, String value})>[
          for (final emoji in kPikoEmojiCatalog)
            (name: emoji.name, value: emoji.value),
          for (final emoji in widget.emojis)
            (name: emoji.name, value: emoji.token),
        ].where((item) {
          final normalized = query.toLowerCase();
          if (normalized.isEmpty) return true;
          return item.name.toLowerCase().contains(normalized) ||
              pikoEmojiSearchText(item.value).contains(normalized) ||
              item.value.contains(query);
        }).toList();
    return PikoDialog(
      title: 'Choose emoji',
      maxWidth: 460,
      maxHeight: math.max(120, MediaQuery.sizeOf(context).height - 24),
      content: SizedBox(
        height: math.max(
          48,
          math.min(390, MediaQuery.sizeOf(context).height - 160),
        ),
        child: Column(
          children: [
            PikoInput(
              hintText: 'Search emoji',
              prefixIcon: LucideIcons.search,
              autofocus: true,
              onChanged: (value) =>
                  setState(() => query = value.trim().toLowerCase()),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: items.isEmpty
                  ? const Center(child: Text('No matching emoji'))
                  : GridView.builder(
                      itemCount: items.length,
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 44,
                            mainAxisSpacing: 4,
                            crossAxisSpacing: 4,
                          ),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return PikoTooltip(
                          label: item.name,
                          child: Semantics(
                            button: true,
                            label: item.name,
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(
                                  PikoRadii.sm,
                                ),
                                mouseCursor: SystemMouseCursors.click,
                                onTap: () =>
                                    Navigator.of(context).pop(item.value),
                                child: Center(
                                  child: PikoEmojiDisplay(
                                    value: item.value,
                                    emojis: widget.emojis,
                                    size: 24,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        if (widget.allowClear)
          PikoButton(
            label: 'Remove emoji',
            variant: PikoButtonVariant.secondary,
            onPressed: () => Navigator.of(context).pop(''),
          ),
        PikoButton(
          label: 'Cancel',
          variant: PikoButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
