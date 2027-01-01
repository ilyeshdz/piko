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
    final workspace = ref.watch(workspaceControllerProvider);
    final servers = workspace.servers;
    final selectedServer = servers
        .where((server) => server.id == _profileScopeServerId)
        .firstOrNull;
    final serverScoped = selectedServer != null;
    final preview =
        (profile ?? const YapinProfile(id: 'preview', username: 'user'))
            .copyWith(
              displayName: _displayNameController.text.trim().isEmpty
                  ? profile?.username
                  : _displayNameController.text.trim(),
              pronouns: _pronounsController.text.trim(),
              customStatus: _statusController.text.trim(),
              bio: serverScoped
                  ? _bioController.text.trim()
                  : _bioController.text.trim(),
              accentColor: serverScoped
                  ? profile?.accentColor
                  : _accentHexController.text.trim(),
              accentColor2: serverScoped
                  ? profile?.accentColor2
                  : _accentHex2Controller.text.trim(),
              avatarPath: serverScoped
                  ? (_avatarFile != null
                        ? _serverProfile.avatarPath
                        : _serverAvatarRemoved
                        ? profile?.avatarPath
                        : _serverProfile.avatarPath ?? profile?.avatarPath)
                  : _avatarRemoved
                  ? null
                  : profile?.avatarPath,
              bannerPath: serverScoped
                  ? (_bannerFile != null
                        ? _serverProfile.bannerPath
                        : _serverBannerRemoved
                        ? profile?.bannerPath
                        : _serverProfile.bannerPath ?? profile?.bannerPath)
                  : _bannerRemoved
                  ? null
                  : profile?.bannerPath,
              avatarDeco: _avatarDecoDraft,
              profileEffect: _profileEffectDraft,
              nameBanner: serverScoped ? profile?.nameBanner : _nameBannerDraft,
              nameStyle: serverScoped ? profile?.nameStyle : _nameStyleDraft,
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
        if (!serverScoped)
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
        if (!serverScoped)
          _appearanceRow(
            'Display name style',
            _nameStyleDraft.isEmpty
                ? 'Default'
                : _titleCase(_nameStyleDraft.font ?? 'Default'),
            LucideIcons.type,
            () => _editName(preview),
          ),
        for (final cosmetic in _Cosmetic.values.where(
          (cosmetic) => !serverScoped || cosmetic != _Cosmetic.nameplate,
        ))
          _appearanceRow(
            cosmetic.title,
            cosmetic.label(_cosmeticValue(cosmetic)),
            cosmetic.icon,
            () => _editCosmetic(preview, cosmetic),
          ),
        const SizedBox(height: 22),
        const PikoSettingsSection(title: 'Identity', child: SizedBox.shrink()),
        for (final (label, controller, lines) in [
          if (!serverScoped) ('Display name', _displayNameController, 1),
          if (!serverScoped) ('Pronouns', _pronounsController, 1),
          if (!serverScoped) ('Custom status', _statusController, 1),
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
            PikoSettingsField(
              label: 'Profile type',
              stackControl: true,
              alignControlStart: true,
              child: PikoDropdown<String>(
                value: _profileScopeServerId ?? '__global_profile__',
                items: <String>[
                  '__global_profile__',
                  ...servers.map((server) => server.id),
                ],
                width: constraints.maxWidth,
                labelBuilder: (id) => id == '__global_profile__'
                    ? 'Global profile'
                    : servers
                              .where((server) => server.id == id)
                              .map((server) => server.name)
                              .firstOrNull ??
                          'Server',
                leadingBuilder: (id) {
                  if (id == '__global_profile__') {
                    return PikoAvatar(
                      initials: profile?.initials ?? 'P',
                      imageUrl: YapinMediaUrlBuilder.resolve(
                        'avatars',
                        profile?.avatarPath,
                      ),
                      radius: 16,
                    );
                  }
                  final server = servers
                      .where((server) => server.id == id)
                      .firstOrNull;
                  if (server == null) return null;
                  return PikoServerIcon(
                    initials: server.initials,
                    imageUrl: YapinMediaUrlBuilder.resolve(
                      'servers',
                      server.iconPath,
                    ),
                    size: 32,
                    borderRadius: PikoRadii.md,
                  );
                },
                onChanged: (id) =>
                    _selectProfileScope(id == '__global_profile__' ? null : id),
                searchable: servers.length > 8,
                searchLabel: 'Search profiles',
                searchHintText: 'Search servers...',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              serverScoped
                  ? 'This profile is only visible in ${selectedServer.name} and overrides your global profile.'
                  : 'Your global profile is visible everywhere unless you set a profile for a specific community.',
              style: TextStyle(
                color: context.pikoColors.textSecondary,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 20),
            if (_saveError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: PikoBanner(
                  message: _saveError!,
                  variant: PikoBannerVariant.danger,
                ),
              ),
            if (_serverProfileLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 36),
                child: Center(child: PikoSpinner()),
              )
            else if (wide)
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
    final repo = ref.read(workspaceRepositoryProvider);
    final kind = switch (cosmetic) {
      _Cosmetic.decoration => YapinCosmeticKind.decoration,
      _Cosmetic.effect => YapinCosmeticKind.effect,
      _Cosmetic.nameplate => YapinCosmeticKind.nameplate,
    };
    Future<List<YapinCommunityCosmetic>> fetchCatalog() =>
        repo?.fetchCommunityCosmetics(kind) ?? Future.value(const []);
    var catalog = fetchCatalog();
    var query = '';
    final avatar = _avatarFile == null
        ? null
        : FileImage(File(_avatarFile!.path));
    final presence = ref.read(settingsControllerProvider).presenceStatus;
    Widget memberSample(YapinProfile draft) => _ProfileMemberSample(
      profile: draft,
      avatarImage: avatar,
      status: presence,
    );
    Widget buildChoice(
      BuildContext context,
      MapEntry<String, String> entry,
      String selected,
      ValueChanged<String> select,
    ) {
      return _ProfileChoice(
        key: ValueKey(entry.key),
        label: entry.value,
        selected: selected == entry.key,
        onPressed: () => select(entry.key),
        stacked: cosmetic != _Cosmetic.nameplate,
        sample: switch (cosmetic) {
          _Cosmetic.nameplate => memberSample(
            cosmetic.apply(profile, entry.key),
          ),
          _Cosmetic.decoration => SizedBox(
            height: 68,
            child: Center(
              child: PikoAvatar(
                initials: profile.initials,
                radius: 22,
                imageUrl: YapinMediaUrlBuilder.resolve(
                  'avatars',
                  profile.avatarPath,
                ),
                imageProvider: avatar,
                decoration: entry.key,
                ignoreCosmeticsScope: true,
              ),
            ),
          ),
          _Cosmetic.effect => AspectRatio(
            aspectRatio: 1.65,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(PikoRadii.sm),
              child: ColoredBox(
                color: context.pikoColors.sidebarBg,
                child: entry.key.isEmpty
                    ? const Center(child: Icon(LucideIcons.circleOff, size: 20))
                    : PikoProfileEffect(
                        value: entry.key,
                        unavailable: const Center(
                          child: Icon(LucideIcons.imageOff, size: 18),
                        ),
                      ),
              ),
            ),
          ),
        },
      );
    }

    final result = await _showProfileEditor<String>(
      context: context,
      title: cosmetic.title,
      initial: original,
      previewOnLeft: true,
      controls: (selected, select, refresh) => const <Widget>[],
      bodyBuilder: (context, selected, select, refresh, stage, isNarrow) {
        final searchField = PikoInput(
          label: 'Search ${cosmetic.title.toLowerCase()} options',
          prefixIcon: LucideIcons.search,
          onChanged: (value) {
            query = value.trim().toLowerCase();
            refresh();
          },
        );
        return FutureBuilder<List<YapinCommunityCosmetic>>(
          future: catalog,
          builder: (context, snapshot) {
            final options = {
              for (final value in {'', ...cosmetic.options, original})
                value: cosmetic.label(value),
              for (final entry in snapshot.data ?? <YapinCommunityCosmetic>[])
                entry.value: entry.name,
            };
            final matches = options.entries
                .where(
                  (entry) =>
                      entry.value.toLowerCase().contains(query) ||
                      entry.key.toLowerCase().contains(query),
                )
                .toList();

            Widget buildStatus() => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (snapshot.connectionState == ConnectionState.waiting)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text('Loading community assets…'),
                  ),
                if (snapshot.hasError)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text('Could not load the community directory.'),
                        PikoButton(
                          label: 'Retry',
                          variant: PikoButtonVariant.secondary,
                          onPressed: () {
                            catalog = fetchCatalog();
                            refresh();
                          },
                        ),
                      ],
                    ),
                  ),
                if (matches.isEmpty &&
                    snapshot.connectionState == ConnectionState.done)
                  const Text('No matching options.'),
              ],
            );

            if (isNarrow) {
              return CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          stage,
                          const SizedBox(height: 16),
                          searchField,
                          const SizedBox(height: 10),
                          buildStatus(),
                        ],
                      ),
                    ),
                  ),
                  if (cosmetic == _Cosmetic.nameplate)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      sliver: SliverList.builder(
                        addAutomaticKeepAlives: false,
                        itemCount: matches.length,
                        itemBuilder: (context, index) => Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: buildChoice(
                            context,
                            matches[index],
                            selected,
                            select,
                          ),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      sliver: SliverGrid.builder(
                        addAutomaticKeepAlives: false,
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 155,
                              mainAxisSpacing: 8,
                              crossAxisSpacing: 8,
                              mainAxisExtent: 122,
                            ),
                        itemCount: matches.length,
                        itemBuilder: (context, index) => buildChoice(
                          context,
                          matches[index],
                          selected,
                          select,
                        ),
                      ),
                    ),
                ],
              );
            }

            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  searchField,
                  const SizedBox(height: 10),
                  buildStatus(),
                  Expanded(
                    child: cosmetic == _Cosmetic.nameplate
                        ? ListView.builder(
                            addAutomaticKeepAlives: false,
                            itemCount: matches.length,
                            itemBuilder: (context, index) => Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: buildChoice(
                                context,
                                matches[index],
                                selected,
                                select,
                              ),
                            ),
                          )
                        : LayoutBuilder(
                            builder: (context, constraints) {
                              final columns = (constraints.maxWidth / 135)
                                  .floor()
                                  .clamp(1, 4);
                              return GridView.builder(
                                addAutomaticKeepAlives: false,
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: columns,
                                      mainAxisSpacing: 8,
                                      crossAxisSpacing: 8,
                                      mainAxisExtent:
                                          cosmetic == _Cosmetic.effect
                                          ? 136
                                          : 124,
                                    ),
                                itemCount: matches.length,
                                itemBuilder: (context, index) => buildChoice(
                                  context,
                                  matches[index],
                                  selected,
                                  select,
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
      preview: (value) => cosmetic == _Cosmetic.nameplate
          ? memberSample(cosmetic.apply(profile, value))
          : _preview(cosmetic.apply(profile, value)),
    );
    PikoImageCache.scheduleTrimKeepAlive();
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
        PikoColorField(
          swatches: _accentSwatches,
          allowDefault: true,
          label: 'Primary color',
          value: colors.first,
          onChanged: (value) => select((first: value, second: colors.second)),
        ),
        PikoColorField(
          swatches: _accentSwatches,
          allowDefault: true,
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
        PikoColorField(
          swatches: _accentSwatches,
          allowDefault: true,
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
          PikoColorField(
            swatches: _accentSwatches,
            allowDefault: true,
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
    final serverScoped = _profileScopeServerId != null;
    final hasImage = banner
        ? (serverScoped
              ? _serverProfile.bannerPath != null ||
                    _bannerFile != null ||
                    _serverBannerRemoved
              : profile.bannerPath != null || _bannerFile != null)
        : (serverScoped
              ? _serverProfile.avatarPath != null ||
                    _avatarFile != null ||
                    _serverAvatarRemoved
              : profile.avatarPath != null || _avatarFile != null);
    final action = await showPikoDialog<String>(
      context: context,
      builder: (context) => PikoDialog(
        title: banner ? 'Profile banner' : 'Profile picture',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _preview(profile),
            const SizedBox(height: 14),
            if (banner && !serverScoped)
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
            if (serverScoped) {
              _serverBannerRemoved =
                  _serverProfile.bannerPath != null || !_serverBannerRemoved;
            } else {
              _bannerRemoved = profile.bannerPath != null;
            }
          } else {
            _avatarFile = null;
            if (serverScoped) {
              _serverAvatarRemoved =
                  _serverProfile.avatarPath != null || !_serverAvatarRemoved;
            } else {
              _avatarRemoved = profile.avatarPath != null;
            }
          }
        });
    }
  }
}

bool _validHex(String value) =>
    value.trim().isEmpty || RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(value.trim());

Future<T?> _showProfileEditor<T>({
  required BuildContext context,
  required String title,
  required T initial,
  required List<Widget> Function(T, ValueChanged<T>, VoidCallback) controls,
  required Widget Function(T) preview,
  Widget Function(
    BuildContext context,
    T selected,
    ValueChanged<T> select,
    VoidCallback refresh,
    Widget stage,
    bool isNarrow,
  )?
  bodyBuilder,
  bool Function(T)? valid,
  bool previewOnLeft = false,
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
                      final isNarrow = constraints.maxWidth < 640;
                      if (bodyBuilder != null) {
                        final virtualBody = bodyBuilder(
                          context,
                          selected,
                          select,
                          () => setState(() {}),
                          stage,
                          isNarrow,
                        );
                        if (isNarrow) return virtualBody;
                        final stagePane = SizedBox(
                          width: 330,
                          child: ColoredBox(
                            color: colors.composerBg,
                            child: SingleChildScrollView(child: stage),
                          ),
                        );
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (previewOnLeft) stagePane,
                            Expanded(child: virtualBody),
                            if (!previewOnLeft) stagePane,
                          ],
                        );
                      }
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
                      if (isNarrow) {
                        return ListView(
                          padding: const EdgeInsets.all(16),
                          children: [stage, const SizedBox(height: 16), form],
                        );
                      }
                      final stagePane = SizedBox(
                        width: 330,
                        child: ColoredBox(
                          color: colors.composerBg,
                          child: SingleChildScrollView(child: stage),
                        ),
                      );
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (previewOnLeft) stagePane,
                          Expanded(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                              child: form,
                            ),
                          ),
                          if (!previewOnLeft) stagePane,
                        ],
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: SizedBox(
                    width: double.infinity,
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
    super.key,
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
  const _ProfileMemberSample({
    required this.profile,
    this.avatarImage,
    this.status,
  });

  final YapinProfile profile;
  final ImageProvider? avatarImage;
  final String? status;

  @override
  Widget build(BuildContext context) => PikoMemberRow(
    name: profile.effectiveName,
    initials: profile.initials,
    avatarUrl: YapinMediaUrlBuilder.resolve('avatars', profile.avatarPath),
    avatarImage: avatarImage,
    avatarColor: parseHexColor(profile.accentColor),
    status: status,
    decoration: profile.avatarDeco,
    nameStyle: profile.nameStyle,
    nameBanner: profile.nameBanner,
    isBot: profile.badges.contains('bot'),
    ignoreCosmeticsScope: true,
  );
}
