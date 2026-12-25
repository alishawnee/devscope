import 'package:devscope/src/qa/debug_qa_build.dart';
import 'package:devscope/src/qa/debug_qa_lock.dart';
import 'package:devscope/src/qa/devscope_qa_access.dart';
import 'package:devscope/src/ui/debug_kit_route.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The QA build's badge: `QA BUILD · expires 2027-01-31`, on the debug
/// home and the gate's pages. Nothing outside a QA build.
class DebugQaBuildBanner extends StatelessWidget {
  const DebugQaBuildBanner({super.key});

  static const Key bannerKey = ValueKey('debug-qa-build-banner');

  @override
  Widget build(BuildContext context) {
    if (!DebugQaBuild.isQaBuild) return const SizedBox.shrink();
    return Container(
      key: bannerKey,
      margin: EdgeInsetsDirectional.only(bottom: DkSpacing.space3),
      padding: DkSpacing.space2.allInsets,
      decoration: BoxDecoration(
        color: DkColors.warning.withValues(alpha: 0.15),
        border: Border.all(color: DkColors.warning),
        borderRadius: DkRadius.lg,
      ),
      child: DkText(
        DebugQaBuild.badgeText,
        style: DkTextStyle.smallMedium,
        color: DkTextColor.warning,
        textAlign: TextAlign.center,
      ),
    );
  }
}

/// Says why the panel does not open (a QA build pointed at production, or
/// one that expired).
class DebugQaRefusalScreen extends StatelessWidget {
  const DebugQaRefusalScreen({super.key, required this.reason});

  final String reason;

  @override
  Widget build(BuildContext context) {
    return DkPanelPage(
      title: const DkText(
        'Debug panel unavailable',
        style: DkTextStyle.titleLg,
      ),
      body: ListView(
        padding: DkSpacing.space4.allInsets,
        children: [
          const DebugQaBuildBanner(),
          DkText('It does not open: $reason'),
        ],
      ),
    );
  }
}

/// Asks for the QA PIN; pops true once it is right.
class DebugQaPinScreen extends StatefulWidget {
  const DebugQaPinScreen({super.key, required this.access});

  final DevScopeQaAccess access;

  static const Key fieldKey = ValueKey('debug-qa-pin-field');
  static const Key unlockKey = ValueKey('debug-qa-pin-unlock');

  @override
  State<DebugQaPinScreen> createState() => _DebugQaPinScreenState();
}

class _DebugQaPinScreenState extends State<DebugQaPinScreen> {
  final TextEditingController pinController = TextEditingController();
  String? errorText;

  @override
  void dispose() {
    pinController.dispose();
    super.dispose();
  }

  static String _waitText(Duration wait) {
    final seconds = (wait.inMilliseconds / 1000).ceil();
    return seconds >= 60
        ? 'Too many wrong PINs: try again in ${(seconds / 60).ceil()} min'
        : 'Too many wrong PINs: try again in $seconds s';
  }

  void submit() {
    final result = DebugQaLock.tryPin(widget.access, pinController.text);
    pinController.clear();
    switch (result) {
      case DebugQaPinResult.unlocked:
        Navigator.of(context).pop(true);
      case DebugQaPinResult.wrong:
        final wait = DebugQaLock.retryIn;
        setState(
          () => errorText = wait == null ? 'Wrong PIN' : _waitText(wait),
        );
      case DebugQaPinResult.waiting:
        // Null when the wait ended just now.
        final wait = DebugQaLock.retryIn;
        setState(
          () => errorText = wait == null ? 'Try again' : _waitText(wait),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return DkPanelPage(
      title: const DkText('Debug panel locked', style: DkTextStyle.titleLg),
      body: ListView(
        padding: DkSpacing.space4.allInsets,
        children: [
          const DebugQaBuildBanner(),
          TextField(
            key: DebugQaPinScreen.fieldKey,
            controller: pinController,
            autofocus: true,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            keyboardType: TextInputType.visiblePassword,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => submit(),
            contextMenuBuilder: debugPanelContextMenu,
            decoration: InputDecoration(
              labelText: 'QA PIN',
              errorText: errorText,
              border: const OutlineInputBorder(borderRadius: DkRadius.lg),
            ),
          ),
          Padding(
            padding: EdgeInsetsDirectional.only(top: DkSpacing.space4),
            child: DkButton.primary(
              key: DebugQaPinScreen.unlockKey,
              text: 'Unlock',
              isFullWidth: true,
              onPressed: submit,
            ),
          ),
        ],
      ),
    );
  }
}
