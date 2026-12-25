import 'package:devscope/src/ui/debug_english_texts.dart';
import 'package:devscope/src/ui/dk_tokens.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// A page of the debug panel, pushed on the app's navigator. The page is
/// built in a [DebugPanelShell], so it works under any app.
Route<T> debugKitRoute<T>({required WidgetBuilder builder, String? name}) {
  return DebugKitPageRoute<T>(
    settings: RouteSettings(name: name),
    builder: (context) => DebugPanelShell(child: Builder(builder: builder)),
  );
}

/// The route of a debug panel page: it moves in the panel's own way, not the
/// app's.
///
/// A [MaterialPageRoute] takes its page animation from the app's theme. On
/// Android that animation paints the app's `surface` color behind the pages
/// while it runs: white in a light app, a white flash between two black
/// panel pages on every open and back. This route uses, whatever the app's
/// theme says, the iOS slide on Apple platforms (it paints nothing),
/// Android's predictive back on Android (the swipe preview, and a fade on a
/// black background for a tap) and the zoom on black elsewhere.
class DebugKitPageRoute<T> extends MaterialPageRoute<T> {
  DebugKitPageRoute({required super.builder, super.settings});

  static const PageTransitionsBuilder _appleSlide =
      CupertinoPageTransitionsBuilder();
  static const PageTransitionsBuilder _androidPredictiveBack =
      PredictiveBackPageTransitionsBuilder(fallbackColor: DkColors.black);
  static const PageTransitionsBuilder _zoomOnBlack = ZoomPageTransitionsBuilder(
    backgroundColor: DkColors.black,
  );

  /// The page animation of a panel page on [platform].
  static PageTransitionsBuilder transitionsBuilderFor(
    TargetPlatform platform,
  ) => switch (platform) {
    TargetPlatform.iOS || TargetPlatform.macOS => _appleSlide,
    TargetPlatform.android => _androidPredictiveBack,
    TargetPlatform.fuchsia ||
    TargetPlatform.windows ||
    TargetPlatform.linux => _zoomOnBlack,
  };

  PageTransitionsBuilder get _transitionsBuilder =>
      transitionsBuilderFor(Theme.of(navigator!.context).platform);

  @override
  Duration get transitionDuration => _transitionsBuilder.transitionDuration;

  @override
  Duration get reverseTransitionDuration =>
      _transitionsBuilder.reverseTransitionDuration;

  // No animation handed to the page below: an app page under the panel keeps
  // its own (in the app's colors), and a panel page under another one uses
  // this route's own.
  @override
  DelegatedTransitionBuilder? get delegatedTransition => null;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => transitionsBuilderFor(
    Theme.of(context).platform,
  ).buildTransitions<T>(this, context, animation, secondaryAnimation, child);
}

/// What every debug panel page needs, whatever the app is built with:
///
/// - Flutter's own texts (a tooltip, a date picker) in English, as the rest
///   of the panel, whatever the app's language ([DebugEnglishTexts]);
/// - its own `ScaffoldMessenger`, so the panel's toasts show in every app.
class DebugPanelShell extends StatelessWidget {
  const DebugPanelShell({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DebugEnglishTexts(child: ScaffoldMessenger(child: child));
  }
}

/// The copy and paste menu of the panel's texts and fields
/// (`contextMenuBuilder`).
///
/// Flutter's own menus, dark and in English: the menu opens on the app's top
/// overlay, outside the page's theme and [DebugPanelShell], and fails there
/// in an app without Material's texts.
Widget debugPanelContextMenu(
  BuildContext context,
  EditableTextState editableTextState,
) {
  if (SystemContextMenu.isSupportedByField(editableTextState)) {
    return SystemContextMenu.editableText(editableTextState: editableTextState);
  }
  return DebugEnglishTexts(
    child: Theme(
      data: DkTheme.panel(),
      child: AdaptiveTextSelectionToolbar.editableText(
        editableTextState: editableTextState,
      ),
    ),
  );
}
