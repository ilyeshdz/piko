import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_controller.dart';
import '../../core/platform/window_bridge.dart';
import '../../core/update/update_models.dart';
import '../../ui/piko_ui.dart';
import '../settings/settings_controller.dart';
import 'update_controller.dart';

Future<void> _openExternalLink(
  BuildContext context,
  WidgetRef ref,
  String? url,
) async {
  if (url == null || url.trim().isEmpty) return;
  final settings = ref.read(settingsControllerProvider);
  final approved = await confirmPikoExternalLink(
    context: context,
    url: url,
    trustedDomains: settings.trustedLinkDomains,
    onTrustDomain: ref
        .read(settingsControllerProvider.notifier)
        .trustLinkDomain,
  );
  if (!approved || !context.mounted) return;
  await ref.read(nativeBrowserBridgeProvider).openExternalUrl(url);
}

/// Runs launch update checks, handles native "Check for Updates…" menu calls,
/// and displays the one-time "What's new" dialog after restarting into an update.
class PikoUpdateGate extends ConsumerStatefulWidget {
  const PikoUpdateGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<PikoUpdateGate> createState() => _PikoUpdateGateState();
}

class _PikoUpdateGateState extends ConsumerState<PikoUpdateGate> {
  StreamSubscription<void>? _menuCheckSub;
  bool _showingWhatsNew = false;

  @override
  void initState() {
    super.initState();
    _menuCheckSub = ref
        .read(windowBridgeProvider)
        .onCheckForUpdates
        .listen((_) => unawaited(_handleMenuCheck()));
    WidgetsBinding.instance.addPostFrameCallback((_) => _initialize());
  }

  @override
  void dispose() {
    _menuCheckSub?.cancel();
    super.dispose();
  }

  Future<void> _initialize() async {
    if (!mounted) return;
    await ref.read(updateControllerProvider.notifier).initializeOnLaunch();
    if (!mounted) return;
    final whatsNew = ref.read(updateControllerProvider).whatsNewRelease;
    if (whatsNew != null) {
      unawaited(_showWhatsNew(whatsNew));
    }
  }

  Future<void> _handleMenuCheck() async {
    if (!mounted) return;
    await ref
        .read(updateControllerProvider.notifier)
        .checkForUpdates(manual: true, autoDownload: true);
    if (!mounted) return;
    final updateState = ref.read(updateControllerProvider);
    if (updateState.phase == UpdatePhase.upToDate) {
      showPikoToast(
        context: context,
        message:
            "You're up to date (${updateState.currentBuild.displayVersion}).",
        variant: PikoToastVariant.success,
      );
    } else if (updateState.phase == UpdatePhase.error) {
      showPikoToast(
        context: context,
        message: updateState.errorMessage ?? 'Could not check for updates.',
        variant: PikoToastVariant.danger,
      );
    } else if (updateState.hasUpdateAvailable ||
        updateState.phase == UpdatePhase.readyToInstall) {
      await UpdateDetailsDialog.show(context);
    }
  }

  Future<void> _showWhatsNew(PikoUpdateRelease release) async {
    if (_showingWhatsNew || !mounted) return;
    _showingWhatsNew = true;
    try {
      await WhatsNewDialog.show(context, release);
    } finally {
      _showingWhatsNew = false;
      if (mounted) {
        await ref.read(updateControllerProvider.notifier).dismissWhatsNew();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<PikoUpdateRelease?>(
      updateControllerProvider.select((s) => s.whatsNewRelease),
      (_, next) {
        if (next != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) unawaited(_showWhatsNew(next));
          });
        }
      },
    );
    return widget.child;
  }
}

/// Compact titlebar button rendered only when an update is available,
/// downloading, verifying, or ready to install.
class PikoUpdateTitlebarAction extends ConsumerWidget {
  const PikoUpdateTitlebarAction({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(updateControllerProvider);
    if (!state.shouldShowTitlebarIndicator) {
      return const SizedBox.shrink();
    }

    final tooltip = switch (state.phase) {
      UpdatePhase.downloading =>
        'Downloading update (${(state.downloadProgress * 100).round()}%)',
      UpdatePhase.verifying => 'Verifying update…',
      UpdatePhase.installing => 'Installing update…',
      UpdatePhase.readyToInstall => 'Update ready — click to restart',
      _ =>
        state.latestRelease != null
            ? 'Update available (${state.latestRelease!.displayTitle})'
            : 'Update available',
    };

    return PikoIconButton(
      icon: LucideIcons.download,
      size: 24,
      iconSize: 14,
      active: state.phase == UpdatePhase.readyToInstall,
      tooltip: tooltip,
      tooltipDirection: PikoTooltipDirection.bottom,
      onPressed: () => UpdateDetailsDialog.show(context),
    );
  }
}

/// Full-bleed notification bar shown beneath the window titlebar whenever an
/// update is available, downloading, verifying, ready, or installing.
class PikoUpdateBar extends ConsumerWidget {
  const PikoUpdateBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(updateControllerProvider);
    if (!state.shouldShowBanner) {
      return const SizedBox.shrink();
    }

