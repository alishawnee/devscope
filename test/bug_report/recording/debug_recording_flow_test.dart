import 'dart:typed_data';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/bug_report/debug_bug_report_screen.dart';
import 'package:devscope/src/bug_report/recording/debug_gif.dart';
import 'package:devscope/src/bug_report/recording/debug_screen_recorder.dart';
import 'package:devscope/src/panel/debug_panel_attacher.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/test_app.dart';

void main() {
  tearDown(() {
    DebugPanelAttacher.removeBugButton();
    DevScope.reset();
  });

  /// Lets the engine take pictures, and isolates encode them: that needs
  /// real time, between frames.
  Future<void> pumpRealTime(WidgetTester tester) async {
    for (var index = 0; index < 20; index++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
  }

  /// The app with the panel open on the bug report.
  Future<void> pumpReport(
    WidgetTester tester, {
    bool hasBuilder = true,
    bool capturesScreenshots = true,
  }) async {
    tester.view
      ..physicalSize = const Size(800, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    DevScope.configure(
      DevScopeConfig(
        talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
        opensOnShake: false,
        capturesScreenshots: capturesScreenshots,
      ),
    );
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        builder: hasBuilder
            ? (context, child) => DebugUiOverridesScope(child: child!)
            : null,
        home: const Scaffold(body: Text('app screen')),
      ),
    );
    DevScope.attach(navigatorKey);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.bug_report_rounded));
    await pumpRealTime(tester);
    await tester.tap(find.text('Report a bug'));
    await tester.pumpAndSettle();
  }

  testWidgets('should close the panel and turn the bug button into a stop', (
    tester,
  ) async {
    // Arrange
    await pumpReport(tester);
    await tester.enterText(find.byType(TextField), 'The total is wrong');

    // Act
    await tester.tap(find.text('Record the steps'));
    await tester.pumpAndSettle();
    final isRecording = DebugScreenRecorder.instance.isRecording;
    final isStopShown = find.byIcon(Icons.stop_rounded).evaluate().isNotEmpty;
    final isPanelClosed = find.byType(DebugHomeScreen).evaluate().isEmpty;
    await tester.tap(find.byIcon(Icons.stop_rounded));
    await pumpRealTime(tester);

    // Assert
    expect(isRecording, isTrue);
    expect(isStopShown, isTrue);
    expect(isPanelClosed, isTrue);
    expect(DebugScreenRecorder.instance.isRecording, isFalse);
    expect(find.byType(DebugBugReportScreen), findsOneWidget);
    expect(find.text('The total is wrong'), findsOneWidget);
  });

  testWidgets('should say on the button that the recording is full', (
    tester,
  ) async {
    // Arrange
    await pumpReport(tester);
    await tester.tap(find.text('Record the steps'));
    await tester.pumpAndSettle();

    // Act
    for (var second = 0; second < 61; second++) {
      await tester.pump(const Duration(seconds: 1));
    }
    final isFullShown = find.text('Full').evaluate().isNotEmpty;
    DebugScreenRecorder.instance.clear();
    await tester.pump();

    // Assert
    expect(isFullShown, isTrue);
    expect(find.byIcon(Icons.bug_report_rounded), findsOneWidget);
  });

  group('a finished recording', () {
    late DebugScreenRecorder recorder;

    Future<void> pumpWithRecording(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(800, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      recorder = DebugScreenRecorder(
        capture: ({size, touches = const []}) async => (
          pixels: Uint8List.fromList(const [1, 2, 3, 255]),
          width: 1,
          height: 1,
        ),
        encode: (pixels) async => encodeDebugGifFrame(pixels),
      );
      await tester.pumpWidget(const SizedBox());
      recorder.start();
      await tester.pump(DebugScreenRecorder.pictureInterval);
      await tester.pump(DebugScreenRecorder.pictureInterval);
      await recorder.stop();
      await tester.pumpWidget(
        TestApp(
          home: DebugBugReportScreen(recorder: recorder, share: (_) async {}),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('should go once its report is shared and closed', (
      tester,
    ) async {
      // Arrange
      await pumpWithRecording(tester);
      final isAttached = find
          .textContaining('recording.gif')
          .evaluate()
          .isNotEmpty;

      // Act
      await tester.tap(find.text('Share report'));
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 5));
      final isKeptWhileOpen = recorder.recording != null;
      await tester.pumpWidget(const SizedBox());

      // Assert
      expect(isAttached, isTrue);
      expect(isKeptWhileOpen, isTrue);
      expect(recorder.recording, isNull);
    });

    testWidgets('should stay when the report is closed without sharing', (
      tester,
    ) async {
      // Arrange
      await pumpWithRecording(tester);

      // Act
      await tester.pumpWidget(const SizedBox());

      // Assert
      expect(recorder.recording, isNotNull);
    });
  });

  testWidgets('should say what recording needs in an app without the builder', (
    tester,
  ) async {
    // Act
    await pumpReport(tester, hasBuilder: false);

    // Assert
    expect(find.text('Record the steps'), findsNothing);
    expect(
      find.textContaining('Recording needs devScopeBuilder'),
      findsOneWidget,
    );
  });

  testWidgets('should offer no recording when screenshots are off', (
    tester,
  ) async {
    // Act
    await pumpReport(tester, capturesScreenshots: false);

    // Assert
    expect(find.text('Recording'), findsNothing);
  });
}
