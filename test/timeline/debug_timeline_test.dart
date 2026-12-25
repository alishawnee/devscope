import 'package:devscope/devscope.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:devscope/src/timeline/debug_timeline_event.dart';
import 'package:devscope/src/timeline/debug_timeline_recorder.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('the timeline keeps the last steps, masked', () {
    test('should mask a phone number in a step', () {
      // Arrange
      final timeline = DebugTimeline();

      // Act
      timeline.record(DebugTimelineEventKind.tap, 'Tap: +9647701234567');

      // Assert
      expect(timeline.events.single.title, isNot(contains('+9647701234567')));
    });

    test('should cut a long step short', () {
      // Arrange
      final timeline = DebugTimeline();

      // Act
      timeline.record(DebugTimelineEventKind.lifecycle, 'a' * 500);

      // Assert
      expect(timeline.events.single.title.length, DebugTimeline.maxTextLength);
    });

    test('should record the start of a very long masked message', () {
      // Arrange
      final timeline = DebugTimeline();

      // Act
      timeline.record(
        DebugTimelineEventKind.error,
        'Failed for +9647701234567 ${'some words ' * 100000}',
      );

      // Assert
      final title = timeline.events.single.title;
      expect(title, startsWith('Failed for ****4567 some words'));
      expect(title.length, DebugTimeline.maxTextLength);
    });

    test('should not cut a long step in the middle of an emoji', () {
      // Arrange
      final timeline = DebugTimeline();
      final beforeTheCut = 'a' * (DebugTimeline.maxTextLength - 2);

      // Act
      timeline.record(
        DebugTimelineEventKind.lifecycle,
        '$beforeTheCut😀 and more',
      );

      // Assert
      expect(timeline.events.single.title, '$beforeTheCut…');
    });

    test('should keep only the newest steps once full', () {
      // Arrange
      final timeline = DebugTimeline(capacity: 2);

      // Act
      for (final title in ['first', 'second', 'third']) {
        timeline.record(DebugTimelineEventKind.lifecycle, title);
      }

      // Assert
      expect(timeline.events.map((event) => event.title), ['second', 'third']);
    });

    test('should write one line per step, oldest first', () {
      // Arrange
      final timeline = DebugTimeline(clock: () => DateTime(2026, 12, 9, 10));
      timeline
        ..record(DebugTimelineEventKind.screen, 'Open home')
        ..record(DebugTimelineEventKind.network, 'GET /v1/profile');

      // Act
      final text = timeline.toText();

      // Assert
      expect(text.split('\n'), hasLength(2));
      expect(text.split('\n').first, endsWith('[Screens] Open home'));
    });
  });

  group('the navigator observer records screen changes', () {
    testWidgets('should record opening and leaving a named page', (
      tester,
    ) async {
      // Arrange
      final timeline = DebugTimeline();
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          navigatorObservers: [
            DebugTimelineNavigatorObserver(timeline: timeline),
          ],
          home: const SizedBox.shrink(),
        ),
      );
      timeline.clear();

      // Act
      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/transfer'),
          builder: (context) => const SizedBox.shrink(),
        ),
      );
      await tester.pumpAndSettle();
      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();

      // Assert
      expect(timeline.events.map((event) => event.title), [
        'Open /transfer',
        'Back from /transfer',
      ]);
    });

    testWidgets('should leave out the debug panel pages', (tester) async {
      // Arrange
      final timeline = DebugTimeline();
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          navigatorObservers: [
            DebugTimelineNavigatorObserver(timeline: timeline),
          ],
          home: const SizedBox.shrink(),
        ),
      );
      timeline.clear();

      // Act
      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: 'debug-module/logs'),
          builder: (context) => const SizedBox.shrink(),
        ),
      );
      await tester.pumpAndSettle();

      // Assert
      expect(timeline.events, isEmpty);
    });
  });

  group('the recorder records taps and errors', () {
    late DebugTimeline timeline;
    late DebugTimelineRecorder recorder;
    late Talker talker;

    setUp(() {
      timeline = DebugTimeline();
      recorder = DebugTimelineRecorder(timeline: timeline);
      talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
      recorder.start(talker: talker);
    });

    tearDown(() => recorder.stop());

    testWidgets('should name a tapped button by its text', (tester) async {
      // Arrange
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () {},
                child: const Text('Continue'),
              ),
            ),
          ),
        ),
      );

      // Act
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      // Assert
      expect(
        timeline.events.map((event) => event.title),
        contains('Tap: Continue'),
      );
    });

    testWidgets('should name a tap without debugCreator, as in a QA build', (
      tester,
    ) async {
      // Arrange
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const Text('Title'),
                FilledButton(onPressed: () {}, child: const Text('Continue')),
              ],
            ),
          ),
        ),
      );
      // Release and profile builds never set it.
      void clear(RenderObject object) {
        object.debugCreator = null;
        object.visitChildren(clear);
      }

      clear(tester.binding.renderViews.single);

      // Act
      await tester.tap(find.text('Continue'), warnIfMissed: false);

      // Assert
      expect(
        timeline.events.map((event) => event.title),
        contains('Tap: Continue'),
      );
      await tester.pumpAndSettle();
    });

    testWidgets('should name a tapped list row by its type, not its text', (
      tester,
    ) async {
      // Arrange
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListTile(title: const Text('Ali Hassan'), onTap: () {}),
          ),
        ),
      );

      // Act
      await tester.tap(find.text('Ali Hassan'));
      await tester.pumpAndSettle();

      // Assert
      final titles = timeline.events.map((event) => event.title);
      expect(titles, contains('Tap: ListTile'));
      expect(titles.join(), isNot(contains('Ali Hassan')));
    });

    testWidgets('should keep the amount on a tapped card out of the step', (
      tester,
    ) async {
      // Arrange
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: GestureDetector(
                onTap: () {},
                child: const Text('1,250,000 IQD'),
              ),
            ),
          ),
        ),
      );

      // Act
      await tester.tap(find.text('1,250,000 IQD'));
      await tester.pumpAndSettle();

      // Assert
      final titles = timeline.events.map((event) => event.title);
      expect(titles, contains('Tap: GestureDetector'));
      expect(titles.join(), isNot(contains('1,250,000')));
    });

    testWidgets('should name a tapped icon button by its tooltip', (
      tester,
    ) async {
      // Arrange
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: IconButton(
                tooltip: 'Refresh balances',
                icon: const Icon(Icons.refresh),
                onPressed: () {},
              ),
            ),
          ),
        ),
      );

      // Act
      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pumpAndSettle();

      // Assert
      expect(
        timeline.events.map((event) => event.title),
        contains('Tap: Refresh balances'),
      );
    });

    testWidgets('should name a tap by its control type when labels are off', (
      tester,
    ) async {
      // Arrange
      DevScope.configure(
        DevScopeConfig(talker: talker, recordsTapLabels: false),
      );
      recorder.start(talker: talker);
      addTearDown(DevScope.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () {},
                child: const Text('Ali Hassan'),
              ),
            ),
          ),
        ),
      );

      // Act
      await tester.tap(find.text('Ali Hassan'));
      await tester.pumpAndSettle();

      // Assert
      final titles = timeline.events.map((event) => event.title);
      expect(titles, contains('Tap: FilledButton'));
      expect(titles.join(), isNot(contains('Ali Hassan')));
    });

    testWidgets('should not record a drag as a tap', (tester) async {
      // Arrange
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                for (var index = 0; index < 50; index++)
                  ListTile(title: Text('Row $index'), onTap: () {}),
              ],
            ),
          ),
        ),
      );

      // Act
      await tester.drag(find.text('Row 1'), const Offset(0, -300));
      await tester.pumpAndSettle();

      // Assert
      expect(
        timeline.events.where(
          (event) => event.kind == DebugTimelineEventKind.tap,
        ),
        isEmpty,
      );
    });

    testWidgets('should name every key of a PIN pad by its type', (
      tester,
    ) async {
      // Arrange
      const keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '*', '0', '#'];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Wrap(
              children: [
                for (final key in keys)
                  TextButton(onPressed: () {}, child: Text(key)),
              ],
            ),
          ),
        ),
      );

      // Act
      for (final key in keys) {
        await tester.tap(find.text(key));
        await tester.pump();
      }

      // Assert
      final taps = [
        for (final event in timeline.events)
          if (event.kind == DebugTimelineEventKind.tap) event.title,
      ];
      expect(taps, hasLength(keys.length));
      expect(taps, everyElement('Tap: TextButton'));
    });

    testWidgets('should name phone keypad keys with letters by their type', (
      tester,
    ) async {
      // Arrange
      const keys = ['2\nABC', '7 PQRS', '9  WXYZ'];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Wrap(
              children: [
                for (final key in keys)
                  TextButton(onPressed: () {}, child: Text(key)),
              ],
            ),
          ),
        ),
      );

      // Act
      for (final key in keys) {
        await tester.tap(find.text(key));
        await tester.pump();
      }

      // Assert
      final taps = [
        for (final event in timeline.events)
          if (event.kind == DebugTimelineEventKind.tap) event.title,
      ];
      expect(taps, hasLength(keys.length));
      expect(taps, everyElement('Tap: TextButton'));
    });

    testWidgets('should name a button by type while a PIN field is focused', (
      tester,
    ) async {
      // Arrange
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const TextField(obscureText: true, autofocus: true),
                FilledButton(onPressed: () {}, child: const Text('Confirm')),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Act
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();

      // Assert
      final titles = timeline.events.map((event) => event.title);
      expect(titles, contains('Tap: FilledButton'));
      expect(titles, isNot(contains('Tap: Confirm')));
    });

    testWidgets('should name a button by text next to a plain field', (
      tester,
    ) async {
      // Arrange
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const TextField(autofocus: true),
                FilledButton(onPressed: () {}, child: const Text('Save')),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Act
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      // Assert
      expect(
        timeline.events.map((event) => event.title),
        contains('Tap: Save'),
      );
    });

    test('should record a logged error', () async {
      // Arrange

      // Act
      talker.error('Balance failed', StateError('timeout'));
      await Future<void>.delayed(Duration.zero);

      // Assert
      final errorEvent = timeline.events.singleWhere(
        (event) => event.kind == DebugTimelineEventKind.error,
      );
      expect(errorEvent.title, 'Balance failed');
    });
  });
}
