import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../ui/piko_button.dart';
import '../../ui/tokens.dart';

/// Shows the alpha notice once per local installation before the app is used.
class AlphaNoticeGate extends StatefulWidget {
  const AlphaNoticeGate({super.key, required this.child});

  final Widget child;

  @override
  State<AlphaNoticeGate> createState() => _AlphaNoticeGateState();
}

class _AlphaNoticeGateState extends State<AlphaNoticeGate> {
  static const _dismissedKey = 'piko.alpha_notice.dismissed.v1';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showIfNeeded());
  }

  Future<void> _showIfNeeded() async {
    SharedPreferences? preferences;
    try {
      preferences = await SharedPreferences.getInstance();
    } on Object {
      // Still show the notice if local preferences cannot be opened.
    }
    if (!mounted || preferences?.getBool(_dismissedKey) == true) {
      return;
    }

    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Alpha notice',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 180),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          FadeTransition(opacity: animation, child: child),
      pageBuilder: (dialogContext, _, _) => PopScope(
        canPop: false,
        child: _AlphaNoticeDialog(
          onContinue: () async {
            try {
              await preferences?.setBool(_dismissedKey, true);
            } on Object {
              // The notice can still be dismissed for this session.
            }
            if (dialogContext.mounted) Navigator.of(dialogContext).pop();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _AlphaNoticeDialog extends StatelessWidget {
  const _AlphaNoticeDialog({required this.onContinue});

  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final colors = context.pikoColors;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: colors.chatBg,
            borderRadius: BorderRadius.circular(PikoRadii.xl),
            border: Border.all(color: colors.borderStrong),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.45),
                blurRadius: 32,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Piko is in alpha',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'This is an early build and may contain a lot of bugs or unfinished features. Things may not always work as expected.',
                style: TextStyle(
                  color: colors.textSecondary,
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: PikoButton(label: 'Continue', onPressed: onContinue),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
