import 'dart:convert';
import 'dart:io';

import 'package:devscope/src/crashes/debug_crash.dart';
import 'package:devscope/src/crashes/debug_crash_details_screen.dart';
import 'package:devscope/src/crashes/debug_crash_reporter.dart';
import 'package:devscope/src/crashes/debug_crash_store.dart';
import 'package:devscope/src/crashes/debug_crashes_screen.dart';
import 'package:devscope/src/platform/debug_platform.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:devscope/src/timeline/debug_timeline_event.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

DebugTextFile fileIn(Directory directory) => DebugTextFile(
  DebugCrashStore.fileName,
  directoryPath: () async => directory.path,
);

void main() {
  late Directory directory;
  late DebugCrashStore store;
  late DebugTimeline timeline;
  late DateTime now;
  late DebugCrashReporter reporter;

  /// A store on [directory] whose clock is the test's [now], so the saved
  /// crashes never pass the store's maximum age while the test runs.
  DebugCrashStore storeIn(Directory directory) =>
      DebugCrashStore(file: fileIn(directory), clock: () => now);

  setUp(() {
    directory = Directory.systemTemp.createTempSync('devscope_crashes');
    store = storeIn(directory);
    timeline = DebugTimeline()
      ..record(DebugTimelineEventKind.screen, 'Open /transfer')
      ..record(DebugTimelineEventKind.tap, 'Tap: Send');
    now = DateTime(2026, 12, 9, 10);
    reporter = DebugCrashReporter(
      store: store,
      timeline: timeline,
      clock: () => now,
      readRouteLocation: () => '/transfer?phone=+9647701234567',
    );
  });

  tearDown(() => directory.deleteSync(recursive: true));

  group('record keeps an uncaught error with what led to it', () {
    test('should keep the error, screen and steps, masked', () {
      // Arrange
      final error = StateError('balance +9647701234567 missing');

      // Act
      reporter.record(DebugCrashSource.platform, error, StackTrace.current);

      // Assert
      final crash = store.crashes.single;
      expect(crash.errorType, 'StateError');
      expect(crash.message, isNot(contains('+9647701234567')));
      expect(crash.routeLocation, isNot(contains('+9647701234567')));
      expect(crash.timelineLines.last, contains('Tap: Send'));
      expect(crash.stackTrace, isNotEmpty);
    });

    test('should cut a very long message', () {
      // Act
      reporter.record(
        DebugCrashSource.platform,
        StateError('word ' * 10000),
        StackTrace.current,
      );

      // Assert
      final message = store.crashes.single.message;
      expect(message.length, DebugCrashReporter.maxMessageChars + 1);
      expect(message, endsWith('…'));
    });

    test('should count the same error right after as one crash', () {
      // Arrange
      final stackTrace = StackTrace.current;
      reporter.record(DebugCrashSource.flutter, StateError('x'), stackTrace);

      // Act
      now = now.add(const Duration(seconds: 1));
      reporter.record(DebugCrashSource.flutter, StateError('x'), stackTrace);

      // Assert
      expect(store.crashes.single.occurrences, 2);
    });

    test('should keep the same error later as a new crash', () {
      // Arrange
      final stackTrace = StackTrace.current;
      reporter.record(DebugCrashSource.flutter, StateError('x'), stackTrace);

      // Act
      now = now.add(const Duration(minutes: 1));
      reporter.record(DebugCrashSource.flutter, StateError('x'), stackTrace);

      // Assert
      expect(store.crashes, hasLength(2));
      expect(store.unseenCount, 2);
    });
  });

  group('the store keeps crashes across a restart', () {
    test('should read the crashes of the previous run', () async {
      // Arrange
      reporter.record(DebugCrashSource.platform, StateError('x'), null);
      await store.flush();

      // Act
      final nextRunStore = storeIn(directory);
      await nextRunStore.load();

      // Assert
      final crash = nextRunStore.crashes.single;
      expect(crash.errorType, 'StateError');
      expect(crash.isFromPreviousRun, isTrue);
      expect(nextRunStore.unseenCount, 1);
    });

    test('should delete the file when the crashes are cleared', () async {
      // Arrange
      reporter.record(DebugCrashSource.platform, StateError('x'), null);
      await store.flush();

      // Act
      await store.clear();

      // Assert
      expect(
        File('${directory.path}/${DebugCrashStore.fileName}').existsSync(),
        isFalse,
      );
    });

    test('should start over when the file is damaged', () async {
      // Arrange
      File(
        '${directory.path}/${DebugCrashStore.fileName}',
      ).writeAsStringSync('{not json');

      // Act
      await store.load();

      // Assert
      expect(store.crashes, isEmpty);
    });

    test('should keep only the newest crashes', () {
      // Arrange
      final smallStore = DebugCrashStore(capacity: 2, file: fileIn(directory));
      final smallReporter = DebugCrashReporter(
        store: smallStore,
        timeline: timeline,
        clock: () => now,
      );

      // Act
      for (final message in ['first', 'second', 'third']) {
        now = now.add(const Duration(minutes: 1));
        smallReporter.record(
          DebugCrashSource.platform,
          ArgumentError(message),
          null,
        );
      }

      // Assert
      expect(smallStore.crashes.map((crash) => crash.message), [
        contains('third'),
        contains('second'),
      ]);
    });
  });

  group('install wraps the app error handlers', () {
    test('should record a Flutter error and still call the app handler', () {
      // Arrange
      final appHandledErrors = <FlutterErrorDetails>[];
      final originalHandler = FlutterError.onError;
      FlutterError.onError = appHandledErrors.add;
      addTearDown(() => FlutterError.onError = originalHandler);
      reporter.install();
      addTearDown(reporter.uninstall);

      // Act
      FlutterError.onError!(
        FlutterErrorDetails(exception: StateError('layout')),
      );

      // Assert
      expect(store.crashes.single.source, DebugCrashSource.flutter);
      expect(appHandledErrors, hasLength(1));
    });

    test('should put the app handler back when uninstalled', () {
      // Arrange
      void appHandler(FlutterErrorDetails details) {}
      final originalHandler = FlutterError.onError;
      FlutterError.onError = appHandler;
      addTearDown(() => FlutterError.onError = originalHandler);
      reporter.install();

      // Act
      reporter.uninstall();

      // Assert
      expect(FlutterError.onError, appHandler);
    });

    test('should leave an async error unhandled, as without the kit', () {
      // Arrange

      // Act
      final isHandled = reporter.handlePlatformError(
        StateError('async'),
        StackTrace.current,
      );

      // Assert
      expect(isHandled, isFalse);
      expect(store.crashes.single.source, DebugCrashSource.platform);
    });
  });

  group('the crash screens show and share a crash', () {
    testWidgets('should list a crash and mark the crashes seen', (
      tester,
    ) async {
      // Arrange
      reporter.record(DebugCrashSource.platform, StateError('x'), null);

      // Act
      await tester.pumpWidget(
        MaterialApp(home: DebugCrashesScreen(store: store)),
      );
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('StateError'), findsOneWidget);
      expect(store.unseenCount, 0);
    });

    testWidgets('should share the crash from its details', (tester) async {
      // Arrange
      reporter.record(DebugCrashSource.platform, StateError('x'), null);
      final sharedCrashes = <DebugCrash>[];
      await tester.pumpWidget(
        MaterialApp(
          home: DebugCrashDetailsScreen(
            crash: store.crashes.single,
            share: (crash) async => sharedCrashes.add(crash),
          ),
        ),
      );

      // Act
      await tester.tap(find.byTooltip('Share the crash'));
      await tester.pumpAndSettle();

      // Assert
      expect(sharedCrashes.single.errorType, 'StateError');
      expect(find.text('Steps before the crash'), findsOneWidget);
    });
  });

  group('load keeps a crash recorded while it reads', () {
    test(
      'should merge the earlier runs with a crash recorded meanwhile',
      () async {
        // Arrange
        reporter.record(
          DebugCrashSource.platform,
          StateError('earlier run'),
          null,
        );
        await store.flush();
        final nextRunStore = storeIn(directory);
        final nextReporter = DebugCrashReporter(
          store: nextRunStore,
          timeline: timeline,
          clock: () => now.add(const Duration(minutes: 1)),
        );

        // Act
        final loading = nextRunStore.load();
        nextReporter.record(
          DebugCrashSource.platform,
          StateError('first frame'),
          null,
        );
        await loading;
        await nextRunStore.flush();

        // Assert
        expect(nextRunStore.crashes.map((crash) => crash.message), [
          contains('first frame'),
          contains('earlier run'),
        ]);
        final thirdRunStore = storeIn(directory);
        await thirdRunStore.load();
        expect(thirdRunStore.crashes, hasLength(2));
      },
    );

    test('should keep a crash of this run when the file is damaged', () async {
      // Arrange
      File(
        '${directory.path}/${DebugCrashStore.fileName}',
      ).writeAsStringSync('{not json');

      // Act
      final loading = store.load();
      reporter.record(
        DebugCrashSource.platform,
        StateError('first frame'),
        null,
      );
      await loading;
      await store.flush();

      // Assert
      expect(store.crashes, hasLength(1));
      final nextRunStore = storeIn(directory);
      await nextRunStore.load();
      expect(nextRunStore.crashes, hasLength(1));
    });
  });

  group('the crash store keeps distinct crashes and earlier runs', () {
    test('should keep an error repeating every second as one entry', () {
      // Arrange
      reporter.record(DebugCrashSource.platform, StateError('other'), null);
      now = now.add(const Duration(seconds: 10));

      // Act
      for (var second = 0; second < 30; second++) {
        now = now.add(const Duration(seconds: 1));
        reporter.record(DebugCrashSource.flutter, StateError('overflow'), null);
      }

      // Assert
      expect(store.crashes, hasLength(2));
      expect(store.crashes.first.occurrences, 30);
    });

    test('should leave the file alone when it cannot be read', () async {
      // Arrange
      reporter.record(DebugCrashSource.platform, StateError('earlier'), null);
      await store.flush();
      final unreadableStore = DebugCrashStore(file: _UnreadableFile(directory));

      // Act
      await unreadableStore.load();
      await unreadableStore.flush();

      // Assert
      final nextRunStore = storeIn(directory);
      await nextRunStore.load();
      expect(nextRunStore.crashes, hasLength(1));
    });
  });

  group('the crash store survives restarts and failing routes', () {
    test('should keep a crash when reading the route throws', () {
      // Arrange
      final throwingReporter = DebugCrashReporter(
        store: store,
        timeline: timeline,
        clock: () => now,
        readRouteLocation: () => throw StateError('router not mounted'),
      );

      // Act
      throwingReporter.record(DebugCrashSource.flutter, StateError('x'), null);

      // Assert
      expect(store.crashes, hasLength(1));
    });

    test('should not count seen crashes as new after a restart', () async {
      // Arrange
      reporter.record(DebugCrashSource.platform, StateError('seen'), null);
      store.markSeen();
      await store.flush();

      // Act
      final nextRunStore = storeIn(directory);
      await nextRunStore.load();

      // Assert
      expect(nextRunStore.crashes, hasLength(1));
      expect(nextRunStore.unseenCount, 0);
    });

    test('should read a crash file written as a plain list', () async {
      // Arrange
      final crash = DebugCrash(
        id: 'old-1',
        at: DateTime.utc(2026, 12, 8),
        source: DebugCrashSource.platform,
        errorType: 'StateError',
        message: 'old',
        stackTrace: '',
        routeLocation: '/home',
        timelineLines: const [],
      );
      File(
        '${directory.path}/${DebugCrashStore.fileName}',
      ).writeAsStringSync(jsonEncode([crash.toJson()]));

      // Act
      await store.load();

      // Assert
      expect(store.crashes.single.id, 'old-1');
      expect(store.unseenCount, 1);
    });
  });

  group('the crash store and reporter respect what came before', () {
    test('should not overwrite a file it could not read', () async {
      // Arrange
      reporter.record(DebugCrashSource.platform, StateError('earlier'), null);
      await store.flush();
      final unreadableStore = DebugCrashStore(file: _UnreadableFile(directory));
      await unreadableStore.load();

      // Act
      DebugCrashReporter(
        store: unreadableStore,
        timeline: timeline,
        clock: () => now.add(const Duration(minutes: 1)),
      ).record(DebugCrashSource.platform, StateError('this run'), null);
      await unreadableStore.flush();

      // Assert
      final nextRunStore = storeIn(directory);
      await nextRunStore.load();
      expect(nextRunStore.crashes.single.message, contains('earlier'));
    });

    test('should print a recording failure masked', () {
      // Arrange
      final printed = <String?>[];
      final debugPrintBefore = debugPrint;
      debugPrint = (message, {wrapWidth}) => printed.add(message);
      addTearDown(() => debugPrint = debugPrintBefore);
      final failingReporter = DebugCrashReporter(
        store: _FailingStore(),
        timeline: timeline,
      );

      // Act
      failingReporter.record(DebugCrashSource.flutter, StateError('x'), null);

      // Assert
      final output = printed.join('\n');
      expect(output, contains('could not be recorded'));
      expect(output, contains('pin=(redacted)'));
      expect(output, isNot(contains('4321')));
    });

    test('should keep a handler the app set after install', () {
      // Arrange
      final previousHandler = FlutterError.onError;
      addTearDown(() => FlutterError.onError = previousHandler);
      final installedReporter = DebugCrashReporter(
        store: store,
        timeline: timeline,
      )..install();
      void appHandler(FlutterErrorDetails details) {}
      FlutterError.onError = appHandler;

      // Act
      installedReporter.uninstall();

      // Assert
      expect(FlutterError.onError, appHandler);
    });
  });
}

/// A store that fails to keep a crash, with a secret in its error.
class _FailingStore extends DebugCrashStore {
  @override
  void add(DebugCrash crash) => throw StateError('disk full, pin=4321');
}

/// A crash file whose read fails, as a plugin that is not ready yet does.
class _UnreadableFile extends DebugTextFile {
  _UnreadableFile(Directory directory)
    : super(
        DebugCrashStore.fileName,
        directoryPath: () async => directory.path,
      );

  @override
  Future<String?> read() async => throw const FileSystemException('busy');
}
