part of 'settings_modal.dart';

enum _Cosmetic {
  decoration('Avatar decoration', LucideIcons.sparkles, 'c:', [
    'halo',
    'crown',
    'flames',
    'cat',
    'hearts',
    'horns',
    'laurel',
    'snow',
    'stars',
    'lightning',
    'wings',
    'headphones',
    'fx:glow',
    'fx:rainbow',
    'fx:fire',
    'fx:ice',
    'fx:gold',
    'fx:sparkle',
    'fx:galaxy',
    'fx:neon',
    'fx:hearts',
    'fx:toxic',
  ]),
  effect('Profile effect', LucideIcons.wandSparkles, 'p:', [
    'staff',
    'advent',
    'starry-night',
    'embers',
  ]),
  nameplate('Nameplate', LucideIcons.panelTop, 'c:', [
    'advent',
    'advent_lights',
    'ember',
    'candy',
    'ocean',
    'neon',
    'sakura',
    'storm',
    'frost',
    'void',
    'toxic',
    'synth',
    'matrix',
    'lava',
    'cosmos',
    'royal',
    'midnight',
  ]);

  const _Cosmetic(this.title, this.icon, this.prefix, this.options);

  final String title;
  final IconData icon;
  final String prefix;
  final List<String> options;

  String label(String value) {
    if (value.isEmpty) return 'None';
    if (value.startsWith(prefix)) return 'Community asset';
    if (value.startsWith('fx:')) {
      return '${_titleCase(value.substring(3))} ring';
    }
    return _titleCase(value);
  }

  YapinProfile apply(YapinProfile profile, String value) => switch (this) {
    decoration => profile.copyWith(avatarDeco: value),
    effect => profile.copyWith(profileEffect: value),
    nameplate => profile.copyWith(nameBanner: value),
  };
}

typedef _ProfileColors = ({String first, String second});

