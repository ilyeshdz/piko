import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/piko_ui.dart';
import 'custom_theme.dart';

/// Inline theme editor. Changes are persisted and applied as soon as a valid
/// field value is entered; the editor never opens a secondary window.
class CustomThemeEditorInline extends StatefulWidget {
  const CustomThemeEditorInline({
    super.key,
    required this.theme,
    required this.onChanged,
  });

  final PikoCustomTheme theme;
  final ValueChanged<PikoCustomTheme> onChanged;

  @override
  State<CustomThemeEditorInline> createState() =>
      _CustomThemeEditorInlineState();
}

class _CustomThemeEditorInlineState extends State<CustomThemeEditorInline> {
  late PikoCustomTheme _theme = widget.theme;
  late final TextEditingController _name = TextEditingController(
    text: widget.theme.name,
  );
  late final TextEditingController _search = TextEditingController();
  late final Map<String, TextEditingController> _colorInputs =
      <String, TextEditingController>{};
  final Set<String> _expandedGroups = <String>{};
  String? _invalidToken;

  static const Map<String, String> _labels = <String, String>{
    'titlebarBg': 'Window title bar',
    'railBg': 'Server rail',
    'sidebarBg': 'Sidebar',
    'chatBg': 'Main background',
    'surfaceElevated': 'Elevated surface',
    'composerBg': 'Message composer',
    'footerBg': 'Footer',
    'searchBg': 'Search fields',
    'codePillBg': 'Code background',
    'textPrimary': 'Primary text',
    'textSecondary': 'Secondary text',
    'textMuted': 'Muted text',
    'accent': 'Accent',
    'accentHover': 'Accent hover',
    'accentSoft': 'Soft accent',
    'link': 'Links',
    'online': 'Online status',
    'idle': 'Idle status',
    'dnd': 'Do not disturb status',
    'offline': 'Offline status',
    'hoverBg': 'Hover state',
    'activeItemBg': 'Selected item',
    'border': 'Border',
    'borderStrong': 'Strong border',
    'unreadBannerBg': 'Unread banner',
    'newDividerRed': 'New message divider',
    'danger': 'Danger',
  };

  static const List<(String, List<String>)> _groups = <(String, List<String>)>[
    ('Typography', <String>['__fontFamily']),
    (
      'Surfaces',
      <String>[
        'titlebarBg',
        'railBg',
        'sidebarBg',
        'chatBg',
        'surfaceElevated',
        'composerBg',
        'footerBg',
        'searchBg',
        'codePillBg',
      ],
    ),
    ('Text', <String>['textPrimary', 'textSecondary', 'textMuted']),
    (
      'Brand & accents',
      <String>['accent', 'accentHover', 'accentSoft', 'link'],
    ),
    ('Status indicators', <String>['online', 'idle', 'dnd', 'offline']),
    ('Buttons', <String>['hoverBg', 'activeItemBg']),
    ('Borders & focus', <String>['border', 'borderStrong']),
    (
      'Alerts & callouts',
      <String>['unreadBannerBg', 'newDividerRed', 'danger'],
    ),
  ];

  @override
  void initState() {
    super.initState();
    _syncColorInputs();
  }

