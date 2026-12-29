import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/piko_ui.dart';
import '../workspace_state.dart';

/// Quick Switcher modal (`⌘K`) to jump cleanly across servers, channels, and DMs.
class QuickSwitcherDialog extends StatefulWidget {
  const QuickSwitcherDialog({
    super.key,
    required this.state,
    required this.onSelectChannel,
    required this.onSelectServer,
  });

  final WorkspaceState state;
  final ValueChanged<String> onSelectChannel;
  final ValueChanged<String> onSelectServer;

  static Future<void> show({
    required BuildContext context,
    required WorkspaceState state,
    required ValueChanged<String> onSelectChannel,
    required ValueChanged<String> onSelectServer,
  }) {
    return showPikoDialog<void>(
      context: context,
      barrierLabel: 'Quick switcher',
      barrierColor: Colors.black.withValues(alpha: 0.55),
      builder: (_) => QuickSwitcherDialog(
        state: state,
        onSelectChannel: onSelectChannel,
        onSelectServer: onSelectServer,
      ),
    );
  }

  @override
  State<QuickSwitcherDialog> createState() => _QuickSwitcherDialogState();
}

class _QuickSwitcherDialogState extends State<QuickSwitcherDialog> {
  final _controller = TextEditingController();
  int _selectedIndex = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<_QuickItem> _buildResults() {
    final query = _controller.text.trim().toLowerCase();
    final state = widget.state;
    final items = <_QuickItem>[];

    for (final c in state.channels) {
      if (!c.isTextLike || !state.canViewChannel(c)) continue;
      final title = c.resolveTitle(state.currentUserId, state.profiles);
      final serverName = state.serverNameFor(c.serverId);
      if (query.isEmpty ||
          title.toLowerCase().contains(query) ||
          serverName.toLowerCase().contains(query)) {
        items.add(
          _QuickItem(
            icon: PikoChannelIcon.iconFor(c),
            title: title,
            subtitle: serverName,
            onSelect: () => widget.onSelectChannel(c.id),
          ),
        );
      }
    }

    for (final dm in state.dmChannels) {
      final title = dm.resolveTitle(state.currentUserId, state.profiles);
      if (query.isEmpty || title.toLowerCase().contains(query)) {
        items.add(
          _QuickItem(
            icon: LucideIcons.atSign,
            title: title,
            subtitle: 'Direct Message',
            onSelect: () => widget.onSelectChannel(dm.id),
          ),
        );
      }
    }

    for (final s in state.servers) {
      if (query.isEmpty || s.name.toLowerCase().contains(query)) {
        items.add(
          _QuickItem(
            icon: LucideIcons.server,
            title: s.name,
            subtitle: 'Server',
            onSelect: () => widget.onSelectServer(s.id),
          ),
        );
      }
    }

    return items.take(18).toList();
  }

  void _activate(_QuickItem item) {
    Navigator.of(context).pop();
    item.onSelect();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final results = _buildResults();
    final safeIdx = results.isEmpty
        ? 0
        : _selectedIndex.clamp(0, results.length - 1);

    return PikoModalFrame(
      maxWidth: 520,
      borderRadius: PikoRadii.lg,
      padding: const EdgeInsets.all(14),
      child: Focus(
        onKeyEvent: (_, event) {
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
            setState(
              () => _selectedIndex = results.isEmpty
                  ? 0
                  : (safeIdx + 1) % results.length,
            );
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
            setState(
              () => _selectedIndex = results.isEmpty
                  ? 0
                  : (safeIdx - 1 + results.length) % results.length,
            );
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.enter &&
              results.isNotEmpty) {
            _activate(results[safeIdx]);
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
              PikoInput(
                controller: _controller,
                autofocus: true,
                hintText: 'Jump to a server, channel, or DM…',
                prefixIcon: LucideIcons.search,
                suffix: const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[PikoKeycap('ESC')],
                  ),
                ),
                onChanged: (_) => setState(() => _selectedIndex = 0),
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: results.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No matching servers or channels.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 13,
                          ),
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: results.length,
                        itemBuilder: (context, index) {
                          final item = results[index];
                          final selected = index == safeIdx;
                          return MouseRegion(
                            cursor: SystemMouseCursors.click,
                            onEnter: (_) =>
                                setState(() => _selectedIndex = index),
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _activate(item),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? colors.activeItemBg
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(
                                    PikoRadii.sm,
                                  ),
                                ),
                                child: Row(
                                  children: <Widget>[
                                    Icon(
                                      item.icon,
                                      size: 16,
                                      color: selected
                                          ? colors.textPrimary
                                          : colors.textMuted,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        item.title,
                                        style: TextStyle(
                                          color: colors.textPrimary,
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Text(
                                      item.subtitle,
                                      style: TextStyle(
                                        color: colors.textMuted,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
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
    );
  }
}

class _QuickItem {
  const _QuickItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onSelect,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onSelect;
}
