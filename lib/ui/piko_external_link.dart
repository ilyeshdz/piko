import 'package:material_ui/material_ui.dart';

import 'piko_button.dart';
import 'piko_checkbox.dart';
import 'piko_dialog.dart';
import 'tokens.dart';

/// Branded trust option shown when a link is about to leave Piko.
class PikoExternalLinkTrustOption extends StatelessWidget {
  const PikoExternalLinkTrustOption({
    super.key,
    required this.domain,
    required this.value,
    required this.onChanged,
  });

  final String domain;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 34),
      child: Row(
        children: <Widget>[
          PikoCheckbox(
            value: value,
            size: 21,
            semanticLabel: 'Trust $domain links from now on',
            onChanged: onChanged,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: TextStyle(color: colors.textSecondary, fontSize: 13),
                children: <InlineSpan>[
                  TextSpan(text: 'Trust '),
                  TextSpan(
                    text: domain,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  TextSpan(text: ' links from now on'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExternalUrlDisplay extends StatelessWidget {
  const _ExternalUrlDisplay({required this.url, required this.uri});

  final String url;
  final Uri uri;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;
    final schemeEnd = url.indexOf('://');
    final authorityStart = schemeEnd + 3;
    final authorityEnd = url.indexOf(RegExp(r'[/\?#]'), authorityStart);
    final end = authorityEnd < 0 ? url.length : authorityEnd;
    final authority = url.substring(authorityStart, end);
    final userInfoEnd = authority.lastIndexOf('@');
    final hostStart = userInfoEnd < 0
        ? authorityStart
        : authorityStart + userInfoEnd + 1;
    final hostEnd = authorityStart + authority.length;
    final hostLength = (hostEnd - hostStart).clamp(
      0,
      uri.host.length + (uri.hasPort ? uri.port.toString().length + 1 : 0),
    );
    final hostEndIndex = (hostStart + hostLength).clamp(hostStart, end);

    return Container(
      key: const ValueKey<String>('piko-external-link-url'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: colors.composerBg,
        borderRadius: BorderRadius.circular(PikoRadii.sm),
        border: Border.all(color: colors.border),
      ),
      child: SelectableText.rich(
        TextSpan(
          style: TextStyle(color: colors.textMuted, fontSize: 12),
          children: <InlineSpan>[
            TextSpan(text: url.substring(0, hostStart)),
            TextSpan(
              text: url.substring(hostStart, hostEndIndex),
              style: TextStyle(
                color: colors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            TextSpan(text: url.substring(hostEndIndex)),
          ],
        ),
        maxLines: 1,
      ),
    );
  }
}

/// Asks before opening an untrusted external domain.
///
/// Returns `true` when the user chose to open the link, and invokes
/// [onTrustDomain] when they also chose to trust the domain for later links.
Future<bool> confirmPikoExternalLink({
  required BuildContext context,
  required String url,
  required Set<String> trustedDomains,
  required ValueChanged<String> onTrustDomain,
}) async {
  final uri = Uri.tryParse(url);
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
    return false;
  }
  final domain = uri.host.toLowerCase();
  if (domain.isEmpty || trustedDomains.contains(domain)) return true;

  var trust = false;
  final approved = await showPikoDialog<bool>(
    context: context,
    barrierLabel: 'Review external link',
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => PikoDialog(
        title: 'Leaving Piko',
        subtitle: 'This link is taking you to the following website.',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _ExternalUrlDisplay(url: url, uri: uri),
            const SizedBox(height: 10),
            PikoExternalLinkTrustOption(
              domain: domain,
              value: trust,
              onChanged: (value) => setDialogState(() => trust = value),
            ),
          ],
        ),
        actions: <Widget>[
          PikoButton(
            label: 'Go Back',
            variant: PikoButtonVariant.secondary,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          PikoButton(
            label: 'Visit Site',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    ),
  );
  if (approved == true && trust) onTrustDomain(domain);
  return approved == true;
}
