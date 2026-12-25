import 'dart:async';

import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/logger/dev_logger.dart';
import 'package:devscope/src/logs/debug_logs_search_field.dart';
import 'package:devscope/src/logs/debug_masked_talker.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/debug_english_texts.dart';
import 'package:devscope/src/ui/dk_tokens.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:material_ui/material_ui.dart' as mui;
import 'package:talker_flutter/talker_flutter.dart';

/// Every log line of the app's Talker, masked, in Talker's own
/// screen: filters and search, and in its app bar the log monitor, the
/// settings and the actions (reverse, expand, copy, share, clean).
///
/// The screen shows a masked copy of the Talker ([DebugMaskedTalker]), so
/// what it shows, copies and shares is masked; the app's Talker and its
/// history are left as they are (Clean history still empties both).
class DebugLogsScreen extends StatefulWidget {
  const DebugLogsScreen({super.key, this.talker});

  /// [DevScope.talker]'s Talker when null.
  final Talker? talker;

  @override
  State<DebugLogsScreen> createState() => _DebugLogsScreenState();
}

class _DebugLogsScreenState extends State<DebugLogsScreen>
    with DebugDarkModeWhileOpen {
  /// Flutter's notice for a list tile drawn inside a colored box. Talker's
  /// own settings and actions sheets do that (talker_flutter 5.3.0), which
  /// newer Flutter reports as an error each time they open: harmless (only
  /// the tap ripple is hidden), but noise in the logs and a false crash.
  static const String _talkerHiddenInkNotice =
      'ListTile background color or ink splashes may be invisible.';

  FlutterExceptionHandler? _handlerBefore;

  late DebugMaskedTalker _maskedTalker;

  /// Whether [_maskedTalker] held a line when Talker's screen was built.
  ///
  /// Talker's app bar measures its height once, when first laid out
  /// (talker_flutter 5.x): opened on an empty history it has no filter
  /// chips, and the first line logged after adds their row, which then
  /// overflows the bar. The screen is built again, once, when that first
  /// line comes, so the bar measures the chips too.
  bool _hadLines = false;

  StreamSubscription<TalkerData>? _firstLineSubscription;

  /// True while an error is being passed on: if the handler before ends up
  /// calling this one again (the crash recorder reinstalled meanwhile), the
  /// error is shown once instead of looping between the two.
  bool _isPassingOn = false;

  @override
  void initState() {
    super.initState();
    _handlerBefore = FlutterError.onError;
    FlutterError.onError = _passOnAllButTalkerNotice;
    _follow(DebugMaskedTalker(_sourceTalker));
  }

  /// Shows [maskedTalker], and builds Talker's screen again when its first
  /// line comes ([_hadLines]).
  void _follow(DebugMaskedTalker maskedTalker) {
    _maskedTalker = maskedTalker;
    _hadLines = maskedTalker.history.isNotEmpty;
    _screenRevision.value++;
    unawaited(_firstLineSubscription?.cancel());
    _firstLineSubscription = _hadLines
        ? null
        : maskedTalker.stream.listen((_) => _rebuildOnFirstLine());
  }

  void _rebuildOnFirstLine() {
    unawaited(_firstLineSubscription?.cancel());
    _firstLineSubscription = null;
    if (!mounted || _hadLines) return;
    setState(() => _hadLines = true);
    _screenRevision.value++;
  }

  Talker get _sourceTalker => widget.talker ?? DebugKitRuntime.talker;

  @override
  void didUpdateWidget(DebugLogsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(_maskedTalker.source, _sourceTalker)) {
      unawaited(_maskedTalker.dispose());
      _follow(DebugMaskedTalker(_sourceTalker));
    }
  }

  @override
  void dispose() {
    unawaited(_firstLineSubscription?.cancel());
    unawaited(_maskedTalker.dispose());
    _screenRevision.dispose();
    // Only when nothing replaced it since (Crashlytics set up meanwhile).
    if (FlutterError.onError == _passOnAllButTalkerNotice) {
      FlutterError.onError = _handlerBefore;
    }
    super.dispose();
  }

  /// While the Logs screen is open, drops only Talker's hidden-ink notice
  /// (its actions sheet cannot be fixed from outside talker_flutter); every
  /// other error goes on as before. Remove once talker_flutter fixes it.
  void _passOnAllButTalkerNotice(FlutterErrorDetails details) {
    if (details.exceptionAsString().contains(_talkerHiddenInkNotice)) return;
    if (_isPassingOn) {
      FlutterError.presentError(details);
      return;
    }
    _isPassingOn = true;
    try {
      (_handlerBefore ?? FlutterError.presentError)(details);
    } finally {
      _isPassingOn = false;
    }
  }

  /// Builds Talker's screen again: on a new Talker, and on its first line.
  final ValueNotifier<int> _screenRevision = ValueNotifier(0);

  final GlobalKey<NavigatorState> _talkerNavigatorKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canGoBack = Navigator.maybeOf(context)?.canPop() ?? false;
    return Theme(
      // The settings tiles are not tappable: with no tile background (the
      // app's theme may give one) Flutter has nothing to report for them.
      data: theme.copyWith(
        // A selected filter chip is filled with primaryContainer and keeps
        // Talker's white text: the app's color (yellow, say) leaves the
        // text unreadable, the kit's gray keeps it readable.
        colorScheme: theme.colorScheme.copyWith(
          primaryContainer: DkColors.gray600,
        ),
        listTileTheme: theme.listTileTheme.copyWith(
          tileColor: Colors.transparent,
          selectedTileColor: Colors.transparent,
        ),
      ),
      // talker_flutter 5.4 and up build with the material_ui package, whose
      // widgets read their own texts, theme and snack bar host, not
      // Flutter's: an app on package:flutter/material.dart has none of
      // them. They are given here, in English as the rest of the panel.
      child: DebugEnglishTexts(
        moreTexts: const [
          DebugLoadedTexts<mui.MaterialLocalizations>(
            mui.MaterialLocalizations,
            mui.DefaultMaterialLocalizations(),
          ),
        ],
        child: mui.Theme(
          data: mui.ThemeData(
            colorScheme: const mui.ColorScheme.dark(
              primaryContainer: DkColors.gray600,
            ),
          ),
          child: Directionality(
            textDirection: TextDirection.ltr,
            // Talker opens its settings and actions sheets, and its monitor,
            // on the closest navigator: this one, so they get the texts and
            // theme above too. The system back closes them first.
            child: NavigatorPopHandler<Object?>(
              onPopWithResult: (_) =>
                  _talkerNavigatorKey.currentState?.maybePop(),
              child: Navigator(
                key: _talkerNavigatorKey,
                onGenerateRoute: (settings) => PageRouteBuilder<void>(
                  settings: settings,
                  pageBuilder: (_, _, _) => mui.ScaffoldMessenger(
                    child: ValueListenableBuilder(
                      valueListenable: _screenRevision,
                      builder: (context, _, _) => DebugLogsSearchField(
                        child: _talkerScreen(canGoBack: canGoBack),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _talkerScreen({required bool canGoBack}) => TalkerScreen(
    // A new screen for a new Talker (Talker's screen keeps the one it was
    // first built with), and once more on its first line, so the app bar
    // measures the filter chips ([_hadLines]).
    key: ValueKey((_maskedTalker, _hadLines)),
    talker: _maskedTalker,
    appBarTitle: 'Logs',
    // Talker's own navigator (above) has nothing to go back to: the back
    // button closes the Logs page on the app's navigator.
    appBarLeading: canGoBack
        ? BackButton(
            color: Colors.white,
            onPressed: () => Navigator.maybePop(context),
          )
        : null,
    // The line colors of `DevLoggerConfig.colors`, on Talker's dark screen.
    theme: TalkerScreenTheme(logColors: DevLogger.config.colors.logsToolColors),
  );
}
