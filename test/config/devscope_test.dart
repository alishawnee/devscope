import 'package:devscope/devscope.dart';
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/network/screens/debug_network_call_screen.dart';
import 'package:dio/dio.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(DevScope.reset);

  group('configure keeps what the app gives the kit', () {
    test('should use the Talker the app passes', () {
      // Arrange
      final talker = Talker(settings: TalkerSettings(useConsoleLogs: false));

      // Act
      DevScope.configure(DevScopeConfig(talker: talker));

      // Assert
      expect(DevScope.talker, same(talker));
    });

    test('should fall back to a default environment when none is given', () {
      // Arrange

      // Act
      final environment = DevScope.config.environment();

      // Assert
      expect(environment.name, 'not set');
      expect(environment.isProduction, isFalse);
    });
  });

  group('dioInterceptors gives capture, chaos and mocks', () {
    test('should give capture first, then chaos, then mocks', () {
      // Arrange

      // Act
      final interceptors = DevScope.dioInterceptors();

      // Assert
      expect(interceptors, hasLength(3));
      expect(interceptors.first, isA<DebugNetworkCaptureInterceptor>());
      expect(interceptors[1], isA<DebugNetworkChaosInterceptor>());
      expect(interceptors.last, isA<DevMockInterceptor>());
    });
  });

  group('addDioInterceptors places the interceptors on a Dio', () {
    test('should put capture first and chaos then mocks last', () {
      // Arrange
      final appInterceptor = InterceptorsWrapper();
      final dio = Dio()..interceptors.add(appInterceptor);

      // Act
      DevScope.addDioInterceptors(dio);

      // Assert
      final interceptors = dio.interceptors.toList();
      expect(interceptors.first, isA<DebugNetworkCaptureInterceptor>());
      expect(
        interceptors[interceptors.length - 2],
        isA<DebugNetworkChaosInterceptor>(),
      );
      expect(interceptors.last, isA<DevMockInterceptor>());
      expect(
        interceptors.indexOf(appInterceptor),
        lessThan(interceptors.length - 2),
      );
    });

    test('should add nothing when called again', () {
      // Arrange
      final dio = Dio();
      DevScope.addDioInterceptors(dio);
      final count = dio.interceptors.length;

      // Act
      DevScope.addDioInterceptors(dio);

      // Assert
      expect(dio.interceptors, hasLength(count));
      expect(
        dio.interceptors.whereType<DebugNetworkCaptureInterceptor>(),
        hasLength(1),
      );
    });
  });

  group('the call screen offers resend only with a request sender', () {
    testWidgets('should hide Edit and resend when the app gives no sender', (
      tester,
    ) async {
      // Arrange
      final callId = _keepCall();

      // Act
      await tester.pumpWidget(
        MaterialApp(home: DebugNetworkCallScreen(callId: callId)),
      );
      await tester.pumpAndSettle();

      // Assert
      expect(find.byTooltip('Edit and resend'), findsNothing);
    });

    testWidgets('should show Edit and resend when the app gives a sender', (
      tester,
    ) async {
      // Arrange
      DevScope.configure(
        DevScopeConfig(
          talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
          requestSender:
              ({required method, required url, required headers, body}) async =>
                  null,
        ),
      );
      final callId = _keepCall();

      // Act
      await tester.pumpWidget(
        MaterialApp(home: DebugNetworkCallScreen(callId: callId)),
      );
      await tester.pumpAndSettle();

      // Assert
      expect(find.byTooltip('Edit and resend'), findsOneWidget);
    });
  });
}

int _keepCall() {
  final call = DebugNetworkCall(
    id: 4242,
    method: 'GET',
    url: 'https://api.example.com/v1/profile',
    requestHeaders: const {},
    requestBody: null,
    startedAt: DateTime(2026, 12, 9),
  );
  DebugNetworkLog.instance.recordStarted(call);
  addTearDown(DebugNetworkLog.instance.clear);
  return call.id;
}
