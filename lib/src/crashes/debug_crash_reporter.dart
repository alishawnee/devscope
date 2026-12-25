import 'dart:ui';

import 'package:devscope/src/crashes/debug_crash.dart';
import 'package:devscope/src/crashes/debug_crash_store.dart';
import 'package:devscope/src/navigation/debug_current_route.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/shared/debug_text_cut.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:flutter/foundation.dart';

/// Records every uncaught error of the app as a [DebugCrash]: Flutter's
/// (`FlutterError.onError`) and async ones nothing awaited
/// (`PlatformDispatcher.onError`), with the screen and the last steps of
/// the timeline, masked.
///
/// It wraps the handlers the app set before [install]: they still run
/// after it, so the app's own logging keeps working. Native crashes (in
/// Kotlin or Swift code) end the process before Dart runs, so they are not
/// recorded; a production crash service covers those.
class DebugCrashReporter {
  DebugCrashReporter({
    DebugCrashStore? store,
    DebugTimeline? timeline,
    this._clock = DateTime.now,
    String? Function()? readRouteLocation,
  }) : _store = store ?? DebugCrashStore.instance,
       _timeline = timeline ?? DebugTimeline.instance,
       _readRouteLocation = readRouteLocation ?? _currentRouteLocation;

  /// The app's route now (its router), else the last one the kit saw; a
  /// router that throws (not mounted yet) gives the last one too.
  static String? _currentRouteLocation() => DebugCurrentRoute.read();

  static final DebugCrashReporter instance = DebugCrashReporter();

  /// The stack lines kept per crash.
  static const int maxStackLines = 40;

  /// The characters kept of a crash's message, once masked: an error that
  /// prints a whole answer must not fill the crash file.
  static const int maxMessageChars = 8 * 1024;

  /// The timeline steps kept per crash.
  static const int maxTimelineSteps = 30;

  final DebugCrashStore _store;
  final DebugTimeline _timeline;
  final DateTime Function() _clock;
  final String? Function() _readRouteLocation;

  FlutterExceptionHandler? _previousFlutterHandler;
  ErrorCallback? _previousPlatformHandler;
  bool _isInstalled = false;
  int _nextId = 0;

  bool get isInstalled => _isInstalled;

  void install() {
    if (_isInstalled) return;
    _isInstalled = true;
    _previousFlutterHandler = FlutterError.onError;
    FlutterError.onError = handleFlutterError;
    final dispatcher = PlatformDispatcher.instance;
    _previousPlatformHandler = dispatcher.onError;
    dispatcher.onError = handlePlatformError;
  }

  /// Puts the app's own handlers back, each only where the reporter's is
  /// still set: a handler the app set since (Crashlytics after an async
  /// Firebase init) is kept.
  void uninstall() {
    if (!_isInstalled) return;
    _isInstalled = false;
    if (FlutterError.onError == handleFlutterError) {
      FlutterError.onError = _previousFlutterHandler;
    }
    final dispatcher = PlatformDispatcher.instance;
    if (dispatcher.onError == handlePlatformError) {
      dispatcher.onError = _previousPlatformHandler;
    }
    _previousFlutterHandler = null;
    _previousPlatformHandler = null;
  }

  @visibleForTesting
  void handleFlutterError(FlutterErrorDetails details) {
    record(DebugCrashSource.flutter, details.exception, details.stack);
    final previous = _previousFlutterHandler;
    if (previous != null) {
      previous(details);
    } else {
      FlutterError.presentError(details);
    }
  }

  @visibleForTesting
  bool handlePlatformError(Object error, StackTrace stackTrace) {
    record(DebugCrashSource.platform, error, stackTrace);
    // Unhandled stays unhandled, as without the kit, unless the app's own
    // handler says otherwise.
    return _previousPlatformHandler?.call(error, stackTrace) ?? false;
  }

  /// Records one crash; never throws (it runs inside the error handlers).
  void record(DebugCrashSource source, Object error, StackTrace? stackTrace) {
    try {
      const redactor = SensitiveDataRedactor.standard;
      final stackLines = '${stackTrace ?? ''}'
          .split('\n')
          .where((line) => line.trim().isNotEmpty)
          .take(maxStackLines);
      final steps = _timeline.events;
      final keptSteps = steps.length > maxTimelineSteps
          ? steps.sublist(steps.length - maxTimelineSteps)
          : steps;
      final now = _clock();
      _store.add(
        DebugCrash(
          id: '${now.microsecondsSinceEpoch}-${_nextId++}',
          at: now,
          source: source,
          errorType: '${error.runtimeType}',
          message: _cutMessage(redactor.truncateAndMask('$error')),
          stackTrace: redactor.truncateAndMask(stackLines.join('\n')),
          routeLocation: redactor.redactText(_routeLocationOrUnknown()),
          timelineLines: [for (final step in keptSteps) step.toLine()],
        ),
      );
    } catch (error, stackTrace) {
      // Recording must never turn one error into two: reported, never
      // thrown.
      final message = SensitiveDataRedactor.standard.redactText('$error');
      debugPrint('Debug crashes: a crash could not be recorded: $message');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  static String _cutMessage(String message) {
    if (message.length <= maxMessageChars) return message;
    final end = debugSafeCutEnd(message, maxMessageChars);
    return '${message.substring(0, end)}…';
  }

  /// The route for a crash: reading it must never lose the crash itself.
  String _routeLocationOrUnknown() {
    try {
      return _readRouteLocation() ?? 'unknown';
    } catch (error) {
      // The app's route callback broke: the crash keeps the last known
      // route. Printed, not logged: this runs while an error is handled.
      final message = SensitiveDataRedactor.standard.redactText('$error');
      debugPrint('Debug crashes: reading the route failed: $message');
      return DebugCurrentRoute.location ?? 'unknown';
    }
  }
}
