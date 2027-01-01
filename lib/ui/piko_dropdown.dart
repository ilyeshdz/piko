import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'piko_input.dart';
import 'piko_popover_menu.dart';
import 'tokens.dart';

/// Desktop dropdown select backed by [showPikoPopoverMenu].
class PikoDropdown<T> extends StatefulWidget {
  const PikoDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.labelBuilder,
    required this.onChanged,
    this.width,
    this.expand = false,
    this.enabled = true,
    this.leadingBuilder,
    this.searchable = false,
    this.searchLabel = 'Search options',
    this.searchHintText = 'Type to search…',
    this.semanticLabel,
  });

  final T value;
  final List<T> items;
  final String Function(T value) labelBuilder;
  final ValueChanged<T>? onChanged;
  final double? width;
  final bool expand;
  final bool enabled;
  final Widget? Function(T value)? leadingBuilder;
  final bool searchable;
  final String searchLabel;
  final String searchHintText;
  final String? semanticLabel;

  @override
  State<PikoDropdown<T>> createState() => _PikoDropdownState<T>();
}

class _PikoDropdownState<T> extends State<PikoDropdown<T>> {
  bool _hovered = false;
  bool _focused = false;
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _openMenu() {
    final onChanged = widget.onChanged;
    if (!widget.enabled || onChanged == null) return;
    final box = context.findRenderObject() as RenderBox?;
    if (widget.searchable && box != null) {
      final anchor = pikoPopoverLocalRect(
        context,
        box.localToGlobal(Offset.zero) & box.size,
      );
      showPikoPopover<void>(
        context: context,
        barrierLabel: 'Dismiss ${widget.searchLabel.toLowerCase()} menu',
        builder: (dialogContext) => LayoutBuilder(
          builder: (context, constraints) {
            final viewport = constraints.biggest;
            final width = math.min(
              widget.width ?? math.max(box.size.width, 320),
              math.max(0.0, viewport.width - 24),
            );
            final maxLeft = math.max(12.0, viewport.width - width - 12);
            final left = anchor.left.clamp(12.0, maxLeft).toDouble();
            final top = (anchor.bottom + 6)
                .clamp(12.0, math.max(12.0, viewport.height - 12))
                .toDouble();
            final availableHeight = math.max(0.0, viewport.height - top - 12);
            final rect = Rect.fromLTWH(
              left,
              top,
              width,
              math.min(392, availableHeight),
            );
            return Stack(
              children: <Widget>[
                Positioned.fromRect(
                  rect: rect,
                  child: PikoPopoverSurface(
                    width: rect.width,
                    padding: const EdgeInsets.all(8),
                    clipBehavior: Clip.antiAlias,
                    child: SizedBox(
                      height: math.max(0, rect.height - 16),
                      child: _SearchableDropdownMenu<T>(
                        items: widget.items,
                        value: widget.value,
                        labelBuilder: widget.labelBuilder,
                        searchLabel: widget.searchLabel,
                        searchHintText: widget.searchHintText,
                        leadingBuilder: widget.leadingBuilder,
                        onSelected: (value) {
                          onChanged(value);
                          Navigator.of(dialogContext).pop();
                        },
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      );
      return;
    }
    final origin = box != null
        ? box.localToGlobal(Offset(0, box.size.height + 6))
        : Offset.zero;
    final menuWidth = widget.width ?? math.max(box?.size.width ?? 180, 180.0);

    showPikoPopoverMenu(
      context: context,
      position: origin,
      width: menuWidth,
      entries: widget.items
          .map(
            (item) => PikoMenuEntry(
              label: widget.labelBuilder(item),
              icon: item == widget.value ? LucideIcons.check : null,
              leadingWidget: widget.leadingBuilder?.call(item),
              onTap: () => onChanged(item),
            ),
          )
          .toList(),
      maxVisibleItems: 8,
      openBelow: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final interactive = widget.enabled && widget.onChanged != null;

    return Semantics(
      button: true,
      enabled: interactive,
      label: widget.semanticLabel == null
          ? 'Choose ${widget.labelBuilder(widget.value)}'
          : '${widget.semanticLabel}: ${widget.labelBuilder(widget.value)}',
      child: Focus(
        focusNode: _focusNode,
        canRequestFocus: interactive,
        onFocusChange: (focused) => setState(() => _focused = focused),
        onKeyEvent: (_, event) {
          if (interactive &&
              event is KeyDownEvent &&
              (event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.space ||
                  event.logicalKey == LogicalKeyboardKey.arrowDown)) {
            _openMenu();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: MouseRegion(
          cursor: interactive
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onEnter: interactive ? (_) => setState(() => _hovered = true) : null,
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: interactive
                ? () {
                    _focusNode.requestFocus();
                    _openMenu();
                  }
                : null,
            child: AnimatedOpacity(
              opacity: interactive ? 1 : 0.5,
              duration: PikoMotion.fast,
              curve: PikoMotion.curve,
              child: AnimatedContainer(
                duration: PikoMotion.fast,
                curve: PikoMotion.curve,
                width: widget.width,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: _hovered && interactive
                      ? colors.hoverBg
                      : colors.composerBg,
                  borderRadius: BorderRadius.circular(PikoRadii.md),
                  border: Border.all(
                    color: (_hovered || _focused) && interactive
                        ? colors.accent
                        : colors.borderStrong,
                  ),
                ),
                child: Row(
                  mainAxisSize: widget.expand
                      ? MainAxisSize.max
                      : MainAxisSize.min,
                  children: <Widget>[
                    if (widget.leadingBuilder?.call(widget.value)
                        case final leading?) ...[
                      leading,
                      const SizedBox(width: 8),
                    ],
                    if (widget.expand)
                      Expanded(
                        child: Text(
                          widget.labelBuilder(widget.value),
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 13,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      )
                    else
                      Flexible(
                        child: Text(
                          widget.labelBuilder(widget.value),
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 13,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    const SizedBox(width: 8),
                    Icon(
                      LucideIcons.chevronDown,
                      size: 16,
                      color: colors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchableDropdownMenu<T> extends StatefulWidget {
  const _SearchableDropdownMenu({
    required this.items,
    required this.value,
    required this.labelBuilder,
    required this.searchLabel,
    required this.searchHintText,
    required this.onSelected,
    this.leadingBuilder,
  });

  final List<T> items;
  final T value;
  final String Function(T value) labelBuilder;
  final String searchLabel;
  final String searchHintText;
  final ValueChanged<T> onSelected;
  final Widget? Function(T value)? leadingBuilder;

  @override
  State<_SearchableDropdownMenu<T>> createState() =>
      _SearchableDropdownMenuState<T>();
}

class _SearchableDropdownMenuState<T>
    extends State<_SearchableDropdownMenu<T>> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final query = _searchController.text.trim().toLowerCase();
    final matches = widget.items
        .where(
          (item) => widget.labelBuilder(item).toLowerCase().contains(query),
        )
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        PikoInput(
          label: widget.searchLabel,
          hintText: widget.searchHintText,
          prefixIcon: LucideIcons.search,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          controller: _searchController,
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Semantics(
            liveRegion: true,
            label: '${matches.length} options found',
            child: matches.isEmpty
                ? Center(
                    child: Text(
                      'No options match that search.',
                      style: TextStyle(color: colors.textMuted, fontSize: 12),
                    ),
                  )
                : ListView.builder(
                    itemCount: matches.length,
                    itemBuilder: (context, index) {
                      final item = matches[index];
                      return _SearchableDropdownOption<T>(
                        label: widget.labelBuilder(item),
                        selected: item == widget.value,
                        leading: widget.leadingBuilder?.call(item),
                        onPressed: () => widget.onSelected(item),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

class _SearchableDropdownOption<T> extends StatefulWidget {
  const _SearchableDropdownOption({
    required this.label,
    required this.selected,
    required this.onPressed,
    this.leading,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;
  final Widget? leading;

  @override
  State<_SearchableDropdownOption<T>> createState() =>
      _SearchableDropdownOptionState<T>();
}

class _SearchableDropdownOptionState<T>
    extends State<_SearchableDropdownOption<T>> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.label,
      child: Focus(
        onFocusChange: (focused) => setState(() => _focused = focused),
        onKeyEvent: (_, event) {
          if (event is KeyDownEvent &&
              (event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.space)) {
            widget.onPressed();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onPressed,
            child: Container(
              constraints: const BoxConstraints(minHeight: 38),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: _hovered || _focused
                    ? colors.hoverBg
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(PikoRadii.sm),
                border: _focused ? Border.all(color: colors.accent) : null,
              ),
              child: Row(
                children: <Widget>[
                  if (widget.leading != null) ...<Widget>[
                    widget.leading!,
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      widget.label,
                      style: TextStyle(color: colors.textPrimary, fontSize: 13),
                    ),
                  ),
                  if (widget.selected)
                    Icon(LucideIcons.check, size: 15, color: colors.accent),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
