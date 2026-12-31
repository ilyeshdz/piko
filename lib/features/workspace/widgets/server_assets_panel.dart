import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/emoji.dart';
import '../../../core/models/media_picker.dart';
import '../../../core/network/yapin_media_url.dart';
import '../../../core/platform/native_media_bridge.dart';
import '../../../ui/piko_ui.dart';
import '../workspace_controller.dart';

class ServerAssetsPanel extends ConsumerStatefulWidget {
  const ServerAssetsPanel({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<ServerAssetsPanel> createState() => _ServerAssetsPanelState();
}

class _ServerAssetsPanelState extends ConsumerState<ServerAssetsPanel> {
  final _name = TextEditingController();
  List<YapinEmoji> _emojis = const <YapinEmoji>[];
  List<YapinSticker> _stickers = const <YapinSticker>[];
  PickedLocalFile? _file;
  bool _stickerMode = false;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final controller = ref.read(workspaceControllerProvider.notifier);
      final values = await Future.wait<Object>(<Future<Object>>[
        controller.fetchServerEmojis(widget.serverId),
        controller.fetchServerStickers(widget.serverId),
      ]);
      if (!mounted) return;
      setState(() {
        _emojis = values[0] as List<YapinEmoji>;
        _stickers = values[1] as List<YapinSticker>;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _chooseFile() async {
    final files = await ref.read(nativeMediaBridgeProvider).pickFiles();
    if (!mounted || files.isEmpty) return;
    final file = files.first;
    if (!file.isImage) {
      setState(() => _error = 'Choose an image file for this asset.');
      return;
    }
    setState(() {
      _file = file;
      _error = null;
      if (_name.text.trim().isEmpty) {
        _name.text = file.name
            .replaceFirst(RegExp(r'\.[^.]+$'), '')
            .replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_')
            .toLowerCase();
      }
    });
  }

  Future<void> _upload() async {
    final file = _file;
    final name = _name.text.trim();
    if (file == null || name.isEmpty || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final controller = ref.read(workspaceControllerProvider.notifier);
      if (_stickerMode) {
        final value = await controller.uploadServerSticker(
          widget.serverId,
          name,
          file,
        );
        if (!mounted) return;
        setState(() => _stickers = <YapinSticker>[..._stickers, value]);
      } else {
        final value = await controller.uploadServerEmoji(
          widget.serverId,
          name,
          file,
        );
        if (!mounted) return;
        setState(() => _emojis = <YapinEmoji>[..._emojis, value]);
      }
      if (!mounted) return;
      setState(() {
        _name.clear();
        _file = null;
        _saving = false;
      });
      showPikoToast(
        context: context,
        message: '${_stickerMode ? 'Sticker' : 'Emoji'} added',
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _rename({
    required String id,
    required String current,
    required bool sticker,
  }) async {
    final controller = TextEditingController(text: current);
    final name = await showPikoDialog<String>(
      context: context,
      barrierLabel: 'Rename asset',
      builder: (dialogContext) => PikoDialog(
        title: 'Rename ${sticker ? 'sticker' : 'emoji'}',
        content: PikoInput(controller: controller, hintText: 'Name'),
        actions: <Widget>[
          PikoButton(
            label: 'Cancel',
            variant: PikoButtonVariant.ghost,
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
          PikoButton(
            label: 'Save',
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || name == null || name.isEmpty) return;
    try {
      final api = ref.read(workspaceControllerProvider.notifier);
      if (sticker) {
        await api.renameServerSticker(id, name);
        if (!mounted) return;
        setState(
          () => _stickers = _stickers
              .map(
                (x) => x.id == id
                    ? YapinSticker(
                        id: x.id,
                        name: name,
                        path: x.path,
                        serverId: x.serverId,
                        animated: x.animated,
                      )
                    : x,
              )
              .toList(),
        );
      } else {
        await api.renameServerEmoji(id, name);
        if (!mounted) return;
        setState(
          () => _emojis = _emojis
              .map(
                (x) => x.id == id
                    ? YapinEmoji(
                        id: x.id,
                        name: name,
                        path: x.path,
                        serverId: x.serverId,
                        animated: x.animated,
                      )
                    : x,
              )
              .toList(),
        );
      }
    } on Object catch (error) {
      if (!mounted) return;
      showPikoToast(
        context: context,
        message: error.toString(),
        variant: PikoToastVariant.danger,
      );
    }
  }

  Future<void> _delete(String id, bool sticker) async {
    try {
      final controller = ref.read(workspaceControllerProvider.notifier);
      if (sticker) {
        await controller.deleteServerSticker(id);
        if (!mounted) return;
        setState(() => _stickers = _stickers.where((x) => x.id != id).toList());
      } else {
        await controller.deleteServerEmoji(id);
        if (!mounted) return;
        setState(() => _emojis = _emojis.where((x) => x.id != id).toList());
      }
    } on Object catch (error) {
      if (!mounted) return;
      showPikoToast(
        context: context,
        message: error.toString(),
        variant: PikoToastVariant.danger,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final assets = _stickerMode ? _stickers : _emojis;
    if (_loading) return const Center(child: PikoSpinner());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          'Emoji & stickers',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 21,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          'Upload, rename, and remove custom assets for this server.',
          style: TextStyle(color: colors.textSecondary, fontSize: 12.5),
        ),
        const SizedBox(height: 16),
        Row(
          children: <Widget>[
            PikoButton(
              label: 'Emoji',
              variant: _stickerMode
                  ? PikoButtonVariant.ghost
                  : PikoButtonVariant.secondary,
              icon: LucideIcons.smile,
              onPressed: () => setState(() => _stickerMode = false),
            ),
            const SizedBox(width: 8),
            PikoButton(
              label: 'Stickers',
              variant: _stickerMode
                  ? PikoButtonVariant.secondary
                  : PikoButtonVariant.ghost,
              icon: LucideIcons.sticker,
              onPressed: () => setState(() => _stickerMode = true),
            ),
          ],
        ),
        const SizedBox(height: 16),
        PikoSettingsSection(
          title: 'Add ${_stickerMode ? 'a sticker' : 'an emoji'}',
          description:
              'Image files are uploaded to your server’s ${_stickerMode ? 'sticker' : 'emoji'} collection.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              PikoInput(controller: _name, hintText: 'Asset name'),
              const SizedBox(height: 9),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      _file?.name ?? 'No image selected',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  PikoButton(
                    label: 'Choose image',
                    variant: PikoButtonVariant.secondary,
                    icon: LucideIcons.imagePlus,
                    onPressed: _chooseFile,
                  ),
                  const SizedBox(width: 8),
                  PikoButton(
                    label: _saving ? 'Uploading…' : 'Upload',
                    icon: LucideIcons.upload,
                    loading: _saving,
                    onPressed:
                        _saving || _file == null || _name.text.trim().isEmpty
                        ? null
                        : _upload,
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 10),
          PikoBanner(variant: PikoBannerVariant.danger, message: _error!),
        ],
        const SizedBox(height: 18),
        Text(
          '${_stickerMode ? 'Stickers' : 'Emoji'} (${assets.length})',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 9),
        if (assets.isEmpty)
          PikoBanner(
            variant: PikoBannerVariant.info,
            message:
                'No ${_stickerMode ? 'stickers' : 'emoji'} have been added to this server yet.',
          ),
        for (final item in assets) _assetRow(item, sticker: _stickerMode),
      ],
    );
  }

  Widget _assetRow(Object item, {required bool sticker}) {
    final id = sticker ? (item as YapinSticker).id : (item as YapinEmoji).id;
    final name = sticker
        ? (item as YapinSticker).name
        : (item as YapinEmoji).name;
    final path = sticker
        ? (item as YapinSticker).path
        : (item as YapinEmoji).path;
    final colors = context.pikoColors;
    final url = YapinMediaUrlBuilder.resolve(
      sticker ? 'stickers' : 'emojis',
      path,
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(PikoRadii.md),
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 38,
            height: 38,
            child: url == null
                ? Icon(
                    sticker ? LucideIcons.sticker : LucideIcons.smile,
                    color: colors.textMuted,
                  )
                : PikoMediaImage(
                    url: url,
                    width: 38,
                    height: 38,
                    cacheWidth: 96,
                    cacheHeight: 96,
                  ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              name,
              style: TextStyle(
                color: colors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          PikoIconButton(
            icon: LucideIcons.pencil,
            tooltip: 'Rename',
            onPressed: () => _rename(id: id, current: name, sticker: sticker),
          ),
          PikoIconButton(
            icon: LucideIcons.trash2,
            tooltip: 'Remove',
            onPressed: () => _delete(id, sticker),
          ),
        ],
      ),
    );
  }
}
