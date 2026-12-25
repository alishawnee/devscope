import 'package:devscope/devscope.dart';
import 'package:devscope/src/fresh_start/debug_fresh_start.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Talker talker;

  setUp(() {
    talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
    DevScope.configure(DevScopeConfig(talker: talker, opensOnShake: false));
  });
  tearDown(DevScope.reset);

  DebugStorage storageOf(
    String name,
    Map<String, Object?> values, {
    int? limit,
  }) => DebugStorage(
    name: name,
    read: () =>
        limit == null ? values : Map.fromEntries(values.entries.take(limit)),
    remove: values.remove,
  );

  group('DebugFreshStart.run', () {
    testWidgets('should empty the storages, then call the app', (tester) async {
      // Arrange
      final settings = <String, Object?>{'language': 'ar', 'launches': 3};
      int? leftWhenCalled;
      final freshStart = DebugFreshStart(
        storages: [storageOf('Settings', settings)],
        clearAppData: () => leftWhenCalled = settings.length,
      );

      // Act
      final failed = await freshStart.run();

      // Assert
      expect(failed, isEmpty);
      expect(settings, isEmpty);
      expect(leftWhenCalled, 0);
    });

    testWidgets('should empty a table that is read with a limit', (
      tester,
    ) async {
      // Arrange
      final rows = <String, Object?>{for (var i = 0; i < 25; i++) '$i': i};
      final freshStart = DebugFreshStart(
        storages: [storageOf('Orders', rows, limit: 10)],
        clearAppData: null,
      );

      // Act
      final failed = await freshStart.run();

      // Assert
      expect(failed, isEmpty);
      expect(rows, isEmpty);
    });

    testWidgets('should name what failed and erase the rest', (tester) async {
      // Arrange
      final settings = <String, Object?>{'language': 'ar'};
      final freshStart = DebugFreshStart(
        storages: [
          DebugStorage(
            name: 'Stuck',
            read: () => {'token': 'secret-value'},
            remove: (key) {},
          ),
          DebugStorage(
            name: 'Broken',
            read: () => throw StateError('closed'),
            remove: (key) {},
          ),
          storageOf('Settings', settings),
        ],
        clearAppData: () => throw StateError('no database'),
      );

      // Act
      final failed = await freshStart.run();

      // Assert
      expect(failed, ['Stuck', 'Broken', DebugFreshStart.appCleanupLabel]);
      expect(settings, isEmpty);
      final logs = talker.history.map((line) => line.generateTextMessage());
      expect(logs.join('\n'), isNot(contains('secret-value')));
      expect(logs.join('\n'), contains('Stuck could not be erased'));
    });
  });

  group('DebugFreshStart.isPossible', () {
    test('should be false with only read-only storages', () {
      // Arrange
      final readOnly = DebugStorage(name: 'Settings', read: () => {});

      // Act
      final freshStart = DebugFreshStart(
        storages: [readOnly],
        clearAppData: null,
      );

      // Assert
      expect(freshStart.isPossible, isFalse);
      expect(freshStart.keptStorages, [readOnly]);
    });
  });
}