  @override
  void didUpdateWidget(covariant CustomThemeEditorInline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.theme.id != widget.theme.id) {
      _theme = widget.theme;
      _name.text = widget.theme.name;
      _syncColorInputs();
    }
  }

  void _syncColorInputs() {
    final base = PikoColors.forPreset(_theme.basePreset);
    for (final token in PikoColors.editableColorTokens) {
      final value = _theme.colors[token] ?? _rgbHex(base.colorHex(token));
      final input = _colorInputs.putIfAbsent(
        token,
        () => TextEditingController(),
      );
      input.text = value;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _search.dispose();
    for (final input in _colorInputs.values) {
      input.dispose();
    }
    super.dispose();
  }

  void _publish(PikoCustomTheme next) {
    _theme = next;
    widget.onChanged(next);
    setState(() {});
  }

  void _setColor(String token, String value) {
    final normalized = value.trim().toUpperCase();
    if (!RegExp(r'^#(?:[0-9A-F]{6}|[0-9A-F]{8})$').hasMatch(normalized)) {
      setState(() => _invalidToken = token);
      return;
    }
    final nextColors = Map<String, String>.of(_theme.colors)
      ..[token] = normalized;
    if (_invalidToken == token) _invalidToken = null;
    _publish(_theme.copyWith(colors: Map.unmodifiable(nextColors)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = PikoColors.forPreset(_theme.basePreset)
        .withHexValues(_theme.colors);
    final query = _search.text.trim().toLowerCase();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Colors and fonts',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Text(
              'Changes apply as you edit',
              style: TextStyle(
                color: context.pikoColors.textMuted,
                fontSize: 12,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _ThemePreview(colors: colors),
        const SizedBox(height: 14),
        PikoInput(
          label: 'Theme name',
          controller: _name,
          hintText: 'My theme',
          onChanged: (value) {
            if (value.trim().isNotEmpty) {
              _publish(_theme.copyWith(name: value.trim()));
            }
          },
        ),
        const SizedBox(height: 12),
        PikoInput(
          controller: _search,
          hintText: 'Search colors and fonts…',
          prefixIcon: LucideIcons.search,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 6),
        for (final group in _groups)
          if (_matchesGroup(group, query))
            _ThemeColorGroup(
              title: group.$1,
              count: group.$2.length,
              expanded: query.isNotEmpty || _expandedGroups.contains(group.$1),
              onToggle: () => setState(() {
                if (!_expandedGroups.add(group.$1)) {
                  _expandedGroups.remove(group.$1);
                }
              }),
              child: Column(
                children: [
                  for (final token in group.$2)
                    if (_matchesToken(group, token, query))
                      if (token == '__fontFamily')
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: PikoSettingsField(
                            label: 'Interface font',
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final font in const <String>[
                                  'Default',
                                  'Arial',
                                  'Georgia',
                                  'Courier New',
                                ])
                                  PikoButton(
                                    label: font,
                                    size: PikoButtonSize.sm,
                                    variant: _theme.fontFamily == font
                                        ? PikoButtonVariant.secondary
                                        : PikoButtonVariant.ghost,
                                    onPressed: () => _publish(
                                      _theme.copyWith(fontFamily: font),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        )
                      else
                        _buildColorInput(token, colors),
                ],
              ),
            ),
      ],
    );
  }

  bool _matchesGroup((String, List<String>) group, String query) =>
      query.isEmpty ||
      group.$1.toLowerCase().contains(query) ||
      group.$2.any((token) => _matchesToken(group, token, query));

  bool _matchesToken(
    (String, List<String>) group,
    String token,
    String query,
  ) =>
      query.isEmpty ||
      group.$1.toLowerCase().contains(query) ||
      token.toLowerCase().contains(query) ||
      (_labels[token] ?? (token == '__fontFamily' ? 'Interface font' : token))
          .toLowerCase()
          .contains(query);

  Widget _buildColorInput(String token, PikoColors colors) {
    final value = _colorInputs[token]!;
    final currentColor = colors.colorHex(token);
    final hex = value.text;
    final valid = RegExp(r'^#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$').hasMatch(hex);
    final preview = valid ? _parseColor(hex) : null;
    final themeColors = context.pikoColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: PikoInput(
                  label: _labels[token] ?? token,
                  controller: value,
                  hintText: _rgbHex(currentColor),
                  onChanged: (next) => _setColor(token, next),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: preview ?? themeColors.composerBg,
                  borderRadius: BorderRadius.circular(PikoRadii.md),
                  border: Border.all(color: themeColors.borderStrong),
                ),
              ),
            ],
          ),
          if (_invalidToken == token)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Enter a six or eight digit hex color.',
                style: TextStyle(color: themeColors.danger, fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }
}

class _ThemeColorGroup extends StatelessWidget {
  const _ThemeColorGroup({
    required this.title,
    required this.count,
    required this.expanded,
    required this.onToggle,
    required this.child,
  });

  final String title;
  final int count;
  final bool expanded;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Column(
      children: [
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('$count', style: TextStyle(color: colors.textMuted)),
                  const Spacer(),
                  Icon(
                    expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                    size: 18,
                    color: colors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: PikoMotion.fast,
          curve: PikoMotion.curve,
          alignment: Alignment.topCenter,
          child: expanded
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: child,
                )
              : const SizedBox(width: double.infinity),
        ),
        Divider(height: 1, color: colors.border),
      ],
    );
  }
}

class _ThemePreview extends StatelessWidget {
  const _ThemePreview({required this.colors});
  final PikoColors colors;

  @override
  Widget build(BuildContext context) => Container(
    height: 86,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: colors.surfaceElevated,
      border: Border.all(color: colors.border),
      borderRadius: BorderRadius.circular(PikoRadii.md),
    ),
    child: Row(
      children: [
        Container(
          width: 28,
          decoration: BoxDecoration(
            color: colors.railBg,
            borderRadius: BorderRadius.circular(PikoRadii.sm),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: colors.sidebarBg,
              borderRadius: BorderRadius.circular(PikoRadii.sm),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Theme preview',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Surfaces, text, and accent',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          width: 20,
          decoration: BoxDecoration(
            color: colors.accent,
            borderRadius: BorderRadius.circular(PikoRadii.sm),
          ),
        ),
      ],
    ),
  );
}

String _rgbHex(String value) {
  final clean = value.replaceFirst('#', '');
  return '#${clean.length == 8 ? clean.substring(2) : clean}';
}

Color? _parseColor(String value) {
  final clean = value.replaceFirst('#', '');
  if (!RegExp(r'^(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$').hasMatch(clean)) {
    return null;
  }
  final parsed = int.parse(clean, radix: 16);
  return Color(clean.length == 6 ? 0xFF000000 | parsed : parsed);
}
