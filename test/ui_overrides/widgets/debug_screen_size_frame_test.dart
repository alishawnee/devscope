import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/panel/debug_panel_opener.dart';
import 'package:devscope/src/timeline/debug_timeline_recorder.dart';
import 'package:devscope/src/ui_overrides/debug_screen_size.dart';
import 'package:devscope/src/ui_overrides/debug_ui_overrides.dart';
import 'package:devscope/src/ui_overrides/debug_ui_overrides_scope.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show HitTestResult;
import 'package:flutter_test/flutter_test.dart';

void main() {
  const buttonKey = ValueKey('button');
  late DebugUiOverrides overrides;
  late MediaQueryData seen;
  late int tapCount;

  setUp(() {
    overrides = DebugUiOverrides(repaintEverything: () {});
    tapCount = 0;
  });
  tearDown(() {
    DebugPanelState.reset();
    DebugPanelOpener.reset();
    DebugPanelOpener.isCapturing.value = false;
  });

  /// The app on a 400 × 800 phone, with a notch of 40.
  Future<void> pumpApp(
    WidgetTester tester, {
    Size phone = const Size(400, 800),
  }) async {
    tester.view
      ..physicalSize = phone
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(top: 40)
      ..viewPadding = const FakeViewPadding(top: 40);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            DebugUiOverridesScope(overrides: overrides, child: child!),
        home: Builder(
          builder: (context) {
            seen = MediaQuery.of(context);
            return Material(
              child: Align(
                alignment: Alignment.bottomRight,
                child: GestureDetector(
                  key: buttonKey,
                  onTap: () => tapCount++,
                  child: const SizedBox(
                    width: 60,
                    height: 60,
                    child: ColoredBox(color: Colors.blue),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  testWidgets('should lay the app out on the chosen screen, and take taps', (
    tester,
  ) async {
    // Arrange
    await pumpApp(tester);

    // Act
    overrides.setScreenSize(DebugScreenSize.tablet);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(buttonKey));

    // Assert
    expect(seen.size, const Size(820, 1180));
    expect(tester.getSize(find.byType(Navigator)), const Size(820, 1180));
    expect(tester.getRect(find.byKey(buttonKey)).right, closeTo(400, 0.01));
    expect(seen.padding.top, 0);
    expect(tapCount, 1);
  });

  testWidgets('should show a smaller screen at its true size', (tester) async {
    // Arrange
    await pumpApp(tester);

    // Act
    overrides.setScreenSize(DebugScreenSize.smallPhone);
    await tester.pumpAndSettle();

    // Assert
    expect(seen.size, const Size(320, 568));
    expect(tester.getRect(find.byKey(buttonKey)).size, const Size(60, 60));
    expect(find.textContaining('Exit'), findsNothing);
  });

  testWidgets('should keep the part of the keyboard over the screen', (
    tester,
  ) async {
    // Arrange
    await pumpApp(tester);
    overrides.setScreenSize(DebugScreenSize.smallPhone);

    // Act
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();

    // Assert: 116 of the 300 are below the 568 in the middle of 800.
    expect(seen.viewInsets.bottom, 184);
  });

  testWidgets('should go back to the real screen from its Exit button', (
    tester,
  ) async {
    // Arrange
    await pumpApp(tester);
    overrides.setScreenSize(DebugScreenSize.tabletOnItsSide);
    await tester.pumpAndSettle();

    // Act
    await tester.tap(find.textContaining('Exit'));
    await tester.pumpAndSettle();

    // Assert
    expect(overrides.screenSize, isNull);
    expect(seen.size, const Size(400, 800));
    expect(seen.padding.top, 40);
  });

  for (final (phone, screenSize) in [
    (const Size(400, 800), DebugScreenSize.tablet),
    (const Size(800, 400), DebugScreenSize.tablet),
    (const Size(800, 400), DebugScreenSize.tabletOnItsSide),
  ]) {
    testWidgets(
      'should put Exit beside a ${screenSize.label} on a $phone, not over it',
      (tester) async {
        // Arrange
        await pumpApp(tester, phone: phone);

        // Act
        overrides.setScreenSize(screenSize);
        await tester.pumpAndSettle();

        // Assert
        final exit = tester.getRect(
          find.ancestor(
            of: find.textContaining('Exit'),
            matching: find.byType(InkWell),
          ),
        );
        final app = tester.getRect(find.byType(Navigator));
        expect(exit.overlaps(app), isFalse);
        expect((Offset.zero & phone).contains(exit.bottomRight), isTrue);
      },
    );
  }

  testWidgets('should offer a small Exit where there is no room beside', (
    tester,
  ) async {
    // Arrange
    await pumpApp(tester, phone: const Size(300, 640));

    // Act
    overrides.setScreenSize(DebugScreenSize.largePhone);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    // Assert
    expect(overrides.screenSize, isNull);
  });

  testWidgets('should leave Exit out of the timeline', (tester) async {
    // Arrange
    await pumpApp(tester);
    overrides.setScreenSize(DebugScreenSize.tablet);
    await tester.pumpAndSettle();
    String? labelAt(Offset position) {
      final result = HitTestResult();
      tester.binding.hitTestInView(result, position, tester.view.viewId);
      return describeDebugTapTarget(result);
    }

    // Act
    final exitLabel = labelAt(tester.getCenter(find.textContaining('Exit')));
    final appLabel = labelAt(tester.getCenter(find.byKey(buttonKey)));

    // Assert
    expect(exitLabel, isNull);
    expect(appLabel, isNotNull);
  });

  testWidgets('should stay on the real screen while the panel is open', (
    tester,
  ) async {
    // Arrange
    await pumpApp(tester);
    overrides.setScreenSize(DebugScreenSize.tablet);
    await tester.pumpAndSettle();

    // Act
    DebugPanelState.isOpen.value = true;
    await tester.pumpAndSettle();
    final sizeWithPanel = seen.size;
    DebugPanelState.isOpen.value = false;
    await tester.pumpAndSettle();

    // Assert
    expect(sizeWithPanel, const Size(400, 800));
    expect(seen.size, const Size(820, 1180));
  });

  testWidgets('should be on the real screen while the panel asks for a PIN', (
    tester,
  ) async {
    // Arrange
    await pumpApp(tester);
    overrides.setScreenSize(DebugScreenSize.tablet);
    await tester.pumpAndSettle();

    // Act
    DebugPanelOpener.isUnlocking.value = true;
    await tester.pumpAndSettle();
    final sizeWithPin = seen.size;
    DebugPanelOpener.isUnlocking.value = false;
    await tester.pumpAndSettle();

    // Assert
    expect(sizeWithPin, const Size(400, 800));
    expect(seen.size, const Size(820, 1180));
  });

  testWidgets('should leave Exit out of the picture of a bug report', (
    tester,
  ) async {
    // Arrange
    await pumpApp(tester);
    overrides.setScreenSize(DebugScreenSize.tablet);
    await tester.pumpAndSettle();

    // Act
    DebugPanelOpener.isCapturing.value = true;
    await tester.pump();

    // Assert
    expect(find.textContaining('Exit'), findsNothing);
    expect(seen.size, const Size(820, 1180));
  });

  testWidgets('should measure tap targets as they are on that screen', (
    tester,
  ) async {
    // Arrange
    await pumpApp(tester);

    // Act
    overrides
      ..setScreenSize(DebugScreenSize.tablet)
      ..setTapTargetAuditShown(true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    // Assert
    // 60 × 60 there, about 29 × 29 here.
    expect(find.text('Every tap target is at least 48 × 48'), findsOneWidget);
  });

  testWidgets('should outline an inspected widget where it is shown', (
    tester,
  ) async {
    // Arrange
    await pumpApp(tester);
    overrides
      ..setScreenSize(DebugScreenSize.tablet)
      ..setInspectorOn(true);
    await tester.pumpAndSettle();
    final button = tester.getRect(find.byKey(buttonKey));

    // Act
    await tester.tapAt(button.center);
    await tester.pumpAndSettle();

    // Assert
    final outline = tester.getRect(
      find.byKey(const ValueKey('debug-inspected-widget-outline')),
    );
    expect(outline.width, closeTo(button.width, 0.01));
    expect(outline.right, closeTo(button.right, 0.01));
    expect(find.textContaining('760.0, 1120.0'), findsOneWidget);
  });
}