extension _ProfileCustomization on _SettingsModalState {
  Widget _buildProfileTab(BuildContext context, YapinProfile? profile) {
    final preview =
        (profile ?? const YapinProfile(id: 'preview', username: 'user'))
            .copyWith(
              displayName: _displayNameController.text.trim().isEmpty
                  ? profile?.username
                  : _displayNameController.text.trim(),
              pronouns: _pronounsController.text.trim(),
              customStatus: _statusController.text.trim(),
              bio: _bioController.text.trim(),
              accentColor: _accentHexController.text.trim(),
              accentColor2: _accentHex2Controller.text.trim(),
              avatarPath: _avatarRemoved ? null : profile?.avatarPath,
              bannerPath: _bannerRemoved ? null : profile?.bannerPath,
              avatarDeco: _avatarDecoDraft,
              profileEffect: _profileEffectDraft,
              nameBanner: _nameBannerDraft,
              nameStyle: _nameStyleDraft,
            );
    final card = Center(
      child: SizedBox(
        width: 300,
        child: PikoSettingsSection(
          title: 'Profile preview',
          child: _preview(
            preview,
            avatar: () => _editImage(preview, banner: false),
            banner: () => _editImage(preview, banner: true),
          ),
        ),
      ),
    );
    final editor = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PikoSettingsSection(
          title: 'Profile look',
          child: SizedBox.shrink(),
        ),
        _appearanceRow(
          'Profile theme',
          'Banner fallback and profile gradient',
          LucideIcons.palette,
          () => _editColors(preview),
        ),
        _appearanceRow(
          'Banner',
          _bannerFile != null || preview.bannerPath != null
              ? 'Custom image'
              : 'Profile theme',
          LucideIcons.image,
          () => _editImage(preview, banner: true),
        ),
        _appearanceRow(
          'Display name style',
          _nameStyleDraft.isEmpty
              ? 'Default'
              : _titleCase(_nameStyleDraft.font ?? 'Default'),
          LucideIcons.type,
          () => _editName(preview),
        ),
        for (final cosmetic in _Cosmetic.values)
          _appearanceRow(
            cosmetic.title,
            cosmetic.label(_cosmeticValue(cosmetic)),
            cosmetic.icon,
            () => _editCosmetic(preview, cosmetic),
          ),
        const SizedBox(height: 22),
        const PikoSettingsSection(title: 'Identity', child: SizedBox.shrink()),
        for (final (label, controller, lines) in [
          ('Display name', _displayNameController, 1),
          ('Pronouns', _pronounsController, 1),
          ('Custom status', _statusController, 1),
          ('Bio', _bioController, 3),
        ]) ...[
          PikoInput(
            label: label,
            controller: controller,
            maxLines: lines,
            enabled: !_saving,
            onChanged: (_) => _updateProfileDraft(() {}),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 630;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_saveError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: PikoBanner(
                  message: _saveError!,
                  variant: PikoBannerVariant.danger,
                ),
              ),
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: editor),
                  const SizedBox(width: 24),
                  SizedBox(width: 300, child: card),
                ],
              )
            else ...[
              card,
              const SizedBox(height: 20),
              editor,
            ],
            if (_hasProfileChanges(profile)) const SizedBox(height: 80),
          ],
        );
      },
    );
  }

  Widget _appearanceRow(
    String title,
    String value,
    IconData icon,
    VoidCallback edit,
  ) {
    return PikoSettingTile(
      title: title,
      description: value,
      compact: true,
      trailing: PikoButton(
        label: 'Edit',
        icon: icon,
        size: PikoButtonSize.sm,
        variant: PikoButtonVariant.secondary,
        onPressed: _saving ? null : edit,
      ),
    );
  }

  Widget _preview(
    YapinProfile profile, {
    VoidCallback? avatar,
    VoidCallback? banner,
  }) {
    return PikoProfilePreview(
      profile: profile,
      presenceStatus: ref.read(settingsControllerProvider).presenceStatus,
      avatarImageProvider: _avatarFile == null
          ? null
          : FileImage(File(_avatarFile!.path)),
      bannerImageProvider: _bannerFile == null
          ? null
          : FileImage(File(_bannerFile!.path)),
      onPickAvatar: _saving ? null : avatar,
      onPickBanner: _saving ? null : banner,
    );
  }

  String _cosmeticValue(_Cosmetic cosmetic) => switch (cosmetic) {
    _Cosmetic.decoration => _avatarDecoDraft,
    _Cosmetic.effect => _profileEffectDraft,
    _Cosmetic.nameplate => _nameBannerDraft,
  };

  Future<void> _editCosmetic(YapinProfile profile, _Cosmetic cosmetic) async {
    final original = _cosmeticValue(cosmetic);
    final options = {'', ...cosmetic.options, original};
    var query = '';
    final result = await _showProfileEditor<String>(
      context: context,
      title: cosmetic.title,
      initial: original,
      controls: (selected, select, refresh) {
        final matches = options
            .where(
              (value) =>
                  cosmetic.label(value).toLowerCase().contains(query) ||
                  value.toLowerCase().contains(query),
            )
            .toList();
        return [
          PikoInput(
            label: 'Search ${cosmetic.title.toLowerCase()} options',
            prefixIcon: LucideIcons.search,
            onChanged: (value) {
              query = value.trim().toLowerCase();
              refresh();
            },
          ),
          if (matches.isEmpty) const Text('No matching options.'),
          for (final value in matches)
            _ProfileChoice(
              label: cosmetic.label(value),
              selected: selected == value,
              onPressed: () => select(value),
              sample: switch (cosmetic) {
                _Cosmetic.nameplate => _ProfileMemberSample(
                  profile: cosmetic.apply(profile, value),
                ),
                _Cosmetic.decoration => PikoAvatar(
                  initials: profile.initials,
                  radius: 15,
                  decoration: value,
                  ignoreCosmeticsScope: true,
                ),
                _Cosmetic.effect => Icon(
                  value.isEmpty ? LucideIcons.circleOff : cosmetic.icon,
                  size: 20,
                ),
              },
            ),
          PikoButton(
            label: 'Use community asset',
            variant: PikoButtonVariant.ghost,
            icon: LucideIcons.link,
            onPressed: () async {
              final asset = await _communityAsset(context, cosmetic, selected);
              if (asset != null) select(asset);
            },
          ),
        ];
      },
      preview: (value) => cosmetic == _Cosmetic.nameplate
          ? _ProfileMemberSample(profile: cosmetic.apply(profile, value))
          : _preview(cosmetic.apply(profile, value)),
    );
    if (!mounted || result == null) return;
    _updateProfileDraft(() {
      switch (cosmetic) {
        case _Cosmetic.decoration:
          _avatarDecoDraft = result;
        case _Cosmetic.effect:
          _profileEffectDraft = result;
        case _Cosmetic.nameplate:
          _nameBannerDraft = result;
      }
    });
  }

  Future<void> _editColors(YapinProfile profile) async {
    final result = await _showProfileEditor<_ProfileColors>(
      context: context,
      title: 'Profile theme',
      initial: (
        first: _accentHexController.text,
        second: _accentHex2Controller.text,
      ),
      valid: (colors) => _validHex(colors.first) && _validHex(colors.second),
      controls: (colors, select, _) => [
        _ProfileColorField(
          label: 'Primary color',
          value: colors.first,
          onChanged: (value) => select((first: value, second: colors.second)),
        ),
        _ProfileColorField(
          label: 'Gradient color',
          value: colors.second,
          onChanged: (value) => select((first: colors.first, second: value)),
        ),
      ],
      preview: (colors) => _preview(
        profile.copyWith(
          accentColor: colors.first,
          accentColor2: colors.second,
        ),
      ),
    );
    if (!mounted || result == null) return;
    _updateProfileDraft(() {
      _accentHexController.text = result.first.trim();
      _accentHex2Controller.text = result.second.trim();
    });
  }

  Future<void> _editName(YapinProfile profile) async {
    final result = await _showProfileEditor<YapinNameStyle>(
      context: context,
      title: 'Display name style',
      initial: _nameStyleDraft,
      valid: (style) =>
          _validHex(style.color ?? '') && _validHex(style.color2 ?? ''),
      controls: (style, select, _) => [
        const PikoSettingsSection(title: 'Font', child: SizedBox.shrink()),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final font in <String?>[null, ...YapinNameStyle.validFonts])
              SizedBox(
                width: 118,
                child: _ProfileChoice(
                  label: font == null ? 'Default' : _titleCase(font),
                  selected: style.font == font,
                  onPressed: () => select(style.copyWith(font: font)),
                  stacked: true,
                  sample: PikoStyledName(
                    text: 'Aa',
                    nameStyle: YapinNameStyle(font: font),
                    fallbackColor: context.pikoColors.textPrimary,
                    fontSize: 22,
                    ignoreCosmeticsScope: true,
                  ),
                ),
              ),
          ],
        ),
        const PikoSettingsSection(title: 'Animation', child: SizedBox.shrink()),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final animation in <String?>[
              null,
              ...YapinNameStyle.validAnimations,
            ])
              PikoButton(
                label: animation == null ? 'None' : _titleCase(animation),
                icon: style.animation == animation ? LucideIcons.check : null,
                variant: PikoButtonVariant.secondary,
                onPressed: () => select(
                  style.copyWith(animation: animation, animationUntil: null),
                ),
              ),
          ],
        ),
        _ProfileColorField(
          label: 'Name color',
          value: style.color ?? '',
          onChanged: (value) => select(
            style.copyWith(
              color: value.isEmpty ? null : value,
              color2: value.isEmpty ? null : style.color2,
            ),
          ),
        ),
        if (style.color != null)
          _ProfileColorField(
            label: 'Gradient color',
            value: style.color2 ?? '',
            onChanged: (value) =>
                select(style.copyWith(color2: value.isEmpty ? null : value)),
          ),
        PikoButton(
          label: 'Reset name style',
          variant: PikoButtonVariant.ghost,
          onPressed: () => select(const YapinNameStyle()),
        ),
      ],
      preview: (style) {
        final draft = profile.copyWith(nameStyle: style);
        return Column(
          children: [
            _preview(draft),
            const SizedBox(height: 12),
            _ProfileMemberSample(profile: draft),
          ],
        );
      },
    );
    if (!mounted || result == null) return;
    _updateProfileDraft(() => _nameStyleDraft = result);
  }

  Future<void> _editImage(YapinProfile profile, {required bool banner}) async {
    final hasImage = banner
        ? profile.bannerPath != null || _bannerFile != null
        : profile.avatarPath != null || _avatarFile != null;
    final action = await showPikoDialog<String>(
      context: context,
      builder: (context) => PikoDialog(
        title: banner ? 'Profile banner' : 'Profile picture',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _preview(profile),
            const SizedBox(height: 14),
            if (banner)
              PikoButton(
                label: 'Edit theme colors',
                variant: PikoButtonVariant.ghost,
                onPressed: () => Navigator.pop(context, 'colors'),
              ),
            if (hasImage)
              PikoButton(
                label: 'Remove image',
                variant: PikoButtonVariant.ghost,
                onPressed: () => Navigator.pop(context, 'remove'),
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
            label: 'Choose image',
            icon: LucideIcons.upload,
            onPressed: () => Navigator.pop(context, 'upload'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    switch (action) {
      case 'upload':
        await _pickProfileImage(banner: banner);
      case 'colors':
        await _editColors(profile);
      case 'remove':
        _updateProfileDraft(() {
          if (banner) {
            _bannerFile = null;
            _bannerRemoved = profile.bannerPath != null;
          } else {
            _avatarFile = null;
            _avatarRemoved = profile.avatarPath != null;
          }
        });
    }
  }
}

bool _validHex(String value) =>
    value.trim().isEmpty || RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(value.trim());

Future<String?> _communityAsset(
  BuildContext context,
  _Cosmetic cosmetic,
  String selected,
) {
  var path = selected.startsWith(cosmetic.prefix) ? selected.substring(2) : '';
  return showPikoDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => PikoDialog(
        title: 'Community asset',
        content: PikoInput(
          label: 'Yapin asset path',
          hintText: path.isEmpty ? 'community/image.svg' : path,
          onChanged: (value) => setState(() => path = value.trim()),
        ),
        actions: [
          PikoButton(
            label: 'Cancel',
            variant: PikoButtonVariant.ghost,
            onPressed: () => Navigator.pop(context),
          ),
          PikoButton(
            label: 'Preview asset',
            onPressed: path.isEmpty
                ? null
                : () => Navigator.pop(
                    context,
                    path.startsWith(cosmetic.prefix)
                        ? path
                        : '${cosmetic.prefix}$path',
                  ),
          ),
        ],
      ),
    ),
  );
}

Future<T?> _showProfileEditor<T>({
  required BuildContext context,
  required String title,
  required T initial,
  required List<Widget> Function(T, ValueChanged<T>, VoidCallback) controls,
  required Widget Function(T) preview,
  bool Function(T)? valid,
}) {
  var selected = initial;
  return showPikoDialog<T>(
    context: context,
    barrierLabel: title,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final colors = context.pikoColors;
        void select(T value) {
          if (context.mounted) setState(() => selected = value);
        }

        return PikoModalFrame(
          maxWidth: 860,
          maxHeight: 660,
          insetPadding: const EdgeInsets.all(16),
          child: SizedBox(
            width: 860,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      PikoIconButton(
                        icon: LucideIcons.x,
                        tooltip: 'Close',
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final stage = ColoredBox(
                        color: colors.composerBg,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Center(child: preview(selected)),
                        ),
                      );
                      final form = Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final item in controls(
                            selected,
                            select,
                            () => setState(() {}),
                          ))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: item,
                            ),
                        ],
                      );
                      if (constraints.maxWidth < 640) {
                        return ListView(
                          padding: const EdgeInsets.all(16),
                          children: [stage, const SizedBox(height: 16), form],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                              child: form,
                            ),
                          ),
                          SizedBox(
                            width: 330,
                            child: ColoredBox(
                              color: colors.composerBg,
                              child: SingleChildScrollView(child: stage),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      PikoButton(
                        label: 'Cancel',
                        variant: PikoButtonVariant.ghost,
                        onPressed: () => Navigator.pop(context),
                      ),
                      PikoButton(
                        label: 'Apply',
                        onPressed:
                            selected == initial ||
                                valid?.call(selected) == false
                            ? null
                            : () => Navigator.pop(context, selected),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _ProfileChoice extends StatelessWidget {
  const _ProfileChoice({
    required this.label,
    required this.selected,
    required this.onPressed,
    required this.sample,
    this.stacked = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;
  final Widget sample;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final radius = BorderRadius.circular(PikoRadii.md);
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      child: Material(
        color: selected ? colors.activeItemBg : colors.composerBg,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected ? colors.accent : colors.borderStrong,
          ),
        ),
        child: InkWell(
          onTap: onPressed,
          borderRadius: radius,
          mouseCursor: SystemMouseCursors.click,
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.all(9),
              child: stacked
                  ? Column(
                      children: [
                        sample,
                        const SizedBox(height: 4),
                        Text(label),
                      ],
                    )
                  : Row(
                      children: [
                        if (sample is! _ProfileMemberSample) ...[
                          sample,
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: sample is _ProfileMemberSample
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [sample, Text(label)],
                                )
                              : Text(label),
                        ),
                        if (selected)
                          Icon(
                            LucideIcons.check,
                            size: 16,
                            color: colors.accent,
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

class _ProfileMemberSample extends StatelessWidget {
  const _ProfileMemberSample({required this.profile});
  final YapinProfile profile;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return PikoNameplate(
      value: profile.nameBanner,
      ignoreCosmeticsScope: true,
      scrimColor: colors.composerBg,
      padding: const EdgeInsets.all(8),
      child: Row(
        children: [
          PikoAvatar(
            initials: profile.initials,
            radius: 15,
            imageUrl: YapinMediaUrlBuilder.resolve(
              'avatars',
              profile.avatarPath,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: PikoStyledName(
              text: profile.effectiveName,
              nameStyle: profile.nameStyle,
              fallbackColor: colors.textPrimary,
              ignoreCosmeticsScope: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileColorField extends StatefulWidget {
  const _ProfileColorField({
    required this.label,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<_ProfileColorField> createState() => _ProfileColorFieldState();
}

class _ProfileColorFieldState extends State<_ProfileColorField> {
  late final _controller = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(covariant _ProfileColorField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller.text != widget.value) _controller.text = widget.value;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      PikoInput(
        label: widget.label,
        controller: _controller,
        hintText: 'Default',
        onChanged: widget.onChanged,
        monospace: true,
      ),
      const SizedBox(height: 6),
      PikoColorSwatchPicker(
        swatches: _accentSwatches,
        selectedHex: widget.value,
        swatchSize: 24,
        onSelected: widget.onChanged,
      ),
      if (!_validHex(widget.value))
        Text(
          'Enter a color like #4E5CF6.',
          style: TextStyle(color: context.pikoColors.danger),
        ),
    ],
  );
}
