import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/server.dart';
import '../../../ui/piko_ui.dart';

/// Compact list of the server's configured links, shown above the channel
/// list. Each link is one row; tapping the row opens the link in the
/// external browser.
class ServerLinksBar extends StatelessWidget {
  const ServerLinksBar({super.key, required this.links, this.onOpenLink});

  final List<ServerLink> links;
  final ValueChanged<String>? onOpenLink;

  @override
  Widget build(BuildContext context) {
    if (links.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (var i = 0; i < links.length; i++)
            _ServerLinkRow(
              label: _labelFor(links[i]),
              onTap: onOpenLink == null
                  ? null
                  : () => onOpenLink!(links[i].url),
            ),
        ],
      ),
    );
  }
}

String _labelFor(ServerLink link) {
  if (link.label.isNotEmpty) return link.label;
  final host = Uri.tryParse(link.url)?.host ?? link.url;
  return host.startsWith('www.') ? host.substring(4) : host;
}

class _ServerLinkRow extends StatefulWidget {
  const _ServerLinkRow({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  State<_ServerLinkRow> createState() => _ServerLinkRowState();
}

class _ServerLinkRowState extends State<_ServerLinkRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final bg = _hovered ? colors.hoverBg : Colors.transparent;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Semantics(
        button: true,
        label: 'Open ${widget.label} in your browser',
        child: MouseRegion(
          cursor: widget.onTap == null
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: PikoMotion.fast,
              curve: PikoMotion.curve,
              constraints: const BoxConstraints(minHeight: 32),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(PikoRadii.sm),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    LucideIcons.externalLink,
                    size: 16,
                    color: _hovered ? colors.textPrimary : colors.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AnimatedDefaultTextStyle(
                      duration: PikoMotion.fast,
                      curve: PikoMotion.curve,
                      style: TextStyle(
                        color: _hovered
                            ? colors.textPrimary
                            : colors.textSecondary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w400,
                      ),
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
