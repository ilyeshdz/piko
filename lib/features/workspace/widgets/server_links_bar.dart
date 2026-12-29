import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/server.dart';
import '../../../ui/piko_ui.dart';
import '../../auth/auth_controller.dart';

/// Compact row of the server's configured links, shown above the channel list.
class ServerLinksBar extends ConsumerWidget {
  const ServerLinksBar({super.key, required this.links});

  final List<ServerLink> links;

  String _labelFor(ServerLink link) {
    if (link.label.isNotEmpty) return link.label;
    final host = Uri.tryParse(link.url)?.host ?? link.url;
    return host.startsWith('www.') ? host.substring(4) : host;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (links.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 2),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: <Widget>[
          for (final link in links)
            PikoButton(
              label: _labelFor(link),
              size: PikoButtonSize.sm,
              variant: PikoButtonVariant.secondary,
              icon: LucideIcons.externalLink,
              onPressed: () => ref
                  .read(nativeBrowserBridgeProvider)
                  .openExternalUrl(link.url),
            ),
        ],
      ),
    );
  }
}
