import 'package:devscope/src/logs/debug_logs_screen.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talker_flutter/talker_flutter.dart';

import '../utils/talker_finders.dart';

/// The app's theme gives list tiles a background, as many design systems do.
final ThemeData _appTheme = ThemeData(
  listTileTheme: const ListTileThemeData(tileColor: Colors.white),
);

const String _hiddenInkNotice =
    'ListTile background color or ink splashes may be invisible.';

void main() {
  group('the Logs sheets open without the hidden-ink notice', () {
    late List<FlutterErrorDetails> reportedErrors;

    // `testWidgets` installs its own handler before each test body, so the
    // test's handler is set inside the body, and put back before it ends.
    Future<void> runCollectingErrors(Future<void> Function() body) async {
      reportedErrors = [];
      final handlerBefore = FlutterError.onError;
      FlutterError.onError = reportedErrors.add;
      try {
        await body();
      } finally {
        FlutterError.onError = handlerBefore;
      }
    }

    Future<void> pumpLogs(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: _appTheme,
          home: DebugLogsScreen(
            talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    bool isHiddenInkNotice(FlutterErrorDetails details) =>
        details.exceptionAsString().contains(_hiddenInkNotice);

    testWidgets('should open the settings sheet without the notice', (
      tester,
    ) async {
      await runCollectingErrors(() async {
        // Arrange
        await pumpLogs(tester);

        // Act
        await tester.tap(talkerSettingsButton);
        await tester.pumpAndSettle();

        // Assert
        expect(reportedErrors.where(isHiddenInkNotice), isEmpty);
      });
    });

    testWidgets('should open the actions menu without the notice', (
      tester,
    ) async {
      await runCollectingErrors(() async {
        // Arrange
        await pumpLogs(tester);

        // Act
        await tester.tap(talkerActionsButton);
        await tester.pumpAndSettle();

        // Assert
        expect(reportedErrors.where(isHiddenInkNotice), isEmpty);
      });
    });

    testWidgets('should still pass every other error on', (tester) async {
      await runCollectingErrors(() async {
        // Arrange
        await pumpLogs(tester);

        // Act
        FlutterError.reportError(
          FlutterErrorDetails(exception: StateError('a real app error')),
        );

        // Assert
        expect(reportedErrors, hasLength(1));
        expect(reportedErrors.single.exception, isA<StateError>());
      });
    });

    testWidgets('should put the handler back when the Logs screen closes', (
      tester,
    ) async {
      await runCollectingErrors(() async {
        // Arrange
        await pumpLogs(tester);

        // Act
        await tester.pumpWidget(const SizedBox.shrink());

        // Assert
        expect(FlutterError.onError, equals(reportedErrors.add));
      });
    });

    testWidgets('should show an error once when the handlers call each other', (
      tester,
    ) async {
      await runCollectingErrors(() async {
        // Arrange
        FlutterExceptionHandler? logsFilter;
        var deliveries = 0;
        // A crash recorder that hands each error on to the handler set after
        // it: here the Logs filter, which hands it back to the recorder.
        void crashRecorder(FlutterErrorDetails details) {
          deliveries++;
          if (deliveries > 5) fail('the handlers loop');
          logsFilter?.call(details);
        }

        FlutterError.onError = crashRecorder;
        await pumpLogs(tester);
        logsFilter = FlutterError.onError;

        // Act
        crashRecorder(
          FlutterErrorDetails(exception: StateError('a real app error')),
        );

        // Assert
        expect(deliveries, 2);
      });
    });
  });
}