    final controller = ref.read(updateControllerProvider.notifier);
    final colors = context.pikoColors;
    final releaseLabel = state.latestRelease?.displayTitle ?? 'a new build';
    final percent = (state.downloadProgress * 100).round().clamp(0, 100);
    final canInstall = state.eligibility.canInstallInPlace;

    Widget content;
    switch (state.phase) {
      case UpdatePhase.downloading:
        content = Row(
          children: <Widget>[
            Icon(LucideIcons.download, size: 15, color: colors.accent),
            const SizedBox(width: 8),
            Text(
              'Updating Piko to $releaseLabel… $percent%',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 220),
                child: PikoProgressBar(value: state.downloadProgress),
              ),
            ),
            const Spacer(),
            PikoButton(
              label: 'Cancel',
              variant: PikoButtonVariant.ghost,
              size: PikoButtonSize.sm,
              onPressed: controller.cancelDownload,
            ),
          ],
        );
      case UpdatePhase.verifying:
      case UpdatePhase.installing:
        final label = state.phase == UpdatePhase.verifying
            ? 'Verifying $releaseLabel…'
            : 'Restarting to install $releaseLabel…';
        content = Row(
          children: <Widget>[
            const PikoSpinner(size: 14, strokeWidth: 1.8),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        );
      case UpdatePhase.readyToInstall:
        content = Row(
          children: <Widget>[
            Icon(LucideIcons.sparkles, size: 15, color: colors.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Piko $releaseLabel is ready to install.',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            PikoButton(
              label: "What's new",
              variant: PikoButtonVariant.ghost,
              size: PikoButtonSize.sm,
              onPressed: () => UpdateDetailsDialog.show(context),
            ),
            const SizedBox(width: 6),
            PikoButton(
              label: 'Restart & update',
              size: PikoButtonSize.sm,
              onPressed: controller.installAndRestart,
            ),
            const SizedBox(width: 4),
            PikoIconButton(
              icon: LucideIcons.x,
              tooltip: 'Dismiss',
              size: 24,
              iconSize: 14,
              onPressed: controller.dismissBanner,
            ),
          ],
        );
      case UpdatePhase.available:
        final hint = !canInstall && state.eligibility.reason != null
            ? ' — ${state.eligibility.reason}'
            : '';
        content = Row(
          children: <Widget>[
            Icon(LucideIcons.download, size: 15, color: colors.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Piko $releaseLabel is available$hint',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            PikoButton(
              label: "What's new",
              variant: PikoButtonVariant.ghost,
              size: PikoButtonSize.sm,
              onPressed: () => UpdateDetailsDialog.show(context),
            ),
            const SizedBox(width: 6),
            if (canInstall &&
                state.latestRelease?.assetFor(state.platform) != null)
              PikoButton(
                label: 'Update now',
                size: PikoButtonSize.sm,
                onPressed: controller.downloadAndStageUpdate,
              )
            else
              PikoButton(
                label: 'Download',
                size: PikoButtonSize.sm,
                onPressed: () => _openExternalLink(
                  context,
                  ref,
                  state.latestRelease?.releaseUrl ??
                      'https://github.com/ilyeshdz/piko/releases',
                ),
              ),
            const SizedBox(width: 4),
            PikoIconButton(
              icon: LucideIcons.x,
              tooltip: 'Dismiss',
              size: 24,
              iconSize: 14,
              onPressed: controller.dismissBanner,
            ),
          ],
        );
      case UpdatePhase.idle:
      case UpdatePhase.checking:
      case UpdatePhase.upToDate:
      case UpdatePhase.error:
        return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: colors.accentSoft,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: content,
    );
  }
}

