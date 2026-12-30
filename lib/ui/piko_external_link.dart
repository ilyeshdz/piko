import 'package:material_ui/material_ui.dart';

import 'piko_button.dart';
import 'piko_checkbox.dart';
import 'piko_dialog.dart';
import 'tokens.dart';

/// Asks before opening an untrusted external domain.
///
/// Returns `true` when the user chose to open the link, and invokes
/// [onTrustDomain] when they also chose to trust the domain for later links.
Future<bool> confirmPikoExternalLink({
  required BuildContext context,
  required String url,
  required Set<String> trustedDomains,
  required ValueChanged<String> onTrustDomain,
  String sourceName = 'Piko',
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
        title: 'Leaving $sourceName',
        subtitle: 'This link is taking you to the following website.',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                color: context.pikoColors.composerBg,
                borderRadius: BorderRadius.circular(PikoRadii.sm),
                border: Border.all(color: context.pikoColors.border),
              ),
              child: SelectableText(
                url,
                maxLines: 2,
                style: TextStyle(
                  color: context.pikoColors.textSecondary,
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                PikoCheckbox(
                  value: trust,
                  semanticLabel: 'Trust $domain links from now on',
                  onChanged: (value) => setDialogState(() => trust = value),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Trust $domain links from now on',
                    style: TextStyle(
                      color: context.pikoColors.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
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
