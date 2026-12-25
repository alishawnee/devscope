import 'package:devscope/devscope.dart';
import 'package:devscope/src/clock/debug_clock_screen.dart';
import 'package:devscope/src/panel/debug_panel_attacher.dart';
import 'package:devscope/src/ui/debug_kit_route.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_code_block.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    DevScope.configure(
      DevScopeConfig(
        talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
        opensOnShake: false,
      ),
    );
  });

  tearDown(() {
    DebugPanelAttacher.removeBugButton();
    DevScope.reset();
  });

  group('the panel works in a Cupertino app', () {
    testWidgets('should open the home and a tool with a search field', (
      tester,
    ) async {
      // Arrange
      tester.view
        ..physicalSize = const Size(800, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        CupertinoApp(
          navigatorKey: navigatorKey,
          home: const CupertinoPageScaffold(child: Text('app screen')),
        ),
      );
      DevScope.attach(navigatorKey);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.bug_report_rounded));
      await tester.pumpAndSettle();

      // Act
      await tester.tap(find.text('Network inspector'));
      await tester.pumpAndSettle();

      // Assert
      expect(tester.takeException(), isNull);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('should pick a date and time in the Clock tool', (
      tester,
    ) async {
      // Arrange
      tester.view
        ..physicalSize = const Size(800, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        CupertinoApp(
          home: DebugPanelShell(
            child: DebugClockScreen(
              clock: DebugClock(readRealTime: () => DateTime(2026, 12, 24, 20)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Act
      await tester.tap(find.text('Pick a date and time'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('28'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      // Assert
      expect(tester.takeException(), isNull);
      expect(find.text('2026-12-28 20:00:00'), findsOneWidget);
    });
  });

  group('a long press opens the copy menu', () {
    final page = Builder(
      builder: (context) => DebugPanelShell(
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Theme(
            data: DkTheme.panel(),
            child: Scaffold(
              body: Column(
                children: [
                  const SizedBox(height: 200),
                  const DebugCodeBlock(content: 'response'),
                  const SizedBox(height: 200),
                  DkTextField(
                    controller: TextEditingController(text: 'profile'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final hosts = <String, Widget>{
      'MaterialApp': MaterialApp(home: page),
      'CupertinoApp': CupertinoApp(home: page),
      'WidgetsApp': WidgetsApp(
        color: DkColors.black,
        home: page,
        pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
          settings: settings,
          pageBuilder: (context, _, _) => builder(context),
        ),
      ),
    };
    for (final MapEntry(key: name, value: host) in hosts.entries) {
      for (final (index, kind) in ['text', 'field'].indexed) {
        testWidgets(
          'should show Copy on a $kind in a $name',
          (tester) async {
            // Arrange
            await tester.pumpWidget(host);
            await tester.pumpAndSettle();
            final target = find.byType(EditableText).at(index);

            // Act
            await tester.longPressAt(
              tester.getTopLeft(target) + const Offset(12, 8),
            );
            await tester.pumpAndSettle();

            // Assert
            expect(tester.takeException(), isNull);
            expect(find.text('Copy'), findsOneWidget);
          },
          variant: const TargetPlatformVariant({
            TargetPlatform.android,
            TargetPlatform.iOS,
          }),
        );
      }
    }
  });
}