/// Modal dialog displaying details, changelog, progress, and actions for an
/// available or staged Piko update.
class UpdateDetailsDialog extends ConsumerWidget {
  const UpdateDetailsDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showPikoDialog<void>(
      context: context,
      barrierLabel: 'Piko update',
      builder: (_) => const UpdateDetailsDialog(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(updateControllerProvider);
    final controller = ref.read(updateControllerProvider.notifier);
    final colors = context.pikoColors;
    final release = state.latestRelease;
    final canInstall =
        state.eligibility.canInstallInPlace &&
        release?.assetFor(state.platform) != null;

    final subtitleParts = <String>[
      if (release?.version.isNotEmpty == true) release!.version,
      if (release?.shortCommit.isNotEmpty == true) release!.shortCommit,
    ];

    final actions = <Widget>[
      PikoButton(
        label: 'View on GitHub',
        variant: PikoButtonVariant.ghost,
        onPressed: () => _openExternalLink(
          context,
          ref,
          release?.releaseUrl ?? 'https://github.com/ilyeshdz/piko/releases',
        ),
      ),
      if (state.phase == UpdatePhase.readyToInstall)
        PikoButton(
          label: 'Restart & update',
          onPressed: () {
            Navigator.of(context).pop();
            unawaited(controller.installAndRestart());
          },
        )
      else if (state.phase == UpdatePhase.downloading)
        PikoButton(
          label: 'Cancel',
          variant: PikoButtonVariant.secondary,
          onPressed: controller.cancelDownload,
        )
      else if (canInstall)
        PikoButton(
          label: 'Download & install',
          loading:
              state.phase == UpdatePhase.verifying ||
              state.phase == UpdatePhase.installing,
          onPressed: state.isBusy ? null : controller.downloadAndStageUpdate,
        )
      else
        PikoButton(
          label: 'Open download',
          onPressed: () => _openExternalLink(
            context,
            ref,
            release?.releaseUrl ?? 'https://github.com/ilyeshdz/piko/releases',
          ),
        ),
    ];

    return PikoDialog(
      title: release != null ? 'Piko ${release.displayTitle}' : 'Piko update',
      subtitle: subtitleParts.isEmpty ? null : subtitleParts.join(' · '),
      maxWidth: 480,
      backgroundColor: colors.chatBg,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              PikoBadgePill(
                label: 'ALPHA',
                backgroundColor: colors.accentSoft,
                foregroundColor: colors.accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Currently on ${state.currentBuild.displayVersion}',
                  style: TextStyle(color: colors.textMuted, fontSize: 12),
                ),
              ),
            ],
          ),
          if (!state.eligibility.canInstallInPlace &&
              state.eligibility.reason != null) ...<Widget>[
            const SizedBox(height: 12),
            PikoBanner(
              message: state.eligibility.reason!,
              variant: PikoBannerVariant.warning,
            ),
          ],
          if (state.errorMessage != null) ...<Widget>[
            const SizedBox(height: 12),
            PikoBanner(
              message: state.errorMessage!,
              variant: PikoBannerVariant.danger,
            ),
          ],
          if (state.phase == UpdatePhase.downloading ||
              state.phase == UpdatePhase.verifying) ...<Widget>[
            const SizedBox(height: 14),
            PikoProgressBar(value: state.downloadProgress),
            const SizedBox(height: 6),
            Text(
              state.phase == UpdatePhase.verifying
                  ? 'Verifying checksum and extracting…'
                  : 'Downloading… ${(state.downloadProgress * 100).round()}%',
              style: TextStyle(color: colors.textSecondary, fontSize: 12),
            ),
          ],
          const SizedBox(height: 16),
          _ChangelogList(release: release),
        ],
      ),
      actions: actions,
    );
  }
}

/// Dialog shown once after Piko restarts into a newly installed build.
class WhatsNewDialog extends ConsumerWidget {
  const WhatsNewDialog({super.key, required this.release});

  final PikoUpdateRelease release;

  static Future<void> show(BuildContext context, PikoUpdateRelease release) {
    return showPikoDialog<void>(
      context: context,
      barrierLabel: "What's new in Piko",
      builder: (_) => WhatsNewDialog(release: release),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.pikoColors;
    return PikoDialog(
      title: "What's new in ${release.displayTitle}",
      subtitle: release.shortCommit.isNotEmpty
          ? '${release.version} · ${release.shortCommit}'
          : release.version,
      maxWidth: 460,
      backgroundColor: colors.chatBg,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              PikoBadgePill(
                label: 'UPDATED',
                backgroundColor: colors.online.withValues(alpha: 0.14),
                foregroundColor: colors.online,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Piko updated automatically.',
                  style: TextStyle(color: colors.textSecondary, fontSize: 12.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _ChangelogList(release: release),
        ],
      ),
      actions: <Widget>[
        PikoButton(
          label: 'Release notes',
          variant: PikoButtonVariant.ghost,
          onPressed: () => _openExternalLink(context, ref, release.releaseUrl),
        ),
        PikoButton(
          label: 'Got it',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _ChangelogList extends StatelessWidget {
  const _ChangelogList({required this.release});

  final PikoUpdateRelease? release;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final changes = release?.changes ?? const <String>[];
    final fallbackNotes = (release?.notes ?? '').trim();

    if (changes.isEmpty && fallbackNotes.isEmpty) {
      return Text(
        'Bug fixes, polish, and ongoing alpha improvements.',
        style: TextStyle(
          color: colors.textSecondary,
          fontSize: 13,
          height: 1.45,
        ),
      );
    }

    if (changes.isEmpty) {
      return Text(
        fallbackNotes,
        style: TextStyle(
          color: colors.textSecondary,
          fontSize: 13,
          height: 1.45,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          "What's changed",
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        for (final item in changes)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 6, right: 8),
                  child: Container(
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    item,
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
