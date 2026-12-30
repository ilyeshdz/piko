import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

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
    this.danger = false,
    this.compact = false,
  });

  final String title;
  final String? description;
  final Widget trailing;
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

class PikoSettingsSection extends StatelessWidget {
  const PikoSettingsSection({
    super.key,
    required this.title,
    required this.child,
    this.description,
  });

  final String title;
  final String? description;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Divider(height: 1, thickness: 1, color: colors.border),
        const SizedBox(height: 14),
        Text(
          title,
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.25,
          ),
        ),
        if (description != null) ...<Widget>[
          const SizedBox(height: 5),
          Text(
            description!,
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 13,
              height: 1.35,
            ),
          ),
        ],
        const SizedBox(height: 14),
        child,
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
  });

  final String label;
  final String? description;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 520;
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
            Align(alignment: Alignment.centerRight, child: control),
          ],
        );
      },
    );
  }
}
