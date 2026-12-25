import 'package:devscope/devscope.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DebugUiOverrides overrides;

  setUp(() => overrides = DebugUiOverrides(repaintEverything: () {}));

  tearDown(() {
    debugInvertOversizedImages = false;
    debugRepaintRainbowEnabled = false;
  });

  Future<void> pumpApp(WidgetTester tester, Widget home) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            DebugUiOverridesScope(overrides: overrides, child: child!),
        home: home,
      ),
    );
  }

  group('the widget inspector names the tapped widget', () {
    testWidgets('should show the tapped widget instead of tapping it', (
      tester,
    ) async {
      // Arrange
      var tapCount = 0;
      await pumpApp(
        tester,
        Scaffold(
          body: Center(
            child: GestureDetector(
              onTap: () => tapCount++,
              child: const SizedBox(
                width: 120,
                height: 40,
                child: ColoredBox(color: Colors.blue),
              ),
            ),
          ),
        ),
      );
      overrides.setInspectorOn(true);
      await tester.pump();

      // Act
      await tester.tapAt(tester.getCenter(find.byType(ColoredBox).first));
      await tester.pump();

      // Assert
      expect(tapCount, 0);
      expect(find.textContaining('120.0 × 40.0'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('debug-inspected-widget-outline')),
        findsOneWidget,
      );
    });

    testWidgets('should turn off when Exit is tapped', (tester) async {
      // Arrange
      await pumpApp(tester, const Scaffold(body: Text('home')));
      overrides.setInspectorOn(true);
      await tester.pump();

      // Act
      await tester.tap(find.text('Exit'));
      await tester.pump();

      // Assert
      expect(overrides.isInspectorOn, isFalse);
      expect(find.text('Tap a widget to inspect it'), findsNothing);
    });
  });

  group('the tap target audit outlines small targets', () {
    testWidgets('should outline a tappable area smaller than 48 by 48', (
      tester,
    ) async {
      // Arrange
      await pumpApp(
        tester,
        Scaffold(
          body: Center(
            child: GestureDetector(
              onTap: () {},
              child: const SizedBox(width: 20, height: 20),
            ),
          ),
        ),
      );

      // Act
      overrides.setTapTargetAuditShown(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      // Assert
      expect(
        find.byKey(const ValueKey('debug-small-tap-target')),
        findsOneWidget,
      );
      expect(find.textContaining('smaller than 48'), findsOneWidget);
    });

    testWidgets('should outline nothing when every target is big enough', (
      tester,
    ) async {
      // Arrange
      await pumpApp(
        tester,
        Scaffold(
          body: Center(
            child: GestureDetector(
              onTap: () {},
              child: const SizedBox(width: 60, height: 60),
            ),
          ),
        ),
      );

      // Act
      overrides.setTapTargetAuditShown(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      // Assert
      expect(
        find.byKey(const ValueKey('debug-small-tap-target')),
        findsNothing,
      );
      expect(find.text('Every tap target is at least 48 × 48'), findsOneWidget);
    });
  });

  group('the cut-off text audit outlines texts that do not fit', () {
    testWidgets('should outline a text the larger text scale cuts', (
      tester,
    ) async {
      // Arrange
      await pumpApp(
        tester,
        const Scaffold(
          body: Center(
            child: SizedBox(
              width: 100,
              child: Text(
                'Send',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 20),
              ),
            ),
          ),
        ),
      );
      overrides.setCutTextShown(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('No text is cut off here'), findsOneWidget);

      // Act
      overrides.setTextScale(2);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      // Assert
      expect(find.byKey(const ValueKey('debug-cut-text')), findsOneWidget);
      expect(find.text('1 text is cut off'), findsOneWidget);
    });

    testWidgets('should show its banner above the tap target one', (
      tester,
    ) async {
      // Arrange
      await pumpApp(tester, const Scaffold(body: Text('home')));

      // Act
      overrides
        ..setCutTextShown(true)
        ..setTapTargetAuditShown(true);
      await tester.pump();

      // Assert
      expect(
        tester.getRect(find.text('No text is cut off here')).bottom,
        lessThan(tester.getRect(find.textContaining('48 × 48')).top),
      );
    });
  });

  group('the other look switches apply to the app', () {
    testWidgets('should draw a circle under a finger while taps are shown', (
      tester,
    ) async {
      // Arrange
      await pumpApp(tester, const Scaffold(body: Text('home')));
      overrides.setTouchesShown(true);
      await tester.pump();

      // Act
      final gesture = await tester.startGesture(const Offset(100, 100));
      await tester.pump();

      // Assert
      expect(
        find.byKey(const ValueKey('debug-touch-indicator')),
        findsOneWidget,
      );
      await gesture.up();
    });

    testWidgets('should show the screen reader view', (tester) async {
      // Arrange
      await pumpApp(tester, const Scaffold(body: Text('home')));

      // Act
      overrides.setScreenReaderViewShown(true);
      await tester.pump();

      // Assert
      expect(find.byType(SemanticsDebugger), findsOneWidget);
    });

    test('should turn on Flutter debug painting for images and repaints', () {
      // Arrange

      // Act
      overrides
        ..setOversizedImagesShown(true)
        ..setRepaintsShown(true);

      // Assert
      expect(debugInvertOversizedImages, isTrue);
      expect(debugRepaintRainbowEnabled, isTrue);
      expect(overrides.isActive, isTrue);
    });

    test('should turn every new switch off on reset', () {
      // Arrange
      overrides
        ..setInspectorOn(true)
        ..setTouchesShown(true)
        ..setTapTargetAuditShown(true)
        ..setCutTextShown(true)
        ..setScreenReaderViewShown(true)
        ..setOversizedImagesShown(true)
        ..setRepaintsShown(true);

      // Act
      overrides.reset();

      // Assert
      expect(overrides.isActive, isFalse);
      expect(debugInvertOversizedImages, isFalse);
      expect(debugRepaintRainbowEnabled, isFalse);
    });
  });
}
