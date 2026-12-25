import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/network/widgets/debug_network_call_tile.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/test_app.dart';

void main() {
  Future<void> pumpTile(
    WidgetTester tester,
    DebugNetworkCall call, {
    VoidCallback? onTap,
  }) async {
    await tester.pumpWidget(
      TestApp(
        home: Scaffold(
          body: DebugNetworkCallTile(call: call, onTap: onTap ?? () {}),
        ),
      ),
    );
  }

  Color? colorOf(WidgetTester tester, String text) =>
      tester.widget<Text>(find.text(text)).style?.color;

  group('DebugNetworkCallTile', () {
    testWidgets('should show the status, method, path and details', (
      tester,
    ) async {
      // Arrange
      final call = _call(
        statusCode: 200,
        duration: const Duration(milliseconds: 120),
        responseSizeBytes: 2048,
      );

      // Act
      await pumpTile(tester, call);

      // Assert
      expect(find.text('200'), findsOneWidget);
      expect(find.text('GET /v1/profile'), findsOneWidget);
      expect(find.text('api.example.com · 120 ms · 2 KB'), findsOneWidget);
      expect(colorOf(tester, '200'), DkColors.success);
    });

    testWidgets('should show the screen instead of the host when known', (
      tester,
    ) async {
      // Arrange
      final call = _call(statusCode: 500, screenLocation: '/accounts');

      // Act
      await pumpTile(tester, call);

      // Assert
      expect(find.text('/accounts'), findsOneWidget);
      expect(colorOf(tester, '500'), DkColors.error);
    });

    testWidgets('should show an ellipsis while the call is pending', (
      tester,
    ) async {
      // Arrange
      final call = _call();

      // Act
      await pumpTile(tester, call);

      // Assert
      expect(find.text('…'), findsOneWidget);
      expect(colorOf(tester, '…'), DkColors.gray500);
    });

    testWidgets('should show why a call failed without a status', (
      tester,
    ) async {
      // Arrange
      final semantics = tester.ensureSemantics();
      final call = _call(
        errorDescription: 'Timeout',
        injectedFault: 'Timeout',
        duration: const Duration(seconds: 30),
      );

      // Act
      await pumpTile(tester, call);

      // Assert
      expect(find.text('TIMEOUT'), findsOneWidget);
      expect(find.byTooltip('Timeout'), findsOneWidget);
      // The tile merges its children's semantics into the row, so the
      // status's own label is checked on its Semantics widget.
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.label == 'Failed: Timeout',
        ),
        findsOneWidget,
      );
      expect(
        find.text('api.example.com · 30000 ms · injected: Timeout'),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('should keep a long error to one short line', (tester) async {
      // Arrange
      const error =
          'DioException [connection error]: The connection errored: '
          'Failed host lookup';
      final call = _call(errorDescription: error);

      // Act
      await pumpTile(tester, call);

      // Assert
      final label = tester.widget<Text>(find.text('OFFLINE'));
      expect(label.maxLines, 1);
      expect(find.byTooltip(error), findsOneWidget);
      expect(find.textContaining('DioException'), findsNothing);
      expect(colorOf(tester, 'OFFLINE'), DkColors.error);
    });

    testWidgets('should leave out an empty host from the details', (
      tester,
    ) async {
      // Arrange
      final call = _call(
        url: '/relative/path',
        statusCode: 404,
        duration: const Duration(milliseconds: 5),
      );

      // Act
      await pumpTile(tester, call);

      // Assert
      expect(find.text('GET /relative/path'), findsOneWidget);
      expect(find.text('5 ms'), findsOneWidget);
    });

    test('should name each kind of failure with a short label', () {
      // Arrange
      const cases = {
        'Connection timeout': 'TIMEOUT',
        'DioException [receive timeout]: took longer': 'TIMEOUT',
        'No connection': 'OFFLINE',
        'SocketException: Connection refused': 'OFFLINE',
        'Cancelled': 'CANCEL',
        'Bad certificate': 'CERT',
        'Unknown error': 'ERR',
      };

      // Act
      final labels = {
        for (final error in cases.keys) error: debugNetworkErrorLabel(error),
      };

      // Assert
      expect(labels, cases);
      expect(debugNetworkErrorLabel(null), 'ERR');
    });

    testWidgets('should report a tap', (tester) async {
      // Arrange
      var tapCount = 0;
      await pumpTile(tester, _call(statusCode: 200), onTap: () => tapCount++);

      // Act
      await tester.tap(find.text('GET /v1/profile'));

      // Assert
      expect(tapCount, 1);
    });
  });
}

DebugNetworkCall _call({
  String url = 'https://api.example.com/v1/profile',
  int? statusCode,
  Duration? duration,
  int? responseSizeBytes,
  String? errorDescription,
  String? injectedFault,
  String? screenLocation,
}) => DebugNetworkCall(
  id: 1,
  method: 'GET',
  url: url,
  requestHeaders: const {},
  requestBody: null,
  startedAt: DateTime.utc(2026, 3, 1, 10),
  statusCode: statusCode,
  duration: duration,
  responseSizeBytes: responseSizeBytes,
  errorDescription: errorDescription,
  injectedFault: injectedFault,
  screenLocation: screenLocation,
);
