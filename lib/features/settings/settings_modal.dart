import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/profile.dart';
import '../../core/network/yapin_media_url.dart';
import '../../ui/piko_ui.dart';
import '../auth/auth_controller.dart';
import '../workspace/widgets/message_formatters.dart';
import '../workspace/widgets/profile_popover.dart';
import '../workspace/workspace_controller.dart';
import 'settings_controller.dart';

enum SettingsTab {
  profile('Profile', 'Profile', Icons.person_outline_rounded),
  account('Account', 'Your account', Icons.shield_outlined),
  privacy('Privacy', 'Your account', Icons.visibility_outlined),
  appearance('Appearance', 'App settings', Icons.brush_outlined),
  notifications('Notifications', 'App settings', Icons.notifications_none_rounded),
  chat('Chat', 'App settings', Icons.chat_bubble_outline_rounded),
  keybinds('Keybinds', 'App settings', Icons.keyboard_outlined),
  macos('macOS app', 'App settings', Icons.laptop_mac_rounded),
  advanced('Advanced', 'App settings', Icons.tune_rounded);

  const SettingsTab(this.label, this.group, this.icon);
  final String label;
  final String group;
  final IconData icon;
}

const List<String> _accentSwatches = <String>[
  '#4E5CF6',
  '#10B981',
  '#F59E0B',
  '#EC4899',
  '#3B82F6',
  '#8B5CF6',
  '#14B8A6',
  '#EF4444',
];

/// Two-pane Settings dialog with searchable navigation and a live
/// Profile preview card (Screenshot 2).
class SettingsModal extends ConsumerStatefulWidget {
  const SettingsModal({
    super.key,
    this.initialTab = SettingsTab.profile,
  });

  final SettingsTab initialTab;

  static Future<void> show(
    BuildContext context, {
    SettingsTab initialTab = SettingsTab.profile,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.62),
      builder: (_) => SettingsModal(initialTab: initialTab),
    );
  }

  @override
  ConsumerState<SettingsModal> createState() => _SettingsModalState();
}

