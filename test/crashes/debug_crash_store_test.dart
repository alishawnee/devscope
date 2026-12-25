import 'dart:convert';
import 'dart:io';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/crashes/debug_crash.dart';
import 'package:devscope/src/crashes/debug_crash_store.dart';
import 'package:devscope/src/crashes/debug_crashes_startup.dart';
import 'package:devscope/src/platform/debug_platform.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

DebugCrash _crashAt(String id, DateTime at, {String type = 'StateError'}) =>
    DebugCrash(
      id: id,
      at: at,
      source: DebugCrashSource.platform,
      errorType: type,
      message: id,
      stackTrace: '',
      routeLocation: '/home',
      timelineLines: const [],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory directory;
  late File crashFile;
  final now = DateTime.utc(2026, 12, 14, 10);

  DebugCrashStore storeIn(Directory directory) => DebugCrashStore(
    file: DebugTextFile(
      DebugCrashStore.fileName,
      directoryPath: () async => directory.path,
    ),
    clock: () => now,
  );

  void saveCrashes(List<DebugCrash> crashes) {
    final json = {
      'crashes': [for (final crash in crashes) crash.toJson()],
    };
    crashFile.writeAsStringSync(jsonEncode(json));
  }

  setUp(() {
    directory = Directory.systemTemp.createTempSync('devscope_store');
    crashFile = File('${directory.path}/${DebugCrashStore.fileName}');
  });

  tearDown(() => directory.deleteSync(recursive: true));

  group('the crash store drops crashes past their age', () {
    test('should drop a crash older than seven days on load', () async {
      // Arrange
      saveCrashes([
        _crashAt('recent', now.subtract(const Duration(days: 1))),
        _crashAt('old', now.subtract(const Duration(days: 8))),
      ]);
      final store = storeIn(directory);

      // Act
      await store.load();
      await store.flush();

      // Assert
      expect(store.crashes.map((crash) => crash.id), ['recent']);
      expect(crashFile.readAsStringSync(), isNot(contains('"old"')));
    });

    test('should delete the file when every saved crash is too old', () async {
      // Arrange
      saveCrashes([_crashAt('old', now.subtract(const Duration(days: 30)))]);
      final store = storeIn(directory);

      // Act
      await store.load();
      await store.flush();

      // Assert
      expect(store.crashes, isEmpty);
      expect(crashFile.existsSync(), isFalse);
    });

    test('should keep the age given to the store', () async {
      // Arrange
      saveCrashes([_crashAt('day-old', now.subtract(const Duration(days: 1)))]);
      final store = DebugCrashStore(
        maxAge: const Duration(hours: 12),
        file: DebugTextFile(
          DebugCrashStore.fileName,
          directoryPath: () async => directory.path,
        ),
        clock: () => now,
      );

      // Act
      await store.load();

      // Assert
      expect(store.crashes, isEmpty);
    });
  });

  group('the crash store counts repeats', () {
    test('should keep the other crashes when two errors take turns', () async {
      // Arrange
      final store = storeIn(directory)
        ..add(_crashAt('first', now, type: 'FormatException'));

      // Act
      for (var frame = 1; frame <= 60; frame++) {
        final at = now.add(Duration(milliseconds: 16 * frame));
        store.add(
          _crashAt(
            '$frame',
            at,
            type: frame.isOdd ? 'TypeError' : 'StateError',
          ),
        );
      }
      await store.flush();

      // Assert
      expect(
        store.crashes.map((crash) => (crash.errorType, crash.occurrences)),
        [('StateError', 30), ('TypeError', 30), ('FormatException', 1)],
      );
      expect(store.unseenCount, 3);
      final last = store.crashes.first;
      expect(last.lastAt, isNot(last.at));
      expect(last.toText(), contains('last at ${last.lastAt.toLocal()}'));
      expect(crashFile.readAsStringSync(), contains('FormatException'));
    });

    test('should save the repeats again after a second', () async {
      // Arrange
      final store = storeIn(directory);

      // Act
      for (final milliseconds in [0, 16, 32, 1100]) {
        final at = now.add(Duration(milliseconds: milliseconds));
        store.add(_crashAt('$milliseconds', at));
        await store.flush();
      }

      // Assert
      expect(crashFile.readAsStringSync(), contains('"occurrences":4'));
    });
  });

  group('configure drops old saved crashes even when crashes are off', () {
    DevScopeConfig configHidingCrashes() => DevScopeConfig(
      talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
      opensOnShake: false,
      hiddenModuleIds: const {'crashes'},
    );

    test('should drop crashes past their age with crashes hidden', () async {
      // Arrange
      saveCrashes([
        _crashAt('recent', now.subtract(const Duration(days: 1))),
        _crashAt('old', now.subtract(const Duration(days: 8))),
      ]);
      final store = storeIn(directory);

      // Act
      await startDebugCrashes(
        configHidingCrashes(),
        store: store,
        isRunningTests: false,
      );
      await store.flush();

      // Assert
      expect(crashFile.readAsStringSync(), isNot(contains('"old"')));
      expect(crashFile.readAsStringSync(), contains('"recent"'));
    });

    test('should leave the file alone under flutter test', () async {
      // Arrange
      saveCrashes([_crashAt('old', now.subtract(const Duration(days: 8)))]);
      final store = storeIn(directory);

      // Act
      await startDebugCrashes(configHidingCrashes(), store: store);
      await store.flush();

      // Assert
      expect(store.crashes, isEmpty);
      expect(crashFile.readAsStringSync(), contains('"old"'));
    });
  });

  group('the crash file is written whole or not at all', () {
    test('should write through a temporary file it then renames', () async {
      // Arrange
      final temporaryPath = '${crashFile.path}${DebugTextFile.temporarySuffix}';
      final temporaryFile = File(temporaryPath);
      temporaryFile.writeAsStringSync('{half a write');
      final store = storeIn(directory);

      // Act
      store.add(_crashAt('new', now));
      await store.flush();

      // Assert
      expect(temporaryFile.existsSync(), isFalse);
      final saved = jsonDecode(crashFile.readAsStringSync()) as Map;
      expect((saved['crashes'] as List).single, containsPair('id', 'new'));
    });

    test('should delete a temporary file left behind on clear', () async {
      // Arrange
      final temporaryPath = '${crashFile.path}${DebugTextFile.temporarySuffix}';
      final temporaryFile = File(temporaryPath);
      temporaryFile.writeAsStringSync('{half a write');
      final store = storeIn(directory);

      // Act
      await store.clear();

      // Assert
      expect(temporaryFile.existsSync(), isFalse);
      expect(crashFile.existsSync(), isFalse);
    });
  });

  group('DevScope.clearPersistedData deletes the saved crashes', () {
    const pathProviderChannel = MethodChannel(
      'plugins.flutter.io/path_provider',
    );

    setUp(() {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        pathProviderChannel,
        (call) async => directory.path,
      );
    });

    tearDown(() {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(pathProviderChannel, null);
      DevScope.reset();
    });

    test('should delete the crash file and the crashes in memory', () async {
      // Arrange
      saveCrashes([_crashAt('saved', DateTime.now())]);
      await DebugCrashStore.instance.load();

      // Act
      await DevScope.clearPersistedData();

      // Assert
      expect(DebugCrashStore.instance.crashes, isEmpty);
      expect(crashFile.existsSync(), isFalse);
    });
  });
}
