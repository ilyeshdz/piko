import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'tokens.dart';

/// Shared navigation row used by user, server, and resource settings sidebars.
class PikoSettingsNavItem extends StatefulWidget {
  const PikoSettingsNavItem({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.expanded = false,
    this.danger = false,
    this.iconColor,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool expanded;
  final bool danger;
  final Color? iconColor;
  final VoidCallback onTap;

  @override
  State<PikoSettingsNavItem> createState() => _PikoSettingsNavItemState();
}

class _PikoSettingsNavItemState extends State<PikoSettingsNavItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final foreground = widget.danger
        ? colors.danger
        : widget.selected || _hovered
        ? colors.textPrimary
        : colors.textSecondary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: widget.selected
                  ? colors.activeItemBg
                  : (_hovered && !widget.danger
                        ? colors.hoverBg
                        : Colors.transparent),
              borderRadius: BorderRadius.circular(PikoRadii.sm),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  widget.icon,
                  size: 16,
                  color: widget.iconColor ?? foreground,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    widget.label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 13.5,
                      fontWeight: widget.selected
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ),
                if (widget.expanded)
                  Icon(LucideIcons.chevronDown, size: 15, color: foreground),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact binary toggle switch.
class PikoSwitch extends StatefulWidget {
  const PikoSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  State<PikoSwitch> createState() => _PikoSwitchState();
}

class _PikoSwitchState extends State<PikoSwitch> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final disabled = widget.onChanged == null;
    final hovered = _hovered && !disabled;
    final pressed = _pressed && !disabled;
    return Semantics(
      toggled: widget.value,
      enabled: !disabled,
      button: true,
      label: widget.value ? 'On' : 'Off',
      child: MouseRegion(
        cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
        onEnter: disabled ? null : (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: Listener(
          onPointerDown: disabled
              ? null
              : (_) => setState(() => _pressed = true),
          onPointerUp: (_) => setState(() => _pressed = false),
          onPointerCancel: (_) => setState(() => _pressed = false),
          child: GestureDetector(
            onTap: disabled ? null : () => widget.onChanged!(!widget.value),
            child: AnimatedOpacity(
              opacity: disabled ? 0.5 : 1,
              duration: PikoMotion.fast,
              curve: PikoMotion.curve,
              child: AnimatedScale(
                scale: pressed ? 0.96 : 1.0,
                duration: PikoMotion.instant,
                curve: PikoMotion.curve,
                child: AnimatedContainer(
                  duration: PikoMotion.fast,
                  curve: PikoMotion.curve,
                  width: 40,
                  height: 22,
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    color: widget.value
                        ? (hovered ? colors.accentHover : colors.accent)
                        : (hovered
                              ? Color.lerp(
                                  colors.activeItemBg,
                                  colors.textPrimary,
                                  0.08,
                                )!
                              : colors.activeItemBg),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: widget.value ? colors.accent : colors.borderStrong,
                    ),
                  ),
                  child: AnimatedAlign(
                    duration: PikoMotion.snappy,
                    curve: PikoMotion.spring,
                    alignment: widget.value
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: AnimatedContainer(
                      duration: PikoMotion.instant,
                      curve: PikoMotion.curve,
                      width: pressed ? 18 : 15,
                      height: 15,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(7.5),
                      ),
                    ),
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

/// Reusable Settings row with title, helper description, and trailing widget.
class PikoSettingTile extends StatelessWidget {
  const PikoSettingTile({
    super.key,
    required this.title,
    this.description,
    required this.trailing,
    this.leading,
    this.danger = false,
    this.compact = false,
  });

  final String title;
  final String? description;
  final Widget trailing;
  final Widget? leading;
  final bool danger;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 6 : 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          if (leading != null) ...<Widget>[leading!, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: TextStyle(
                    color: danger ? colors.danger : colors.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (description != null) ...<Widget>[
                  const SizedBox(height: 3),
                  Text(
                    description!,
                    style: TextStyle(
                      color: colors.textMuted,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 16),
          trailing,
        ],
      ),
    );
  }
}

class PikoSettingsSectionTarget {
  const PikoSettingsSectionTarget({
    required this.id,
    required this.title,
    required this.context,
  });

  final String id;
  final String title;
  final BuildContext context;
}

/// Collects visible settings sections so a settings sidebar can build its
/// section tree from the widgets that are actually rendered.
class PikoSettingsSectionRegistry extends ChangeNotifier {
  final Map<Object, (String, BuildContext)> _sections =
      <Object, (String, BuildContext)>{};
  bool _notificationScheduled = false;
  bool _disposed = false;

  List<PikoSettingsSectionTarget> get targets {
    final ordered = _sections.values.toList(growable: false);
    final order = <BuildContext, int>{
      for (var index = 0; index < ordered.length; index++)
        ordered[index].$2: index,
    };
    ordered.sort((first, second) {
      final firstTop = _verticalPosition(first.$2);
      final secondTop = _verticalPosition(second.$2);
      if (firstTop == null) {
        return secondTop == null
            ? order[first.$2]!.compareTo(order[second.$2]!)
            : 1;
      }
      if (secondTop == null) return -1;
      final positionOrder = firstTop.compareTo(secondTop);
      return positionOrder != 0
          ? positionOrder
          : order[first.$2]!.compareTo(order[second.$2]!);
    });
    final occurrences = <String, int>{};
    return <PikoSettingsSectionTarget>[
      for (final (title, context) in ordered)
        () {
          final base = title
              .toLowerCase()
              .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
              .replaceAll(RegExp(r'^-|-$'), '');
          final key = base.isEmpty ? 'section' : base;
          final occurrence = (occurrences[key] ?? 0) + 1;
          occurrences[key] = occurrence;
          return PikoSettingsSectionTarget(
            id: '$key-$occurrence',
            title: title,
            context: context,
          );
        }(),
    ];
  }

  double? _verticalPosition(BuildContext context) {
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize) {
      return null;
    }
    return renderObject.localToGlobal(Offset.zero).dy;
  }

  void register(Object token, String title, BuildContext context) {
    _sections[token] = (title, context);
    _scheduleNotification();
  }

  void unregister(Object token) {
    if (_sections.remove(token) != null) _scheduleNotification();
  }

  void _scheduleNotification() {
    if (_notificationScheduled || _disposed) return;
    _notificationScheduled = true;
    scheduleMicrotask(() {
      _notificationScheduled = false;
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _sections.clear();
    super.dispose();
  }
}

class PikoSettingsSectionScope
    extends InheritedNotifier<PikoSettingsSectionRegistry> {
  const PikoSettingsSectionScope({
    super.key,
    required this.registry,
    required super.child,
  }) : super(notifier: registry);

  final PikoSettingsSectionRegistry registry;

  static PikoSettingsSectionRegistry? maybeOf(BuildContext context) {
    final widget = context
        .getElementForInheritedWidgetOfExactType<PikoSettingsSectionScope>()
        ?.widget;
    return widget is PikoSettingsSectionScope ? widget.registry : null;
  }
}

class PikoSettingsSection extends StatefulWidget {
  const PikoSettingsSection({
    super.key,
    required this.title,
    required this.child,
    this.description,
    this.compactHeading = false,
    this.showDivider = true,
  });

  final String title;
  final String? description;
  final Widget child;
  final bool compactHeading;
  final bool showDivider;

  @override
  State<PikoSettingsSection> createState() => _PikoSettingsSectionState();
}

class _PikoSettingsSectionState extends State<PikoSettingsSection> {
  final Object _token = Object();
  PikoSettingsSectionRegistry? _registry;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextRegistry = PikoSettingsSectionScope.maybeOf(context);
    if (identical(nextRegistry, _registry)) return;
    _registry?.unregister(_token);
    _registry = nextRegistry;
    _registry?.register(_token, widget.title, context);
  }

  @override
  void didUpdateWidget(covariant PikoSettingsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.title != widget.title) {
      _registry?.register(_token, widget.title, context);
    }
  }

  @override
  void dispose() {
    _registry?.unregister(_token);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (widget.showDivider) ...<Widget>[
          Divider(height: 1, thickness: 1, color: colors.border),
          const SizedBox(height: 14),
        ],
        Text(
          widget.compactHeading ? widget.title.toUpperCase() : widget.title,
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: widget.compactHeading ? 11 : 18,
            fontWeight: FontWeight.w800,
            letterSpacing: widget.compactHeading ? 0.75 : -0.25,
          ),
        ),
        if (widget.description != null) ...<Widget>[
          const SizedBox(height: 5),
          Text(
            widget.description!,
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 13,
              height: 1.35,
            ),
          ),
        ],
        const SizedBox(height: 14),
        widget.child,
      ],
    );
  }
}

class PikoSettingsField extends StatelessWidget {
  const PikoSettingsField({
    super.key,
    required this.label,
    required this.child,
    this.description,
    this.stackControl = false,
    this.alignControlStart = false,
  });

  final String label;
  final String? description;
  final Widget child;
  final bool stackControl;
  final bool alignControlStart;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = !stackControl && constraints.maxWidth >= 520;
        final details = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (description != null) ...<Widget>[
              const SizedBox(height: 3),
              Text(
                description!,
                style: TextStyle(color: colors.textMuted, fontSize: 11.5),
              ),
            ],
          ],
        );
        final control = ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: wide
                ? (constraints.maxWidth * .52).clamp(180, 320)
                : constraints.maxWidth,
          ),
          child: child,
        );
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Expanded(child: details),
              const SizedBox(width: 20),
              control,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            details,
            const SizedBox(height: 7),
            Align(
              alignment: alignControlStart
                  ? Alignment.centerLeft
                  : Alignment.centerRight,
              child: control,
            ),
          ],
        );
      },
    );
  }
}
