import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../ui/piko_ui.dart';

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

    await showPikoDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Alpha notice',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 180),
      builder: (dialogContext) => PopScope(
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

    return PikoDialog(
      title: 'Piko is in alpha',
      maxWidth: 430,
      padding: const EdgeInsets.all(24),
      showCloseButton: false,
      scrollable: false,
      backgroundColor: colors.chatBg,
      content: Text(
        'This is an early alpha build, so expect bugs and unfinished features. Piko checks for newer alpha builds on launch and updates automatically so you can follow its progress.',
        style: TextStyle(
          color: colors.textSecondary,
          fontSize: 14,
          height: 1.5,
        ),
      ),
      actions: <Widget>[
        PikoButton(label: 'Continue', onPressed: onContinue),
      ],
    );
  }
}
