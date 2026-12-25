import 'dart:async';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/storage/debug_storage_module.dart';
import 'package:devscope/src/storage/debug_storage_screen.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/test_app.dart';

void main() {
  late Talker talker;
  late Map<String, Object?> values;

  setUp(() {
    talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
    DevScope.configure(DevScopeConfig(talker: talker, opensOnShake: false));
    values = {'language': 'ar', 'launches': 3, 'auth.token': 'abc123'};
  });
  tearDown(DevScope.reset);

  DebugStorage storage({bool isReadOnly = false}) => DebugStorage(
    name: 'Preferences',
    read: () => Map.of(values),
    write: isReadOnly ? null : (key, value) => values[key] = value,
    remove: isReadOnly ? null : (key) => values.remove(key),
  );

  Future<void> pumpScreen(
    WidgetTester tester,
    List<DebugStorage> storages,
  ) async {
    tester.view
      ..physicalSize = const Size(800, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      TestApp(home: DebugStorageScreen(storages: storages)),
    );
    await tester.pumpAndSettle();
  }

  Finder valueField() => find.widgetWithText(TextField, 'Value');

  group('the Storage tool lists what the app keeps', () {
    testWidgets('should show every entry with its secrets masked', (
      tester,
    ) async {
      // Act
      await pumpScreen(tester, [storage()]);

      // Assert
      expect(find.text('language'), findsOneWidget);
      expect(find.text('ar'), findsOneWidget);
      expect(find.text('auth.token'), findsOneWidget);
      expect(find.text('(redacted)'), findsOneWidget);
      expect(find.text('abc123'), findsNothing);
    });

    testWidgets('should keep the entries that match the search', (
      tester,
    ) async {
      // Arrange
      await pumpScreen(tester, [storage()]);

      // Act
      await tester.enterText(find.byType(TextField), 'LANG');
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('language'), findsOneWidget);
      expect(find.text('launches'), findsNothing);
    });

    testWidgets('should switch between storages', (tester) async {
      // Arrange
      await pumpScreen(tester, [
        storage(),
        DebugStorage(name: 'Box', read: () async => {'theme': 'dark'}),
      ]);

      // Act
      await tester.tap(find.text('Box'));
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('theme'), findsOneWidget);
      expect(find.text('language'), findsNothing);
    });

    testWidgets('should stop waiting for a storage that does not answer', (
      tester,
    ) async {
      // Arrange
      await pumpScreen(tester, [
        DebugStorage(
          name: 'Stuck',
          read: () => Completer<Map<String, Object?>>().future,
        ),
      ]);
      final isReading = find.text('Reading Stuck…').evaluate().isNotEmpty;

      // Act
      await tester.pump(DebugStorageScreen.readTimeout);
      await tester.pumpAndSettle();

      // Assert
      expect(isReading, isTrue);
      expect(find.textContaining('Stuck could not be read'), findsOneWidget);
    });

    testWidgets('should say so when a storage cannot be read', (tester) async {
      // Act
      await pumpScreen(tester, [
        DebugStorage(name: 'Broken', read: () => throw StateError('locked')),
      ]);

      // Assert
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Broken could not be read'), findsOneWidget);
      expect(talker.history, hasLength(1));
    });
  });

  group('the Storage tool changes an entry', () {
    testWidgets('should save a number as a number', (tester) async {
      // Arrange
      await pumpScreen(tester, [storage()]);
      await tester.tap(find.text('launches'));
      await tester.pumpAndSettle();

      // Act
      await tester.enterText(valueField(), '9');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      // Assert
      expect(values['launches'], 9);
      expect(find.text('launches saved'), findsOneWidget);
      expect(find.text('9'), findsOneWidget);
    });

    testWidgets('should refuse a text in place of a number', (tester) async {
      // Arrange
      await pumpScreen(tester, [storage()]);
      await tester.tap(find.text('launches'));
      await tester.pumpAndSettle();

      // Act
      await tester.enterText(valueField(), 'many');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      // Assert
      expect(values['launches'], 3);
      expect(find.text('Enter a whole number'), findsOneWidget);
    });

    testWidgets('should keep a masked value when Save is pressed at once', (
      tester,
    ) async {
      // Arrange
      await pumpScreen(tester, [storage()]);
      await tester.tap(find.text('auth.token'));
      await tester.pumpAndSettle();

      // Act
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      // Assert
      expect(values['auth.token'], 'abc123');
      expect(find.text('Enter the new value'), findsOneWidget);
    });

    testWidgets('should close one page when left while saving', (tester) async {
      // Arrange
      final saved = Completer<void>();
      await pumpScreen(tester, [
        DebugStorage(
          name: 'Slow',
          read: () => Map.of(values),
          write: (key, value) async {
            await saved.future;
            values[key] = value;
          },
        ),
      ]);
      await tester.tap(find.text('launches'));
      await tester.pumpAndSettle();
      await tester.enterText(valueField(), '9');
      await tester.tap(find.text('Save'));
      await tester.pump();

      // Act
      await tester.tap(find.byType(BackButton));
      await tester.pump();
      saved.complete();
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(DebugStorageScreen), findsOneWidget);
      expect(find.text('9'), findsOneWidget);
    });

    testWidgets('should delete an entry only once confirmed', (tester) async {
      // Arrange
      await pumpScreen(tester, [storage()]);
      await tester.tap(find.text('language'));
      await tester.pumpAndSettle();

      // Act
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      final isKeptBefore = values.containsKey('language');
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();

      // Assert
      expect(isKeptBefore, isTrue);
      expect(values.containsKey('language'), isFalse);
      expect(find.text('language deleted'), findsOneWidget);
    });

    testWidgets('should stay open and say so when saving fails', (
      tester,
    ) async {
      // Arrange
      await pumpScreen(tester, [
        DebugStorage(
          name: 'Full',
          read: () => {'language': 'ar'},
          write: (key, value) => throw StateError('disk full'),
        ),
      ]);
      await tester.tap(find.text('language'));
      await tester.pumpAndSettle();

      // Act
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      // Assert
      expect(tester.takeException(), isNull);
      expect(find.textContaining('could not be saved'), findsOneWidget);
      expect(valueField(), findsOneWidget);
    });

    testWidgets('should offer no change in a read-only storage', (
      tester,
    ) async {
      // Arrange
      await pumpScreen(tester, [storage(isReadOnly: true)]);

      // Act
      await tester.tap(find.text('language'));
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('Save'), findsNothing);
      expect(find.text('Delete'), findsNothing);
    });
  });

  test('should show the tool only when the app gives a storage', () {
    // Arrange
    const module = DebugStorageModule();
    final isShownWithout = module.isAvailable;

    // Act
    DevScope.configure(
      DevScopeConfig(
        talker: talker,
        opensOnShake: false,
        storages: [storage()],
      ),
    );

    // Assert
    expect(isShownWithout, isFalse);
    expect(module.isAvailable, isTrue);
  });
}
