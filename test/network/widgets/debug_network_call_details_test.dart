import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/network/widgets/debug_network_call_details.dart';
import 'package:devscope/src/ui/widgets/debug_json_tree.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/test_app.dart';

void main() {
  Future<void> pumpDetails(WidgetTester tester, DebugNetworkCall call) async {
    await tester.pumpWidget(
      TestApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DebugNetworkCallDetails(call: call),
          ),
        ),
      ),
    );
  }

  Finder row(String key, String value) =>
      find.text('$key: $value', findRichText: true);

  group('DebugNetworkCallDetails shows the overview', () {
    testWidgets('should show every field a completed call has', (tester) async {
      // Arrange
      final call = _call(
        statusCode: 200,
        duration: const Duration(milliseconds: 120),
        responseSizeBytes: 512,
        screenLocation: '/accounts',
        injectedFault: 'Mock 200',
        requestHeaders: const {'X-Request-Id': 'req-77'},
      );

      // Act
      await pumpDetails(tester, call);

      // Assert
      expect(row('Method', 'GET'), findsOneWidget);
      expect(row('URL', 'https://api.example.com/v1/profile'), findsOneWidget);
      expect(row('Status', '200'), findsOneWidget);
      expect(row('Screen', '/accounts'), findsOneWidget);
      expect(row('Duration', '120 ms'), findsOneWidget);
      expect(row('Size', '512 B'), findsOneWidget);
      expect(row('Request id', 'req-77'), findsOneWidget);
      expect(row('Injected by chaos', 'Mock 200'), findsOneWidget);
    });

    testWidgets('should say a call without an answer is pending', (
      tester,
    ) async {
      // Arrange
      final call = _call();

      // Act
      await pumpDetails(tester, call);

      // Assert
      expect(row('Status', 'Pending'), findsOneWidget);
      expect(
        find.textContaining('Duration:', findRichText: true),
        findsNothing,
      );
      expect(find.textContaining('Screen:', findRichText: true), findsNothing);
    });

    testWidgets('should show why a call failed without a status', (
      tester,
    ) async {
      // Arrange
      final call = _call(errorDescription: 'Connection refused');

      // Act
      await pumpDetails(tester, call);

      // Assert
      expect(row('Status', 'Connection refused'), findsOneWidget);
    });
  });

  group('DebugNetworkCallDetails shows the bodies', () {
    testWidgets('should show a JSON body as a tree', (tester) async {
      // Arrange
      final call = _call(
        statusCode: 200,
        requestBody: '{"amount": 5}',
        responseBody: const {'name': 'Sara'},
      );

      // Act
      await pumpDetails(tester, call);

      // Assert
      expect(find.byType(DebugJsonTree), findsNWidgets(2));
    });

    testWidgets('should show text as is and a missing body as empty', (
      tester,
    ) async {
      // Arrange
      final call = _call(statusCode: 204, requestBody: 'plain text');

      // Act
      await pumpDetails(tester, call);

      // Assert
      expect(find.byType(DebugJsonTree), findsNothing);
      expect(find.text('plain text'), findsOneWidget);
      expect(find.text('(empty)'), findsOneWidget);
    });

    testWidgets('should say there are no headers when none were sent', (
      tester,
    ) async {
      // Arrange
      final call = _call(statusCode: 204);

      // Act
      await pumpDetails(tester, call);

      // Assert
      expect(find.text('(none)'), findsNWidgets(2));
    });
  });
}

DebugNetworkCall _call({
  int? statusCode,
  Map<String, String> requestHeaders = const {},
  Object? requestBody,
  Object? responseBody,
  Duration? duration,
  int? responseSizeBytes,
  String? errorDescription,
  String? injectedFault,
  String? screenLocation,
}) => DebugNetworkCall(
  id: 1,
  method: 'GET',
  url: 'https://api.example.com/v1/profile',
  requestHeaders: requestHeaders,
  requestBody: requestBody,
  startedAt: DateTime.utc(2026, 3, 1, 10),
  statusCode: statusCode,
  responseBody: responseBody,
  duration: duration,
  responseSizeBytes: responseSizeBytes,
  errorDescription: errorDescription,
  injectedFault: injectedFault,
  screenLocation: screenLocation,
);
