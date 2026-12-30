import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/piko_ui.dart';
import 'custom_theme.dart';

Future<PikoCustomTheme?> showCustomThemeEditor(
  BuildContext context, {
  PikoCustomTheme? initial,
}) => showPikoDialog<PikoCustomTheme>(
  context: context,
  barrierLabel: initial == null ? 'Create custom theme' : 'Edit custom theme',
  builder: (_) => _CustomThemeEditor(initial: initial),
);

class _CustomThemeEditor extends StatefulWidget {
  const _CustomThemeEditor({this.initial});
  final PikoCustomTheme? initial;

  @override
  State<_CustomThemeEditor> createState() => _CustomThemeEditorState();
}

class _CustomThemeEditorState extends State<_CustomThemeEditor> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initial?.name ?? 'My theme',
  );
  late PikoThemePreset _preset =
      widget.initial?.basePreset ?? PikoThemePreset.obsidian;
  late final Map<String, String> _colors = Map<String, String>.of(
    widget.initial?.colors ?? const {},
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = PikoColors.forPreset(_preset);
    final colors = base.withHexValues(_colors);
    final labels = <String, String>{
      'titlebarBg': 'Window title bar',
      'railBg': 'Server rail',
      'sidebarBg': 'Sidebar',
      'chatBg': 'Main background',
      'surfaceElevated': 'Elevated surface',
      'composerBg': 'Message composer',
      'footerBg': 'Footer',
      'searchBg': 'Search fields',
      'hoverBg': 'Hover state',
      'activeItemBg': 'Selected item',
      'codePillBg': 'Code background',
      'border': 'Border',
      'borderStrong': 'Strong border',
      'textPrimary': 'Primary text',
      'textSecondary': 'Secondary text',
      'textMuted': 'Muted text',
      'accent': 'Accent',
      'accentHover': 'Accent hover',
      'accentSoft': 'Soft accent',
      'unreadBannerBg': 'Unread banner',
      'newDividerRed': 'New message divider',
      'online': 'Online status',
      'idle': 'Idle status',
      'dnd': 'Do not disturb status',
      'offline': 'Offline status',
      'danger': 'Danger',
      'link': 'Links',
    };
    return PikoDialog(
      title: widget.initial == null
          ? 'Create a theme'
          : 'Edit ${widget.initial!.name}',
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PikoInput(
            label: 'Theme name',
            controller: _name,
            hintText: 'My theme',
          ),
          const SizedBox(height: 12),
          PikoSettingsField(
            label: 'Base palette',
            child: PikoDropdown<PikoThemePreset>(
              value: _preset,
              items: PikoThemePreset.values,
              labelBuilder: (value) => value.label,
              onChanged: (value) => setState(() => _preset = value),
            ),
          ),
          const SizedBox(height: 14),
          _ThemePreview(colors: colors),
          const SizedBox(height: 12),
          Text('Colors', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final token in PikoColors.editableColorTokens)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: PikoColorField(
                label: labels[token] ?? token,
                value: _colors[token] ?? _rgbHex(base.colorHex(token)),
                onChanged: (value) => setState(() => _colors[token] = value),
              ),
            ),
        ],
      ),
      actions: [
        PikoButton(
          label: 'Cancel',
          variant: PikoButtonVariant.ghost,
          onPressed: () => Navigator.pop(context),
        ),
        PikoButton(
          label: 'Save theme',
          icon: LucideIcons.check,
          onPressed: _name.text.trim().isEmpty
              ? null
              : () => Navigator.pop(
                  context,
                  PikoCustomTheme(
                    id:
                        widget.initial?.id ??
                        DateTime.now().microsecondsSinceEpoch.toString(),
                    name: _name.text.trim(),
                    basePreset: _preset,
                    colors: Map.unmodifiable(_colors),
                  ),
                ),
        ),
      ],
    );
  }
}

String _rgbHex(String value) {
  final clean = value.replaceFirst('#', '');
  return '#${clean.length == 8 ? clean.substring(2) : clean}';
}

class _ThemePreview extends StatelessWidget {
  const _ThemePreview({required this.colors});
  final PikoColors colors;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: colors.chatBg,
      border: Border.all(color: colors.border),
      borderRadius: BorderRadius.circular(PikoRadii.md),
    ),
    child: Row(
      children: [
        Container(
          width: 28,
          height: 54,
          decoration: BoxDecoration(
            color: colors.railBg,
            borderRadius: BorderRadius.circular(PikoRadii.sm),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            height: 54,
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: colors.sidebarBg,
              borderRadius: BorderRadius.circular(PikoRadii.sm),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Theme preview',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Surfaces, text, and accent',
                  style: TextStyle(color: colors.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          width: 20,
          height: 54,
          decoration: BoxDecoration(
            color: colors.accent,
            borderRadius: BorderRadius.circular(PikoRadii.sm),
          ),
        ),
      ],
    ),
  );
}
