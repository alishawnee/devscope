// A panel page, its app bar, bottom sheets and toasts.
import 'package:devscope/src/ui/debug_kit_route.dart';
import 'package:devscope/src/ui/dk_text.dart';
import 'package:devscope/src/ui/dk_tokens.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The kit's app bar.
/// A page of the debug panel: left to right, in the panel's dark theme,
/// with [title] and [actions] in the app bar and [body] below.
class DkPanelPage extends StatelessWidget {
  const DkPanelPage({
    super.key,
    required this.title,
    this.actions,
    required this.body,
  });

  final Widget title;
  final List<Widget>? actions;
  final Widget body;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: Theme(
      data: DkTheme.panel(),
      child: Scaffold(
        appBar: AppBar(title: title, actions: actions),
        body: body,
      ),
    ),
  );
}

/// The kit's bottom sheet.
abstract final class DkBottomSheet {
  static Future<T?> show<T>({
    required BuildContext context,
    required Widget child,
    bool isScrollControlled = false,
  }) => showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: true,
    backgroundColor: DkColors.gray900,
    // A sheet is built under the app's navigator, outside the page's shell.
    // Above the keyboard, so it covers neither a field nor the button.
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DebugPanelShell(child: child),
    ),
  );
}

class DkBottomSheetDragHandle extends StatelessWidget {
  const DkBottomSheetDragHandle({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 36,
      height: 4,
      margin: DkSpacing.space2.verticalInsets,
      decoration: const BoxDecoration(
        color: DkColors.gray600,
        borderRadius: DkRadius.full,
      ),
    ),
  );
}

/// Short messages at the bottom of the screen.
abstract final class DkToast {
  static void showSuccess(BuildContext context, String message) =>
      _show(context, message, DkColors.success);

  static void showError(BuildContext context, String message) =>
      _show(context, message, DkColors.error);

  static void showInfo(BuildContext context, String message) =>
      _show(context, message, DkColors.info);

  static void _show(BuildContext context, String message, Color color) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
          content: DkText(message, style: DkTextStyle.bodyMedium),
        ),
      );
  }
}
