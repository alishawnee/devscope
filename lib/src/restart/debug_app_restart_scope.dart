import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/restart/debug_app_restart.dart';
import 'package:devscope/src/shared/debug_screen_capture.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Wraps the app (with its state container, such as a `ProviderScope`) so
/// the debug panel can restart it in place ([DebugAppRestart]), and marks
/// what the bug report screenshots. When the kit is off it only builds the
/// app: no restart, no boundary.
///
/// A restart takes two frames: the first drops the old app, so its
/// navigator (which owns the router's global key) is gone, and the second
/// builds a new one from [builder]. Then [DebugAppRestart.restarted]
/// notifies, and the bug button attaches itself to the new navigator.
class DebugAppRestartScope extends StatefulWidget {
  const DebugAppRestartScope({
    super.key,
    required this.builder,
    this.restart,
    this.onRestarted,
  });

  /// Builds the app, its state container included, each time it starts.
  final Widget Function() builder;

  /// [DebugAppRestart.instance] when null.
  final DebugAppRestart? restart;

  /// Called after each restart, besides [DebugAppRestart.restarted].
  final VoidCallback? onRestarted;

  @override
  State<DebugAppRestartScope> createState() => _DebugAppRestartScopeState();
}

class _DebugAppRestartScopeState extends State<DebugAppRestartScope> {
  DebugAppRestart get restartSignal =>
      widget.restart ?? DebugAppRestart.instance;

  int appGeneration = 0;
  bool isRestarting = false;

  @override
  void initState() {
    super.initState();
    if (DebugKit.isEnabled) restartSignal.addListener(restartApp);
  }

  @override
  void didUpdateWidget(DebugAppRestartScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldSignal = oldWidget.restart ?? DebugAppRestart.instance;
    if (DebugKit.isEnabled && !identical(oldSignal, restartSignal)) {
      oldSignal.removeListener(restartApp);
      restartSignal.addListener(restartApp);
    }
  }

  @override
  void dispose() {
    restartSignal.removeListener(restartApp);
    super.dispose();
  }

  void restartApp() {
    if (isRestarting) return;
    setState(() => isRestarting = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        isRestarting = false;
        appGeneration++;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        restartSignal.markRestarted();
        widget.onRestarted?.call();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!DebugKit.isEnabled) return widget.builder();
    if (isRestarting) {
      return const Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox.expand(),
      );
    }
    return DebugAppScreenshotBoundary(
      child: KeyedSubtree(
        key: ValueKey<int>(appGeneration),
        child: widget.builder(),
      ),
    );
  }
}
