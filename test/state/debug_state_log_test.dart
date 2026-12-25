import 'dart:developer';

import 'package:devscope/devscope.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DebugStateLog stateLog;

  setUp(() => stateLog = DebugStateLog());

  DebugStateEntry entryNamed(String label) =>
      stateLog.entries.singleWhere((entry) => entry.label == label);

  group('the state log records any state management', () {
    test('should record a value and count each change', () {
      // Arrange
      final cartBloc = Object();
      stateLog.recordValue(cartBloc, label: 'CartBloc', value: 'empty');

      // Act
      stateLog.recordValue(cartBloc, label: 'CartBloc', value: '2 items');

      // Assert
      final entry = entryNamed('CartBloc');
      expect(entry.latest!.summary, '2 items');
      expect(entry.updateCount, 2);
    });

    test('should mask a phone number in a value', () {
      // Arrange

      // Act
      stateLog.recordValue(
        Object(),
        label: 'profile',
        value: 'phone: +9647701234567',
      );

      // Assert
      expect(
        entryNamed('profile').latest!.summary,
        isNot(contains('+9647701234567')),
      );
    });

    test('should record loading and an error', () {
      // Arrange
      final profileKey = Object();
      stateLog.recordValue(
        profileKey,
        label: 'profile',
        status: DebugStateStatus.loading,
      );

      // Act
      stateLog.recordError(
        profileKey,
        label: 'profile',
        error: StateError('profile failed'),
      );

      // Assert
      final entry = entryNamed('profile');
      expect(entry.changes.first.status, DebugStateStatus.loading);
      expect(entry.status, DebugStateStatus.error);
      expect(entry.latest!.summary, contains('profile failed'));
    });

    test('should keep only the last values of a piece of state', () {
      // Arrange
      final counterKey = Object();

      // Act
      for (var count = 0; count < 10; count++) {
        stateLog.recordValue(counterKey, label: 'counter', value: count);
      }

      // Assert
      expect(
        entryNamed('counter').changes,
        hasLength(DebugStateLog.maxChanges),
      );
    });

    test('should mark a disposed piece and keep its last value', () {
      // Arrange
      final sessionKey = Object();
      stateLog.recordValue(sessionKey, label: 'session', value: 'signed in');

      // Act
      stateLog.recordDisposed(sessionKey);

      // Assert
      final entry = entryNamed('session');
      expect(entry.status, DebugStateStatus.disposed);
      expect(entry.latest!.summary, 'signed in');
    });
  });

  group('watch follows a ChangeNotifier or a ValueNotifier', () {
    test('should record the value now and after each change', () {
      // Arrange
      final counter = ValueNotifier<int>(1);
      addTearDown(counter.dispose);
      stateLog.watch(counter, label: 'counter', read: () => counter.value);

      // Act
      counter.value = 2;

      // Assert
      final entry = entryNamed('counter');
      expect(entry.latest!.summary, '2');
      expect(entry.updateCount, 2);
    });

    test('should stop following and mark it disposed when stopped', () {
      // Arrange
      final counter = ValueNotifier<int>(1);
      addTearDown(counter.dispose);
      final stopWatching = stateLog.watch(
        counter,
        label: 'counter',
        read: () => counter.value,
      );

      // Act
      stopWatching();
      counter.value = 5;

      // Assert
      final entry = entryNamed('counter');
      expect(entry.status, DebugStateStatus.disposed);
      expect(entry.latest!.summary, '1');
    });
  });

  group('the state log stays within its size', () {
    test('should drop the oldest entry when one more is followed', () {
      // Arrange
      var now = DateTime(2026, 12, 10);
      final log = DebugStateLog(
        clock: () => now = now.add(const Duration(seconds: 1)),
      );
      for (var index = 0; index < DebugStateLog.maxEntries; index++) {
        log.recordValue('key-$index', label: 'State $index', value: index);
      }

      // Act
      log.recordValue('key-new', label: 'New state', value: 'x');

      // Assert
      expect(log.entries, hasLength(DebugStateLog.maxEntries));
      expect(log.entries.map((entry) => entry.label), contains('New state'));
      expect(
        log.entries.map((entry) => entry.label),
        isNot(contains('State 0')),
      );
    });
  });

  group('the state log holds no source and masks long values cheaply', () {
    test('should keep a disposed source entry and its last value', () {
      // Arrange
      final cartBloc = Object();
      stateLog.recordValue(cartBloc, label: 'CartBloc', value: '2 items');

      // Act
      stateLog.recordDisposed(cartBloc);

      // Assert
      final entry = entryNamed('CartBloc');
      expect(entry.status, DebugStateStatus.disposed);
      expect(entry.latest!.summary, '2 items');
      expect(stateLog.hasEntryFor(cartBloc), isTrue);
      expect(stateLog.hasEntryFor(Object()), isFalse);
    });

    test('should let a disposed source be garbage collected', () async {
      // Arrange
      // The source is made and dropped in here, so only the log could
      // still hold it.
      WeakReference<Object> recordAndDispose() {
        final cartBloc = Object();
        stateLog
          ..recordValue(cartBloc, label: 'CartBloc', value: '2 items')
          ..recordDisposed(cartBloc);
        return WeakReference(cartBloc);
      }

      final source = recordAndDispose();

      // Act
      await _collectGarbage();

      // Assert
      expect(source.target, isNull);
      expect(entryNamed('CartBloc').status, DebugStateStatus.disposed);
    });

    test('should keep two equal sources apart', () {
      // Arrange
      final first = _AlwaysEqual();
      final second = _AlwaysEqual();

      // Act
      stateLog
        ..recordValue(first, label: 'first', value: 1)
        ..recordValue(second, label: 'second', value: 2);

      // Assert
      expect(stateLog.entries, hasLength(2));
    });

    test('should cut a long value short and mask it', () {
      // Arrange
      final value = 'Cart(pin: 4821, items: [${'item, ' * 20000}])';

      // Act
      stateLog.recordValue(Object(), label: 'cart', value: value);

      // Assert
      final summary = entryNamed('cart').latest!.summary;
      expect(summary.length, DebugStateLog.maxSummaryLength);
      expect(summary, startsWith('Cart(pin: (redacted), items: [item, '));
      expect(summary, isNot(contains('4821')));
    });

    test('should drop the word a long value is cut in before masking', () {
      // Arrange
      final text = '${'a ' * 3999}4111111111111111';

      // Act
      final summary = DebugStateLog.summarize(text);

      // Assert
      expect(summary, isNot(contains('4111')));
    });

    test('should keep the start of a value that is one long word', () {
      // Arrange
      final text = 'a' * (DebugStateLog.maxSummaryLength * 5);

      // Act
      final summary = DebugStateLog.summarize(text);

      // Assert
      expect(summary, startsWith('aaaa'));
      expect(summary.length, DebugStateLog.maxSummaryLength);
    });

    test('should not cut a character made of two code units in half', () {
      // Arrange
      const emoji = '\u{1F600}';
      final text = '${'a' * (DebugStateLog.maxSummaryLength - 2)}$emoji tail';

      // Act
      final summary = DebugStateLog.summarize(text);

      // Assert
      expect(summary, '${'a' * (DebugStateLog.maxSummaryLength - 2)}…');
    });
  });
}

/// Allocates until the VM has run two full garbage collections, so anything
/// only weakly held is gone (as `forceGC` in package:leak_tracker does).
Future<void> _collectGarbage() async {
  final barrier = reachabilityBarrier;
  final garbage = <List<Object>>[];
  final deadline = DateTime.now().add(const Duration(seconds: 20));
  while (reachabilityBarrier < barrier + 2) {
    if (DateTime.now().isAfter(deadline)) {
      fail('No full garbage collection within 20 seconds');
    }
    await Future<void>.delayed(Duration.zero);
    garbage.add(List<Object>.generate(30000, (_) => Object()));
    if (garbage.length > 100) garbage.removeAt(0);
  }
}

/// A source that equals every other, like an `Equatable` state holder.
class _AlwaysEqual {
  @override
  bool operator ==(Object other) => other is _AlwaysEqual;

  @override
  int get hashCode => 0;
}
