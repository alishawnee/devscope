import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/state/debug_state_log.dart';
import 'package:devscope/src/state/debug_state_watch.dart';
import 'package:flutter/widgets.dart';

/// Follows a screen that keeps its state with `setState` in the State tool:
/// recorded once it has started (after its own `initState`, so
/// [debugStateValue] may read fields set there), after each `setState`, and
/// disposed with it. A [debugStateValue] that throws is shown as an error,
/// never thrown into the screen.
///
/// ```dart
/// class _CheckoutScreenState extends State<CheckoutScreen>
///     with DebugStateTracking {
///   int itemCount = 0;
///
///   @override
///   Object? get debugStateValue => 'items: $itemCount';
/// }
/// ```
///
/// Does nothing when the kit is off or the State tool is hidden (`state` in
/// `DevScopeConfig.hiddenModuleIds`).
mixin DebugStateTracking<T extends StatefulWidget> on State<T> {
  /// What the State tool shows; the screen's type alone when null.
  Object? get debugStateValue => null;

  /// The name in the State tool; the widget's type (`CheckoutScreen`) by
  /// default.
  String get debugStateLabel => debugStateTypeName(widget);

  bool _hasRecordedStart = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasRecordedStart) return;
    _hasRecordedStart = true;
    _recordState();
  }

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _recordState();
  }

  @override
  void dispose() {
    if (DebugKit.isEnabled && DebugStateLog.isRecording) {
      DebugStateLog.instance.recordDisposed(this);
    }
    super.dispose();
  }

  void _recordState() {
    if (!DebugKit.isEnabled || !DebugStateLog.isRecording) return;
    final label = debugStateLabel;
    try {
      DebugStateLog.instance.recordValue(
        this,
        label: label,
        value: debugStateValue ?? label,
      );
    } catch (error, stackTrace) {
      DebugStateLog.instance.recordError(
        this,
        label: label,
        error: error,
        stackTrace: stackTrace,
      );
    }
  }
}
