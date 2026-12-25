import 'dart:convert';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/crashes/debug_crash.dart';
import 'package:devscope/src/crashes/debug_crash_store.dart';
import 'package:devscope/src/platform/debug_platform.dart';
import 'package:flutter_test/flutter_test.dart';

/// The crash file in memory; it can fail to read or to write.
class _MemoryCrashFile implements DebugTextFile {
  _MemoryCrashFile([this.text]);

  String? text;

  /// How many reads fail before one succeeds.
  int failingReads = 0;

  bool failsWrites = false;

  @override
  String get fileName => DebugCrashStore.fileName;

  @override
  Future<String?> read() async {
    if (failingReads > 0) {
      failingReads--;
      throw StateError('the folder is locked');
    }
    return text;
  }

  @override
  Future<void> write(String text) async {
    if (failsWrites) throw StateError('the disk is full');
    this.text = text;
  }

  @override
  Future<void> delete() async => text = null;
}

final DateTime _now = DateTime.utc(2026, 12, 20, 10);

DebugCrash _crashAt(String id, Duration ago) => DebugCrash(
  id: id,
  at: _now.subtract(ago),
  source: DebugCrashSource.platform,
  errorType: 'StateError',
  message: id,
  stackTrace: '',
  routeLocation: '/home',
  timelineLines: const [],
);

String _fileOf(List<DebugCrash> crashes, {DateTime? seenUntil}) {
  final json = {
    if (seenUntil != null) 'seenUntil': seenUntil.toIso8601String(),
    'crashes': [for (final crash in crashes) crash.toJson()],
  };
  return jsonEncode(json);
}

List<String> _idsIn(String? file) => [
  for (final crash in (jsonDecode(file!) as Map)['crashes'] as List)
    (crash as Map)['id'] as String,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Talker talker;

  DebugCrashStore storeWith(_MemoryCrashFile file, {int capacity = 20}) =>
      DebugCrashStore(capacity: capacity, file: file, clock: () => _now);

  Iterable<String?> warnings() => talker.history.map((line) => line.message);

  setUp(() {
    talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
    DebugKitRuntime.use(DevScopeConfig(talker: talker));
  });

  tearDown(DebugKitRuntime.reset);

  group('the crash store reads every saved shape', () {
    test('should read a file that is a bare list of crashes', () async {
      // Arrange
      final crash = _crashAt('legacy', const Duration(hours: 1));
      final file = _MemoryCrashFile(jsonEncode([crash.toJson()]));
      final store = storeWith(file);

      // Act
      await store.load();

      // Assert
      expect(store.crashes.single.id, 'legacy');
      expect(store.crashes.single.isFromPreviousRun, isTrue);
    });

    test('should count only crashes after the last visit as new', () async {
      // Arrange
      final crashes = [
        _crashAt('before', const Duration(hours: 3)),
        _crashAt('after', const Duration(hours: 1)),
      ];
      final seenUntil = _now.subtract(const Duration(hours: 2));
      final file = _MemoryCrashFile(_fileOf(crashes, seenUntil: seenUntil));
      final store = storeWith(file);

      // Act
      await store.load();

      // Assert
      expect(store.crashes, hasLength(2));
      expect(store.unseenCount, 1);
    });

    test('should keep only the newest crashes of the file', () async {
      // Arrange
      final crashes = [
        _crashAt('old', const Duration(hours: 3)),
        _crashAt('newest', const Duration(hours: 1)),
        _crashAt('middle', const Duration(hours: 2)),
      ];
      final file = _MemoryCrashFile(_fileOf(crashes));
      final store = storeWith(file, capacity: 2);

      // Act
      await store.load();

      // Assert
      expect(store.crashes.map((crash) => crash.id), ['newest', 'middle']);
      expect(store.unseenCount, 2);
    });

    test('should keep each crash once when loaded twice', () async {
      // Arrange
      final crashes = [
        _crashAt('a', const Duration(hours: 1)),
        _crashAt('b', const Duration(hours: 2)),
      ];
      final file = _MemoryCrashFile(_fileOf(crashes));
      final store = storeWith(file);
      await store.load();

      // Act
      await store.load();

      // Assert
      expect(store.crashes.map((crash) => crash.id), ['a', 'b']);
      expect(store.unseenCount, 2);
    });
  });

  group('the crash store replaces a damaged file', () {
    final valid = _crashAt('valid', const Duration(hours: 1)).toJson();
    for (final (damage, text) in [
      ('a number', '42'),
      ('crashes that are not a list', '{"crashes": "none"}'),
      ('a crash that is not an object', '{"crashes": [1]}'),
      ('an unknown source', _withField(valid, 'source', 'gpu')),
      ('a missing id', _withField(valid, 'id', null)),
      ('a date that is not one', _withField(valid, 'at', 'yesterday')),
    ]) {
      test('should start over from a file with $damage', () async {
        // Arrange
        final file = _MemoryCrashFile(text);
        final store = storeWith(file);

        // Act
        await store.load();
        await store.flush();

        // Assert
        expect(store.crashes, isEmpty);
        expect(file.text, isNull);
        expect(warnings(), contains(contains('damaged')));
      });
    }
  });

  group('the crash store never loses or throws over its file', () {
    test('should not overwrite a file it could not read', () async {
      // Arrange
      final saved = _crashAt('saved', const Duration(hours: 1));
      final file = _MemoryCrashFile(_fileOf([saved]))..failingReads = 1;
      final store = storeWith(file);
      await store.load();

      // Act
      store.add(_crashAt('new', Duration.zero));
      await store.flush();

      // Assert
      expect(_idsIn(file.text), ['new', 'saved']);
      expect(store.crashes.map((crash) => crash.id), ['new', 'saved']);
      expect(warnings(), contains(contains('could not be read')));
    });

    test('should keep the crash in memory when it cannot be saved', () async {
      // Arrange
      final file = _MemoryCrashFile()..failsWrites = true;
      final store = storeWith(file);

      // Act
      store.add(_crashAt('unsaved', Duration.zero));
      await store.flush();

      // Assert
      expect(store.crashes.single.id, 'unsaved');
      expect(file.text, isNull);
      expect(warnings(), contains(contains('could not be saved')));
    });
  });
}

/// The crashes file holding [crash] with [key] set to [value] (or left out
/// when [value] is null).
String _withField(Map<String, Object?> crash, String key, Object? value) {
  final changed = Map.of(crash);
  if (value == null) {
    changed.remove(key);
  } else {
    changed[key] = value;
  }
  return jsonEncode({
    'crashes': [changed],
  });
}
