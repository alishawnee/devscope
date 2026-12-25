import 'dart:typed_data';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/bug_report/recording/debug_gif.dart';
import 'package:devscope/src/bug_report/recording/debug_recorded_picture.dart';
import 'package:devscope/src/bug_report/recording/debug_screen_recorder.dart';
import 'package:devscope/src/kit/debug_panel_state.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<List<Offset>> touchesOfPictures;
  late DebugScreenRecorder recorder;
  late Object? captureError;

  setUp(() {
    touchesOfPictures = [];
    captureError = null;
    recorder = DebugScreenRecorder(
      // Another color each time, so every picture is kept.
      capture: ({size, touches = const []}) async {
        if (captureError case final error?) throw error;
        touchesOfPictures.add(touches);
        final value = touchesOfPictures.length * 40 % 256;
        return (
          pixels: Uint8List.fromList([value, value, value, 255]),
          width: 1,
          height: 1,
        );
      },
      encode: (pixels) async => encodeDebugGifFrame(pixels),
    );
  });
  tearDown(() {
    recorder.clear();
    DevScope.reset();
  });

  Future<void> pumpPictures(WidgetTester tester, int count) async {
    for (var index = 0; index < count; index++) {
      await tester.pump(DebugScreenRecorder.pictureInterval);
    }
  }

  testWidgets('should take four pictures a second until it is stopped', (
    tester,
  ) async {
    // Arrange
    await tester.pumpWidget(const SizedBox());

    // Act
    recorder.start();
    await pumpPictures(tester, 8);
    final wasRecording = recorder.isRecording;
    await recorder.stop();
    await pumpPictures(tester, 2);

    // Assert
    expect(wasRecording, isTrue);
    expect(recorder.isRecording, isFalse);
    expect(touchesOfPictures, hasLength(8));
    expect(recorder.recording!.duration, const Duration(milliseconds: 1750));
    expect(String.fromCharCodes(recorder.recording!.gif.take(6)), 'GIF89a');
  });

  testWidgets('should show a finger while it is down, and a little after', (
    tester,
  ) async {
    // Arrange
    await tester.pumpWidget(const SizedBox.expand());
    recorder.start();

    // Act
    await pumpPictures(tester, 1);
    await tester.tapAt(const Offset(30, 40));
    await pumpPictures(tester, 3);
    recorder.clear();

    // Assert
    expect(touchesOfPictures, [
      isEmpty,
      [const Offset(30, 40)],
      [const Offset(30, 40)],
      isEmpty,
    ]);
  });

  testWidgets('should pause while the panel is open', (tester) async {
    // Arrange
    await tester.pumpWidget(const SizedBox());
    recorder.start();
    await pumpPictures(tester, 2);

    // Act
    DebugPanelState.isOpen.value = true;
    await pumpPictures(tester, 4);
    DebugPanelState.isOpen.value = false;
    await pumpPictures(tester, 1);
    final elapsed = recorder.elapsed;
    recorder.clear();

    // Assert
    expect(touchesOfPictures, hasLength(3));
    expect(elapsed, const Duration(milliseconds: 750));
  });

  testWidgets('should take no picture past its longest time', (tester) async {
    // Arrange
    await tester.pumpWidget(const SizedBox());
    recorder.start();

    // Act
    await pumpPictures(tester, 300);
    final isRecording = recorder.isRecording;
    final elapsed = recorder.elapsed;
    recorder.clear();

    // Assert
    expect(isRecording, isTrue);
    expect(elapsed, DebugScreenRecorder.maxDuration);
    expect(touchesOfPictures, hasLength(240));
  });

  testWidgets('should have no recording when no picture could be taken', (
    tester,
  ) async {
    // Arrange
    final talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
    DevScope.configure(DevScopeConfig(talker: talker, opensOnShake: false));
    await tester.pumpWidget(const SizedBox());
    captureError = StateError('no screen');

    // Act
    recorder.start();
    await pumpPictures(tester, 3);
    await recorder.stop();

    // Assert: logged once, not for each picture.
    expect(recorder.recording, isNull);
    expect(
      talker.history.where(
        (entry) => '${entry.message}'.contains('picture of the recording'),
      ),
      hasLength(1),
    );
  });

  testWidgets('should not record when screenshots are off', (tester) async {
    // Arrange
    DevScope.configure(
      DevScopeConfig(
        talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
        opensOnShake: false,
        capturesScreenshots: false,
      ),
    );

    // Act
    recorder.start();

    // Assert
    expect(recorder.isRecording, isFalse);
  });

  testWidgets('should drop the recording when it is cleared', (tester) async {
    // Arrange
    await tester.pumpWidget(const SizedBox());
    recorder.start();
    await pumpPictures(tester, 2);
    await recorder.stop();

    // Act
    recorder.clear();

    // Assert
    expect(recorder.recording, isNull);
  });

  testWidgets('should picture the app and the finger on it', (tester) async {
    // Arrange
    tester.view
      ..physicalSize = const Size(400, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => DebugUiOverridesScope(child: child!),
        home: const ColoredBox(color: Color(0xFF00FF00)),
      ),
    );
    await tester.pumpAndSettle();

    // Act
    final picture = await tester.runAsync(
      () => captureDebugRecordedPicture(touches: const [Offset(200, 400)]),
    );

    // Assert: half as large, so its longest side is 800.
    expect((picture!.width, picture.height), (200, 800));
    List<int> colorAt(int x, int y) => picture.pixels
        .sublist((y * 200 + x) * 4, (y * 200 + x) * 4 + 3)
        .toList();
    expect(colorAt(20, 20), [0, 255, 0]);
    expect(colorAt(100, 200).first, greaterThan(50));
  });
}
