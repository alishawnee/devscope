import 'dart:async';

import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/state/debug_state_log.dart';
import 'package:flutter/foundation.dart';
// Prefixed: Flutter's foundation exports `internal` only in recent
// versions, and the floor is 3.44.
import 'package:meta/meta.dart' as meta;

/// Which status a state value stands for.
typedef DebugStateStatusReader = DebugStateStatus Function(Object? value);

/// One call to follow any piece of app state in the State tool, whatever
/// the state management, without the kit depending on it:
///
/// ```dart
/// final stopWatching = DebugStateLog.instance.watch(cartCubit);
/// ```
///
/// | Source | What is recorded |
/// |---|---|
/// | Bloc or Cubit | each state, the stream's errors, closed when it closes |
/// | GetX `Rx` value (`count.obs`) | each value |
/// | GetX `GetxController`, Provider `ChangeNotifier` | the source, or [read], after each `update()` / `notifyListeners()` |
/// | `ValueNotifier` | each value |
/// | a broadcast `Stream` | each event, its errors, done |
///
/// A screen on `setState` mixes in `DebugStateTracking` instead. Riverpod
/// apps add a short `ProviderObserver` (see the README).
extension DebugStateWatch on DebugStateLog {
  /// Follows [source] (see the table above) and returns the function that
  /// stops following it, which marks it disposed. Does nothing when the kit
  /// is off or the State tool is hidden (`state` in
  /// `DevScopeConfig.hiddenModuleIds`) when it is called.
  ///
  /// Throws an [ArgumentError] for a single-subscription stream (following
  /// it would take it from the app) and for a source that is not a
  /// `Listenable`, a `Stream` or an object with a `stream`.
  ///
  /// [label] defaults to the source's type (`CartCubit`). [read] gives the
  /// value to show, for a controller whose own `toString` says little.
  /// [statusOf] tells loading and error states apart; by default a type
  /// whose name ends in `Loading` or `InProgress` is loading, one ending in
  /// `Failure`, `Failed` or `Error` an error ([debugStateStatusOf]).
  VoidCallback watch(
    Object source, {
    String? label,
    Object? Function()? read,
    DebugStateStatusReader? statusOf,
  }) {
    if (!DebugKit.isEnabled || !DebugStateLog.isRecording) {
      return _stopNothing;
    }
    // A single-subscription stream has one listener: taking it would make
    // the app's own `listen` throw.
    final stream = _streamOf(source);
    final isSingleSubscription = stream != null && !stream.isBroadcast;
    // Only for the streams known to have one listener: a GetX `Rx` says its
    // `stream` is not a broadcast one, though it takes many.
    if (isSingleSubscription &&
        (source is Stream || source is StreamController)) {
      throw ArgumentError.value(
        source,
        'source',
        'is (or has) a single-subscription stream; watch a broadcast one '
            '(`stream.asBroadcastStream()`, listened to by the app too)',
      );
    }
    final name = label ?? debugStateTypeName(source);
    final statusReader = statusOf ?? debugStateStatusOf;

    void recordState(Object? value) {
      final status = statusReader(value);
      if (status == DebugStateStatus.error) {
        recordError(source, label: name, error: value ?? 'error');
        return;
      }
      recordValue(source, label: name, value: value, status: status);
    }

    // A failing `read` (or `statusOf`) is shown as an error, never thrown
    // into the app's own code that changed the state.
    void recordReading(Object? Function() readValue) {
      try {
        recordState(readValue());
      } catch (error, stackTrace) {
        recordError(source, label: name, error: error, stackTrace: stackTrace);
      }
    }

    // A `Listenable` is followed as one, not through such a stream.
    if (stream != null && !(isSingleSubscription && source is Listenable)) {
      if (source is! Stream) {
        recordReading(read ?? () => _currentValueOf(source));
      }
      final subscription = stream.listen(
        (event) => recordReading(read ?? () => event),
        onError: (Object error, StackTrace stackTrace) => recordError(
          source,
          label: name,
          error: error,
          stackTrace: stackTrace,
        ),
        onDone: () => recordDisposed(source),
      );
      return () {
        unawaited(subscription.cancel());
        recordDisposed(source);
      };
    }

    if (source is Listenable) {
      Object? currentValue() => read != null
          ? read()
          : source is ValueListenable
          ? source.value
          : source;
      void recordCurrent() => recordReading(currentValue);
      recordCurrent();
      source.addListener(recordCurrent);
      return () {
        source.removeListener(recordCurrent);
        recordDisposed(source);
      };
    }

    throw ArgumentError.value(
      source,
      'source',
      'is not a Listenable, a Stream or an object with a `stream` '
          '(a Bloc, a Cubit, a GetX Rx value)',
    );
  }
}

void _stopNothing() {}

/// The stream of [source]: itself, or its `stream` (a Bloc, a Cubit, a GetX
/// `Rx` value), read without depending on their packages.
Stream<Object?>? _streamOf(Object source) {
  if (source is Stream) return source;
  try {
    final Object? stream = (source as dynamic).stream;
    return stream is Stream ? stream : null;
  } on NoSuchMethodError {
    return null;
  } catch (error, stackTrace) {
    // A `stream` getter that throws must not escape into the app.
    _reportFailedRead(source, 'stream', error, stackTrace);
    return null;
  }
}

/// The value [source] holds now: a Bloc's or Cubit's `state`, else a GetX
/// `Rx` value's `value`.
Object? _currentValueOf(Object source) {
  for (final (name, readValue) in <(String, Object? Function(dynamic))>[
    ('state', (holder) => holder.state),
    ('value', (holder) => holder.value),
  ]) {
    try {
      return readValue(source);
    } on NoSuchMethodError {
      continue;
    } catch (error, stackTrace) {
      // A getter that throws (a `StateError` before the first value) must
      // not escape into the app.
      _reportFailedRead(source, name, error, stackTrace);
      return null;
    }
  }
  return null;
}

/// The source types whose getters already failed, logged once each.
final Set<String> _typesWithFailedRead = {};

void _reportFailedRead(
  Object source,
  String getter,
  Object error,
  StackTrace stackTrace,
) {
  final typeName = debugStateTypeName(source);
  if (!_typesWithFailedRead.add(typeName)) return;
  DebugKitRuntime.talker.warning(
    'Debug state: reading `$getter` of $typeName failed',
    SensitiveDataRedactor.standard.redactText('$error'),
    stackTrace,
  );
}

/// The status of a state value by the usual naming: a type ending in
/// `Loading` or `InProgress` is loading, one ending in `Failure`, `Failed`
/// or `Error` an error, anything else data.
DebugStateStatus debugStateStatusOf(Object? value) {
  if (value == null) return DebugStateStatus.data;
  final typeName = debugStateTypeName(value);
  if (typeName.endsWith('Loading') || typeName.endsWith('InProgress')) {
    return DebugStateStatus.loading;
  }
  if (typeName.endsWith('Failure') ||
      typeName.endsWith('Failed') ||
      typeName.endsWith('Error')) {
    return DebugStateStatus.error;
  }
  return DebugStateStatus.data;
}

/// An object's type name without its type arguments (`ListCubit<Item>` is
/// `ListCubit`), never its fields.
@meta.internal
String debugStateTypeName(Object object) {
  final typeName = '${object.runtimeType}';
  final genericStart = typeName.indexOf('<');
  return genericStart == -1 ? typeName : typeName.substring(0, genericStart);
}