class _SettingsModalState extends ConsumerState<SettingsModal> {
  late SettingsTab _activeTab = widget.initialTab;
  final _searchController = TextEditingController();
  late final TextEditingController _displayNameController;
  late final TextEditingController _pronounsController;
  late final TextEditingController _statusController;
  late final TextEditingController _bioController;
  late final TextEditingController _accentHexController;
  bool _savedFeedback = false;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(workspaceControllerProvider).currentProfile;
    _displayNameController =
        TextEditingController(text: profile?.effectiveName ?? '');
    _pronounsController = TextEditingController(text: profile?.pronouns ?? '');
    _statusController =
        TextEditingController(text: profile?.customStatus ?? '');
    _bioController = TextEditingController(text: profile?.bio ?? '');
    _accentHexController =
        TextEditingController(text: profile?.accentColor ?? '#4E5CF6');
  }

  @override
  void dispose() {
    _searchController.dispose();
    _displayNameController.dispose();
    _pronounsController.dispose();
    _statusController.dispose();
    _bioController.dispose();
    _accentHexController.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    await ref.read(workspaceControllerProvider.notifier).updateMyProfile(
          displayName: _displayNameController.text.trim(),
          pronouns: _pronounsController.text.trim(),
          customStatus: _statusController.text.trim(),
          bio: _bioController.text.trim(),
          accentColor: _accentHexController.text.trim(),
        );
    if (!mounted) return;
    setState(() => _savedFeedback = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _savedFeedback = false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final workspace = ref.watch(workspaceControllerProvider);
    final profile = workspace.currentProfile;
    final query = _searchController.text.trim().toLowerCase();

    final accountTabs = <SettingsTab>[
      SettingsTab.account,
      SettingsTab.privacy,
    ].where((t) => query.isEmpty || t.label.toLowerCase().contains(query)).toList();

    final appTabs = <SettingsTab>[
      SettingsTab.appearance,
      SettingsTab.notifications,
      SettingsTab.chat,
      SettingsTab.keybinds,
      SettingsTab.macos,
      SettingsTab.advanced,
    ].where((t) => query.isEmpty || t.label.toLowerCase().contains(query)).toList();

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960, maxHeight: 670),
        child: Container(
          decoration: BoxDecoration(
            color: colors.chatBg,
            borderRadius: BorderRadius.circular(PikoRadii.xl),
            border: Border.all(color: colors.borderStrong),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.65),
                blurRadius: 36,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: <Widget>[
              // Left Navigation Rail
              Container(
                width: 236,
                color: colors.sidebarBg,
                padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    PikoInput(
                      controller: _searchController,
                      hintText: 'Search settings...',
                      prefixIcon: Icons.search_rounded,
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 12),
                    InkWell(
                      borderRadius: BorderRadius.circular(PikoRadii.md),
                      onTap: () =>
                          setState(() => _activeTab = SettingsTab.profile),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _activeTab == SettingsTab.profile
                              ? colors.activeItemBg
                              : colors.composerBg,
                          borderRadius: BorderRadius.circular(PikoRadii.md),
                          border: Border.all(color: colors.border),
                        ),
                        child: Row(
                          children: <Widget>[
                            PikoAvatar(
                              initials: profile?.initials ?? 'P',
                              imageUrl: YapinMediaUrlBuilder.resolve(
                                'avatars',
                                profile?.avatarPath,
                              ),
                              radius: 17,
                              tint: parseHexColor(profile?.accentColor),
                              presenceStatus: ref
                                  .watch(settingsControllerProvider)
                                  .presenceStatus,
                              cutoutColor: _activeTab == SettingsTab.profile
                                  ? colors.activeItemBg
                                  : colors.composerBg,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    profile?.effectiveName ?? 'User',
                                    style: TextStyle(
                                      color: colors.textPrimary,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    'Edit your profile',
                                    style: TextStyle(
                                      color: colors.textMuted,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: ListView(
                        children: <Widget>[
                          if (accountTabs.isNotEmpty) ...<Widget>[
                            _SidebarGroupLabel('Your account'),
                            for (final tab in accountTabs) _navRow(tab),
                            const SizedBox(height: 12),
                          ],
                          if (appTabs.isNotEmpty) ...<Widget>[
                            _SidebarGroupLabel('App settings'),
                            for (final tab in appTabs) _navRow(tab),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(width: 1, color: colors.border),
              // Right Content Pane
              Expanded(
                child: Column(
                  children: <Widget>[
                    Container(
                      height: 54,
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: colors.border)),
                      ),
                      child: Row(
                        children: <Widget>[
                          Text(
                            _activeTab.label,
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          PikoIconButton(
                            icon: Icons.close_rounded,
                            tooltip: 'Close',
                            shortcuts: const <String>['ESC'],
                            preferTooltipAbove: false,
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: _buildTabBody(context, profile),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navRow(SettingsTab tab) {
    final colors = context.pikoColors;
    final selected = _activeTab == tab;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: InkWell(
        borderRadius: BorderRadius.circular(PikoRadii.sm),
        onTap: () => setState(() => _activeTab = tab),
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: selected ? colors.activeItemBg : Colors.transparent,
            borderRadius: BorderRadius.circular(PikoRadii.sm),
          ),
          child: Row(
            children: <Widget>[
              Icon(
                tab.icon,
                size: 16,
                color: selected ? colors.textPrimary : colors.textSecondary,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  tab.label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? colors.textPrimary : colors.textSecondary,
                    fontSize: 13.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTabBody(BuildContext context, YapinProfile? profile) {
    return switch (_activeTab) {
      SettingsTab.profile => _buildProfileTab(context, profile),
      SettingsTab.account => _buildAccountTab(context, profile),
      SettingsTab.privacy => _buildPrivacyTab(context),
      SettingsTab.appearance => _buildAppearanceTab(context),
      SettingsTab.notifications => _buildNotificationsTab(context),
      SettingsTab.chat => _buildChatTab(context),
      SettingsTab.keybinds => _buildKeybindsTab(context),
      SettingsTab.macos => _buildMacosTab(context),
      SettingsTab.advanced => _buildAdvancedTab(context),
    };
  }

  Widget _buildProfileTab(BuildContext context, YapinProfile? profile) {
    final colors = context.pikoColors;
    final settings = ref.watch(settingsControllerProvider);
    final previewAccent =
        parseHexColor(_accentHexController.text) ?? colors.accent;

    final previewProfile = (profile ??
            const YapinProfile(id: 'preview', username: 'user'))
        .copyWith(
      displayName: _displayNameController.text.trim().isEmpty
          ? profile?.username
          : _displayNameController.text.trim(),
      pronouns: _pronounsController.text.trim(),
      customStatus: _statusController.text.trim(),
      bio: _bioController.text.trim(),
      accentColor: _accentHexController.text.trim(),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // Left customization form
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Profile customization',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Edit your profile appearance and see a live preview.',
                style: TextStyle(color: colors.textMuted, fontSize: 12.5),
              ),
              const SizedBox(height: 18),
              PikoInput(
                label: 'Display name',
                controller: _displayNameController,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              PikoInput(
                label: 'Pronouns',
                hintText: 'they/them, he/him, she/her...',
                controller: _pronounsController,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              PikoInput(
                label: 'Custom status',
                hintText: 'What are you up to?',
                controller: _statusController,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              PikoInput(
                label: 'Bio',
                hintText: 'Tell people a bit about yourself',
                controller: _bioController,
                maxLines: 3,
                minLines: 2,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              Text(
                'Accent color',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final hex in _accentSwatches)
                    GestureDetector(
                      onTap: () => setState(() => _accentHexController.text = hex),
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: parseHexColor(hex),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _accentHexController.text.toUpperCase() ==
                                    hex.toUpperCase()
                                ? Colors.white
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              PikoInput(
                controller: _accentHexController,
                monospace: true,
                hintText: '#4E5CF6',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 18),
              Row(
                children: <Widget>[
                  PikoButton(
                    label: _savedFeedback ? 'Saved!' : 'Save changes',
                    icon: _savedFeedback
                        ? Icons.check_rounded
                        : Icons.save_outlined,
                    onPressed: _saveProfile,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 28),
        // Right live Profile preview card
        SizedBox(
          width: 260,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Profile preview',
                style: TextStyle(
                  color: colors.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                decoration: BoxDecoration(
                  color: colors.surfaceElevated,
                  borderRadius: BorderRadius.circular(PikoRadii.lg),
                  border: Border.all(color: colors.borderStrong),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(
                      height: 104,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: <Widget>[
                          Container(
                            height: 76,
                            width: double.infinity,
                            color: previewAccent,
                          ),
                          Positioned(
                            left: 14,
                            bottom: 0,
                            child: PikoAvatar(
                              initials: previewProfile.initials,
                              radius: 28,
                              tint: previewAccent,
                              presenceStatus: settings.presenceStatus,
                              cutoutColor: colors.surfaceElevated,
                              showRing: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            previewProfile.effectiveName,
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            previewProfile.handle,
                            style: TextStyle(
                              color: colors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          if (previewProfile.pronouns != null &&
                              previewProfile.pronouns!.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 2),
                            Text(
                              previewProfile.pronouns!,
                              style: TextStyle(
                                color: colors.textMuted,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                          if (previewProfile.customStatus != null &&
                              previewProfile.customStatus!.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 8),
                            Text(
                              previewProfile.customStatus!,
                              style: TextStyle(
                                color: colors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                          if (previewProfile.bio.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 8),
                            Text(
                              previewProfile.bio,
                              style: TextStyle(
                                color: colors.textPrimary,
                                fontSize: 12,
                                height: 1.35,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          Text(
                            'Member since',
                            style: TextStyle(
                              color: colors.textSecondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            formatMemberSince(previewProfile.createdAt),
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 12),
                          PikoButton(
                            label: 'Message',
                            icon: Icons.chat_bubble_rounded,
                            size: PikoButtonSize.sm,
                            expand: true,
                            onPressed: () {},
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAccountTab(BuildContext context, YapinProfile? profile) {
    final auth = ref.watch(authControllerProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _InfoCard(
          rows: <Widget>[
            _InfoRow(
              label: 'Mode',
              value: auth.status == AuthStatus.demo
                  ? 'Demo Workspace (local)'
                  : "Live Yapin' Account",
            ),
            _InfoRow(
              label: 'User ID',
              value: profile?.id ?? auth.session?.user.id ?? '—',
              monospace: true,
              trailing: PikoButton(
                label: 'Copy',
                variant: PikoButtonVariant.secondary,
                size: PikoButtonSize.sm,
                onPressed: () => Clipboard.setData(
                  ClipboardData(text: profile?.id ?? ''),
                ),
              ),
            ),
            _InfoRow(
              label: 'Device ID',
              value: auth.deviceId ?? '—',
              monospace: true,
            ),
          ],
        ),
        const SizedBox(height: 18),
        PikoButton(
          label: 'Sign out',
          variant: PikoButtonVariant.danger,
          icon: Icons.logout_rounded,
          onPressed: () async {
            Navigator.of(context).pop();
            await ref.read(authControllerProvider.notifier).signOut();
          },
        ),
      ],
    );
  }

  Widget _buildPrivacyTab(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        PikoSettingTile(
          title: 'Show typing indicator',
          description: 'Let others see when you are typing in a channel or DM.',
          trailing: PikoSwitch(
            value: ref.watch(settingsControllerProvider).showTypingIndicators,
            onChanged: (_) => ref
                .read(settingsControllerProvider.notifier)
                .toggleTypingIndicators(),
          ),
        ),
      ],
    );
  }

  Widget _buildAppearanceTab(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    final colors = context.pikoColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Theme',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            for (final preset in PikoThemePreset.values) ...<Widget>[
              Expanded(
                child: _ThemeCard(
                  preset: preset,
                  selected: settings.themePreset == preset,
                  onTap: () => ref
                      .read(settingsControllerProvider.notifier)
                      .setThemePreset(preset),
                ),
              ),
              if (preset != PikoThemePreset.values.last)
                const SizedBox(width: 12),
            ],
          ],
        ),
        const SizedBox(height: 22),
        Divider(color: colors.border),
        const SizedBox(height: 10),
        PikoSettingTile(
          title: 'Compact message mode',
          description:
              'Reduce vertical spacing between messages to fit more history on screen.',
          trailing: PikoSwitch(
            value: settings.compactMode,
            onChanged: (_) =>
                ref.read(settingsControllerProvider.notifier).toggleCompactMode(),
          ),
        ),
      ],
    );
  }

  Widget _buildNotificationsTab(BuildContext context) {
    final colors = context.pikoColors;
    return Text(
      'Native macOS notification badges and quiet hours will plug into Yapin\'s realtime unread stream in a future update.',
      style: TextStyle(color: colors.textSecondary, fontSize: 13, height: 1.5),
    );
  }

  Widget _buildChatTab(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        PikoSettingTile(
          title: 'Press Enter to send',
          description:
              'When enabled, Enter sends messages and Shift+Enter inserts a newline.',
          trailing: PikoSwitch(
            value: settings.sendOnEnter,
            onChanged: (_) =>
                ref.read(settingsControllerProvider.notifier).toggleSendOnEnter(),
          ),
        ),
        PikoSettingTile(
          title: 'Show typing indicators',
          description: 'Display live typing activity above the message composer.',
          trailing: PikoSwitch(
            value: settings.showTypingIndicators,
            onChanged: (_) => ref
                .read(settingsControllerProvider.notifier)
                .toggleTypingIndicators(),
          ),
        ),
      ],
    );
  }

  Widget _buildKeybindsTab(BuildContext context) {
    final colors = context.pikoColors;
    const binds = <(String, List<String>)>[
      ('Quick switcher', <String>['⌘', 'K']),
      ('Open settings', <String>['⌘', ',']),
      ('Mute microphone', <String>['⌘', '⇧', 'M']),
      ('Deafen audio', <String>['⌘', '⇧', 'D']),
      ('Cancel edit / reply', <String>['ESC']),
    ];
    return Column(
      children: <Widget>[
        for (final (label, keys) in binds)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.border)),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                Row(
                  children: <Widget>[
                    for (var i = 0; i < keys.length; i++) ...<Widget>[
                      if (i > 0) const SizedBox(width: 4),
                      PikoKeycap(keys[i]),
                    ],
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildMacosTab(BuildContext context) {
    final colors = context.pikoColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Integrated Window Chrome',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Native macOS traffic lights are overlaid inside Piko\'s top bar. Drag any empty area of the top strip to move the window, or double-click to zoom.',
          style: TextStyle(
            color: colors.textSecondary,
            fontSize: 13,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Native Sign-In Window',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Yapin\' authentication runs in a dedicated native NSWindow + WKWebView with full keyboard, pointer, clipboard, and popup support.',
          style: TextStyle(
            color: colors.textSecondary,
            fontSize: 13,
            height: 1.45,
          ),
        ),
      ],
    );
  }

  Widget _buildAdvancedTab(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        PikoSettingTile(
          title: 'Prefer Hetzner API mirror',
          description:
              'Route PostgREST/RPC calls to api.yapper.website with automatic fallback to Supabase.',
          trailing: PikoSwitch(
            value: settings.useHetznerProxy,
            onChanged: (_) => ref
                .read(settingsControllerProvider.notifier)
                .toggleHetznerProxy(),
          ),
        ),
        PikoSettingTile(
          title: 'Realtime binary ?v=2 codec',
          description:
              'Use Yapin\'s MessagePack + dictionary WebSocket wire format on next live connection.',
          trailing: PikoSwitch(
            value: settings.useBinaryRealtime,
            onChanged: (_) => ref
                .read(settingsControllerProvider.notifier)
                .toggleBinaryRealtime(),
          ),
        ),
        PikoSettingTile(
          title: 'Developer mode',
          description: 'Show internal IDs and protocol diagnostics.',
          trailing: PikoSwitch(
            value: settings.developerMode,
            onChanged: (_) => ref
                .read(settingsControllerProvider.notifier)
                .toggleDeveloperMode(),
          ),
        ),
      ],
    );
  }
}

class _SidebarGroupLabel extends StatelessWidget {
  const _SidebarGroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 5),
      child: Text(
        text,
        style: TextStyle(
          color: context.pikoColors.textMuted,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final PikoThemePreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final activeColors = context.pikoColors;
    final palette = PikoColors.forPreset(preset);

    return InkWell(
      borderRadius: BorderRadius.circular(PikoRadii.lg),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: activeColors.surfaceElevated,
          borderRadius: BorderRadius.circular(PikoRadii.lg),
          border: Border.all(
            color: selected ? activeColors.accent : activeColors.border,
            width: selected ? 1.8 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              height: 48,
              decoration: BoxDecoration(
                color: palette.chatBg,
                borderRadius: BorderRadius.circular(PikoRadii.sm),
                border: Border.all(color: palette.borderStrong),
              ),
              child: Row(
                children: <Widget>[
                  Container(width: 14, color: palette.railBg),
                  Container(width: 28, color: palette.sidebarBg),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Container(
                            height: 5,
                            width: 34,
                            decoration: BoxDecoration(
                              color: palette.accent,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(height: 5),
                          Container(
                            height: 4,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: palette.textMuted.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              preset.label,
              style: TextStyle(
                color: activeColors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              preset.description,
              style: TextStyle(
                color: activeColors.textMuted,
                fontSize: 11,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(PikoRadii.lg),
        border: Border.all(color: colors.border),
      ),
      child: Column(children: rows),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    this.monospace = false,
    this.trailing,
  });

  final String label;
  final String value;
  final bool monospace;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                SelectableText(
                  value,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: monospace ? 12 : 13.5,
                    fontFamily: monospace ? 'monospace' : null,
                  ),
                ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
