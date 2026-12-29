import 'package:material_ui/material_ui.dart';

import '../../../core/models/command.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../ui/piko_ui.dart';

/// Filter token representing all commands vs built-in vs a specific bot.
const String kSlashFilterAll = '__all__';
const String kSlashFilterBuiltIn = 'built_in';

/// Two-pane slash command autocomplete popup displayed
/// directly above the message composer when the draft begins with `/`.
class SlashCommandMenu extends StatelessWidget {
  const SlashCommandMenu({
    super.key,
    required this.allCommands,
    required this.filteredCommands,
    required this.selectedFilterKey,
    required this.selectedIndex,
    required this.onSelectFilter,
    required this.onHoverIndex,
    required this.onPickCommand,
  });

  final List<YapinCommand> allCommands;
  final List<YapinCommand> filteredCommands;
  final String selectedFilterKey;
  final int selectedIndex;
  final ValueChanged<String> onSelectFilter;
  final ValueChanged<int> onHoverIndex;
  final ValueChanged<YapinCommand> onPickCommand;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;

    // Preserve bot order for the left icon rail.
    final botGroups = <String, YapinCommand>{};
    for (final cmd in allCommands) {
      if (!cmd.isBuiltIn) {
        botGroups.putIfAbsent(cmd.groupKey, () => cmd);
      }
    }

    // Group currently filtered commands by bot / built-in while tracking flat
    // selection indices for keyboard navigation.
    final sections = <(String label, String key, YapinCommand sample, List<(int flatIndex, YapinCommand cmd)>)>[];
    final byGroup = <String, List<(int, YapinCommand)>>{};
    final sampleByGroup = <String, YapinCommand>{};
    for (var i = 0; i < filteredCommands.length; i++) {
      final cmd = filteredCommands[i];
      sampleByGroup.putIfAbsent(cmd.groupKey, () => cmd);
      byGroup.putIfAbsent(cmd.groupKey, () => <(int, YapinCommand)>[]).add((i, cmd));
    }
    byGroup.forEach((key, items) {
      final sample = sampleByGroup[key]!;
      sections.add((sample.botName.toUpperCase(), key, sample, items));
    });

    return Container(
      constraints: const BoxConstraints(maxHeight: 332),
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(PikoRadii.lg),
        border: Border.all(color: colors.borderStrong),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 20,
            offset: Offset(0, -4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Left 46px bot/category icon rail.
          Container(
            width: 46,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: colors.railBg,
              border: Border(right: BorderSide(color: colors.border)),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _RailFilterIcon(
                    key: const ValueKey<String>('slash-filter-all'),
                    tooltip: 'All commands',
                    selected: selectedFilterKey == kSlashFilterAll,
                    onTap: () => onSelectFilter(kSlashFilterAll),
                    child: Text(
                      '/',
                      style: TextStyle(
                        color: selectedFilterKey == kSlashFilterAll
                            ? Colors.white
                            : colors.textSecondary,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  _RailFilterIcon(
                    key: const ValueKey<String>('slash-filter-built-in'),
                    tooltip: 'Built-In',
                    selected: selectedFilterKey == kSlashFilterBuiltIn,
                    onTap: () => onSelectFilter(kSlashFilterBuiltIn),
                    child: Icon(
                      Icons.auto_awesome_rounded,
                      size: 16,
                      color: selectedFilterKey == kSlashFilterBuiltIn
                          ? Colors.white
                          : colors.textSecondary,
                    ),
                  ),
                  if (botGroups.isNotEmpty) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Divider(color: colors.border, height: 1),
                    ),
                    for (final entry in botGroups.entries) ...<Widget>[
                      _RailFilterIcon(
                        tooltip: entry.value.botName,
                        selected: selectedFilterKey == entry.key,
                        onTap: () => onSelectFilter(entry.key),
                        child: _BotMiniAvatar(
                          sample: entry.value,
                          size: 28,
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                  ],
                ],
              ),
            ),
          ),
          // Right grouped command list.
          Expanded(
            child: filteredCommands.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        'No matching commands',
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    shrinkWrap: true,
                    children: <Widget>[
                      for (final (label, _, sample, items) in sections) ...<Widget>[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                          child: Row(
                            children: <Widget>[
                              if (sample.isBuiltIn)
                                Icon(
                                  Icons.auto_awesome_rounded,
                                  size: 13,
                                  color: colors.textMuted,
                                )
                              else
                                _BotMiniAvatar(sample: sample, size: 15),
                              const SizedBox(width: 6),
                              Text(
                                label,
                                style: TextStyle(
                                  color: colors.textMuted,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ],
                          ),
                        ),
                        for (final (flatIndex, cmd) in items)
                          _CommandRow(
                            command: cmd,
                            selected: flatIndex == selectedIndex,
                            onEnter: () => onHoverIndex(flatIndex),
                            onTap: () => onPickCommand(cmd),
                          ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _RailFilterIcon extends StatelessWidget {
  const _RailFilterIcon({
    super.key,
    required this.tooltip,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return PikoTooltip(
      label: tooltip,
      direction: PikoTooltipDirection.right,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          if (selected)
            Positioned(
              left: 0,
              child: Container(
                width: 3,
                height: 18,
                decoration: BoxDecoration(
                  color: colors.accent,
                  borderRadius: const BorderRadius.horizontal(
                    right: Radius.circular(3),
                  ),
                ),
              ),
            ),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: onTap,
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: selected ? colors.accent : colors.composerBg,
                  borderRadius: BorderRadius.circular(selected ? 9 : 15),
                ),
                alignment: Alignment.center,
                clipBehavior: Clip.antiAlias,
                child: child,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BotMiniAvatar extends StatelessWidget {
  const _BotMiniAvatar({
    required this.sample,
    required this.size,
  });

  final YapinCommand sample;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final url = YapinMediaUrlBuilder.resolve('avatars', sample.botAvatarPath);
    if (url != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(size / 2),
        child: Image.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _fallback(colors),
        ),
      );
    }
    return _fallback(colors);
  }

  Widget _fallback(PikoColors colors) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colors.accentSoft,
        borderRadius: BorderRadius.circular(size / 2),
      ),
      alignment: Alignment.center,
      child: Text(
        sample.botInitials,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: size * 0.42,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _CommandRow extends StatelessWidget {
  const _CommandRow({
    required this.command,
    required this.selected,
    required this.onEnter,
    required this.onTap,
  });

  final YapinCommand command;
  final bool selected;
  final VoidCallback onEnter;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => onEnter(),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? colors.activeItemBg : Colors.transparent,
            borderRadius: BorderRadius.circular(PikoRadii.sm),
          ),
          child: Row(
            children: <Widget>[
              if (command.isBuiltIn)
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: colors.composerBg,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    size: 15,
                    color: colors.textSecondary,
                  ),
                )
              else
                _BotMiniAvatar(sample: command, size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Wrap(
                      spacing: 5,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          '${command.prefix}${command.name}',
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        for (final opt in command.options)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: colors.railBg,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: opt.required
                                    ? colors.borderStrong
                                    : colors.border,
                              ),
                            ),
                            child: Text(
                              opt.required ? opt.name : '${opt.name}?',
                              style: TextStyle(
                                color: opt.required
                                    ? colors.textPrimary
                                    : colors.textMuted,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (command.description.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 1),
                      Text(
                        command.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                command.botName,
                style: TextStyle(
                  color: colors.textMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
