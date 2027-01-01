import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/channel.dart';
import '../../../core/models/server.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../ui/piko_ui.dart';
import '../workspace_channel_navigation.dart';
import '../workspace_controller.dart';
import '../workspace_state.dart';
import 'message_formatters.dart';

class ServerLobbyView extends ConsumerWidget {
  const ServerLobbyView({
    super.key,
    required this.server,
    required this.onOpenLink,
    required this.onOpenMember,
  });

  final YapinServer server;
  final ValueChanged<String> onOpenLink;
  final void Function(String, Offset) onOpenMember;

  static const _mainSections = ['about', 'channels', 'faq'];
  static const _sideSections = ['rules', 'staff', 'links'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(workspaceControllerProvider);
    final lobby = ref.watch(serverLobbyProvider(server.id));
    final content =
        ref.watch(serverLobbyContentProvider(server.id)).asData?.value ??
        const <String, dynamic>{};
    final controller = ref.read(workspaceControllerProvider.notifier);
    final colors = context.pikoColors;
    return ColoredBox(
      color: colors.chatBg,
      child: lobby.when(
        loading: () => const Center(child: PikoSpinner()),
        error: (error, _) => Center(
          child: PikoButton(
            label: 'Retry loading lobby',
            onPressed: () => ref.invalidate(serverLobbyProvider(server.id)),
          ),
        ),
        data: (data) {
          if (data['enabled'] != true) {
            return Center(
              child: Text(
                'The server lobby is disabled.',
                style: TextStyle(color: colors.textMuted),
              ),
            );
          }
          final style = data['style'] is Map ? data['style'] as Map : const {};
          final configured = data['sections'] is List
              ? (data['sections'] as List).whereType<Map>()
              : const <Map>[];
          final sections = <String, Map>{
            for (final section in configured)
              if (section['id'] case final String id) id: section,
          };
          for (final id in [..._mainSections, ..._sideSections]) {
            sections.putIfAbsent(
              id,
              () => {'on': id != 'staff' || data['show_staff'] != false},
            );
          }
          final channels = {
            for (final channel in state.channels)
              if (channel.serverId == server.id &&
                  !channel.isThread &&
                  state.canViewChannel(channel))
                channel.id: channel,
          };
          final ids = data['featured'] is List
              ? (data['featured'] as List).whereType<String>()
              : const <String>[];
          final featured = ids
              .map((id) => channels[id])
              .whereType<YapinChannel>()
              .toList();
          final jumpIn =
              channels.values
                  .where(
                    (channel) =>
                        channel.kind == 'text' &&
                        !channel.isTicket &&
                        channel.id != server.rulesChannelId,
                  )
                  .toList()
                ..sort(
                  (a, b) => (b.lastMessageAt?.millisecondsSinceEpoch ?? 0)
                      .compareTo(a.lastMessageAt?.millisecondsSinceEpoch ?? 0),
                );
          final buttons = style['buttons'] is List
              ? (style['buttons'] as List).whereType<Map>()
              : const <Map>[];
          final accent =
              parseHexColor(
                style['accent'] is String ? style['accent'] as String : null,
              ) ??
              colors.accent;
          final centered =
              style['align'] == 'center' ||
              (style['align'] == null && style['preset'] == 'spotlight');
          final heroHeight = switch (style['hero'] ?? style['preset']) {
            'short' || 'compact' => 100.0,
            'tall' || 'magazine' => 218.0,
            _ => 154.0,
          };
          final banner = YapinMediaUrlBuilder.resolve(
            'banners',
            server.bannerPath,
          );
          return LayoutBuilder(
            builder: (context, constraints) {
              final wide =
                  constraints.maxWidth >= 740 && style['desktop'] != 'stack';
              final main = <Widget>[], side = <Widget>[];
              final order = sections.keys.toList();
              final phone = style['phone'];
              if (!wide && phone is List) {
                final positions = <String, int>{
                  for (var index = 0; index < phone.length; index++)
                    if (phone[index] is String) phone[index] as String: index,
                };
                final original = {
                  for (var index = 0; index < order.length; index++)
                    order[index]: index,
                };
                order.sort(
                  (a, b) => (positions[a] ?? phone.length + original[a]!)
                      .compareTo(positions[b] ?? phone.length + original[b]!),
                );
              }
              for (final id in order) {
                final settings = sections[id]!;
                if (settings['on'] == false) continue;
                final section = _section(
                  context,
                  state,
                  id,
                  settings,
                  data,
                  content,
                  channels,
                  featured.isEmpty ? jumpIn.take(4).toList() : featured,
                  controller.selectChannel,
                );
                if (section == null) continue;
                final isSide = settings['side'] is bool
                    ? settings['side'] as bool
                    : _sideSections.contains(id);
                (wide && isSide ? side : main).add(
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: style['cards'] == 'outline'
                            ? colors.chatBg
                            : colors.surfaceElevated,
                        border: Border.all(color: colors.border),
                        borderRadius: BorderRadius.circular(PikoRadii.lg),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: section,
                      ),
                    ),
                  ),
                );
              }

              return SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1050),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (banner != null)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(PikoRadii.lg),
                            child: SizedBox(
                              height: heroHeight,
                              child: Image(
                                gaplessPlayback: true,
                                image: PikoImageCache.decorativeProvider(
                                  banner,
                                  paused: !TickerMode.valuesOf(context).enabled,
                                  maxWidth: 1024,
                                  maxHeight: 512,
                                ),
                                fit: BoxFit.cover,
                                filterQuality: FilterQuality.low,
                                alignment: Alignment(
                                  server.bannerX / 50 - 1,
                                  server.bannerY / 50 - 1,
                                ),
                                errorBuilder: (_, _, _) =>
                                    ColoredBox(color: colors.surfaceElevated),
                              ),
                            ),
                          ),
                        Container(
                          padding: const EdgeInsets.all(18),
                          margin: const EdgeInsets.only(bottom: 14),
                          decoration: BoxDecoration(
                            color: style['bg'] == 'glow'
                                ? Color.alphaBlend(
                                    accent.withValues(alpha: .10),
                                    colors.surfaceElevated,
                                  )
                                : colors.surfaceElevated,
                            borderRadius: BorderRadius.circular(PikoRadii.lg),
                          ),
                          child: Column(
                            crossAxisAlignment: centered
                                ? CrossAxisAlignment.center
                                : CrossAxisAlignment.start,
                            children: [
                              PikoServerIcon(
                                initials: server.initials,
                                size: 58,
                                imageUrl: YapinMediaUrlBuilder.resolve(
                                  'icons',
                                  server.iconPath,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                server.name,
                                style: TextStyle(
                                  color: colors.textPrimary,
                                  fontSize: 26,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (style['tagline'] case final String tagline
                                  when tagline.trim().isNotEmpty)
                                Text(
                                  tagline,
                                  textAlign: centered
                                      ? TextAlign.center
                                      : TextAlign.start,
                                  style: TextStyle(
                                    color: colors.textSecondary,
                                    fontSize: 16,
                                  ),
                                ),
                              if (server.description.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    server.description,
                                    textAlign: centered
                                        ? TextAlign.center
                                        : TextAlign.start,
                                    style: TextStyle(color: colors.textMuted),
                                  ),
                                ),
                              const SizedBox(height: 8),
                              Text(
                                '${server.memberCount} members',
                                style: TextStyle(
                                  color: colors.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                              if (buttons.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final button in buttons)
                                      if (button['label']
                                          case final String label
                                          when label.trim().isNotEmpty)
                                        if (channels.containsKey(
                                          button['channel'],
                                        ))
                                          PikoButton(
                                            label: label,
                                            onPressed: () =>
                                                ref.read(workspaceChannelNavigationProvider)(
                                                  button['channel'] as String,
                                                ),
                                          )
                                        else if (button['url']
                                            case final String url
                                            when Uri.tryParse(url)?.scheme ==
                                                    'https' &&
                                                Uri.tryParse(url)
                                                        ?.hasAuthority ==
                                                    true)
                                          PikoButton(
                                            label: label,
                                            icon: LucideIcons.externalLink,
                                            onPressed: () => onOpenLink(url),
                                          ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (wide && side.isNotEmpty && main.isNotEmpty)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 2,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: main,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: side,
                                ),
                              ),
                            ],
                          )
                        else ...[
                          ...main,
                          ...side,
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget? _section(
    BuildContext context,
    WorkspaceState state,
    String id,
    Map settings,
    Map<String, dynamic> data,
    Map<String, dynamic> content,
    Map<String, YapinChannel> channels,
    List<YapinChannel> featured,
    ValueChanged<String> select,
  ) {
    final colors = context.pikoColors;
    Widget rich(String body) => PikoRichText(
      text: body,
      onLinkTap: onOpenLink,
      baseStyle: TextStyle(color: colors.textSecondary, height: 1.45),
    );
    Widget block(String title, Widget child) =>
        PikoSettingsSection(title: title, child: child);
    switch (id) {
      case 'about':
        final about = data['about'];
        if (about is String && about.trim().isNotEmpty) {
          return block('About', rich(about));
        }
      case 'channels':
        if (featured.isNotEmpty) {
          return block(
            'Featured channels',
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final channel in featured)
                  PikoButton(
                    label: channel.name ?? 'Channel',
                    variant: PikoButtonVariant.secondary,
                    icon: channel.isForum
                        ? LucideIcons.messagesSquare
                        : channel.isVoice
                        ? LucideIcons.volume2
                        : LucideIcons.hash,
                    onPressed: () => select(channel.id),
                  ),
              ],
            ),
          );
        }
      case 'rules':
        final rules = channels[server.rulesChannelId];
        if (rules != null) {
          return block(
            'Rules',
            PikoButton(
              label: rules.name ?? 'Read the rules',
              icon: LucideIcons.bookOpen,
              variant: PikoButtonVariant.secondary,
              onPressed: () => select(rules.id),
            ),
          );
        }
      case 'faq':
        final faq = data['faq'];
        if (faq is List && faq.isNotEmpty) {
          return block(
            'FAQ',
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final item in faq.whereType<Map>())
                  if (item['q'] is String && item['a'] is String)
                    _LobbyQuestion(
                      question: item['q'] as String,
                      answer: rich(item['a'] as String),
                    ),
              ],
            ),
          );
        }
      case 'staff':
        final roles = settings['roles'] is List
            ? (settings['roles'] as List).whereType<String>().toSet()
            : <String>{};
        final staff = <(String, YapinRole?)>[(server.ownerId, null)];
        for (final member
            in (state.memberRolesByServer[server.id] ??
                    const <String, List<String>>{})
                .keys) {
          if (member == server.ownerId) continue;
          if (settings['bots'] == false &&
              state.profiles[member]?.badges.contains('bot') == true) {
            continue;
          }
          final assigned = state.rolesForMember(server.id, member);
          final role = assigned
              .where(
                (role) => roles.isNotEmpty
                    ? roles.contains(role.id)
                    : role.isManualRole &&
                          (role.manageServer ||
                              role.perms['administrator'] == true ||
                              role.perms['manage_server'] == true ||
                              role.manageMessages ||
                              role.perms['manage_messages'] == true),
              )
              .firstOrNull;
          if (role != null) staff.add((member, role));
        }
        staff.sort(
          (a, b) =>
              (b.$2?.position ?? 999999).compareTo(a.$2?.position ?? 999999),
        );
        return block(
          'Who runs it',
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (id, role) in staff.take(12))
                Builder(
                  builder: (context) => Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: PikoButton(
                      label:
                          '${state.profiles[id]?.effectiveName ?? (role == null ? 'Server owner' : 'Staff member')} · ${role?.name ?? 'Owner'}',
                      icon: role == null
                          ? LucideIcons.crown
                          : LucideIcons.shield,
                      variant: PikoButtonVariant.ghost,
                      onPressed: () {
                        final box = context.findRenderObject() as RenderBox?;
                        if (box != null) {
                          onOpenMember(
                            id,
                            box.localToGlobal(box.size.center(Offset.zero)),
                          );
                        }
                      },
                    ),
                  ),
                ),
            ],
          ),
        );
      case 'giveaways':
        final extras = content['extras'];
        final raw = extras is Map ? extras['giveaways'] : null;
        final giveaways = raw is List
            ? raw.whereType<Map>().where((entry) {
                final ends = DateTime.tryParse('${entry['ends_at']}');
                return ends != null &&
                    ends.isAfter(DateTime.now()) &&
                    channels.containsKey(entry['channel_id']);
              }).toList()
            : const <Map>[];
        if (giveaways.isNotEmpty) {
          return block(
            'Giveaways',
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in giveaways)
                  PikoButton(
                    label: entry['prize']?.toString() ?? 'Giveaway',
                    icon: LucideIcons.gift,
                    variant: PikoButtonVariant.secondary,
                    onPressed: () => select(entry['channel_id'] as String),
                  ),
              ],
            ),
          );
        }
      case 'feed':
        final raw = content['feed'];
        if (raw is List && raw.isNotEmpty) {
          return block(
            'Feed',
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final item in raw.whereType<Map>())
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (item['feed'] case final String feed)
                          Text(
                            feed,
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        if (item['title'] case final String title)
                          if (item['url'] case final String url
                              when Uri.tryParse(url)?.scheme == 'https' &&
                                  Uri.tryParse(url)?.hasAuthority == true)
                            PikoButton(
                              label: title,
                              icon: LucideIcons.externalLink,
                              variant: PikoButtonVariant.ghost,
                              onPressed: () => onOpenLink(url),
                            )
                          else
                            Text(
                              title,
                              style: TextStyle(
                                color: colors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        if (item['text'] case final String body) rich(body),
                      ],
                    ),
                  ),
              ],
            ),
          );
        }
      case 'leaderboard':
        final extras = content['extras'];
        final boards = <String, dynamic>{
          'Levels': extras is Map ? extras['leaderboard'] : null,
          'Messages': content['messages'],
          'Invites': content['invites'],
        };
        boards.removeWhere((_, rows) => rows is! List || rows.isEmpty);
        if (boards.isNotEmpty) {
          return block(
            'Leaderboard',
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final entry in boards.entries) ...[
                  Text(
                    entry.key,
                    style: TextStyle(color: colors.textMuted, fontSize: 12),
                  ),
                  for (final row in (entry.value as List).whereType<Map>().take(
                    10,
                  ))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              state.profiles[row['user_id']]?.effectiveName ??
                                  'Member',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: colors.textPrimary),
                            ),
                          ),
                          Text(
                            entry.key == 'Levels'
                                ? 'Level ${row['level'] ?? 0}'
                                : '${row['n'] ?? 0}',
                            style: TextStyle(color: colors.textMuted),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          );
        }
      case 'links':
        if (server.links.isNotEmpty) {
          return block(
            'Links',
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final link in server.links)
                  PikoButton(
                    label: link.label.isEmpty
                        ? Uri.tryParse(link.url)?.host ?? link.url
                        : link.label,
                    icon: LucideIcons.externalLink,
                    variant: PikoButtonVariant.secondary,
                    onPressed: () => onOpenLink(link.url),
                  ),
              ],
            ),
          );
        }
    }
    return null;
  }
}

class _LobbyQuestion extends StatefulWidget {
  const _LobbyQuestion({required this.question, required this.answer});
  final String question;
  final Widget answer;

  @override
  State<_LobbyQuestion> createState() => _LobbyQuestionState();
}

class _LobbyQuestionState extends State<_LobbyQuestion> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      PikoButton(
        label: widget.question,
        icon: _open ? LucideIcons.chevronDown : LucideIcons.chevronRight,
        variant: PikoButtonVariant.ghost,
        onPressed: () => setState(() => _open = !_open),
      ),
      if (_open)
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
          child: widget.answer,
        ),
    ],
  );
}
