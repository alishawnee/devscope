import 'package:devscope/devscope.dart'
    show DebugKitRequestSender, DevScope, DevScopeConfig;
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/network/chaos/debug_network_chaos.dart';
import 'package:devscope/src/network/chaos/debug_network_fault.dart';
import 'package:devscope/src/network/chaos/debug_network_preset.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/network/screens/debug_network_call_screen.dart';
import 'package:devscope/src/network/screens/debug_network_chaos_screen.dart';
import 'package:devscope/src/network/screens/debug_network_inspector_screen.dart';
import 'package:devscope/src/network/screens/debug_network_resend_screen.dart';
import 'package:devscope/src/network/screens/debug_slow_endpoints_screen.dart';
import 'package:devscope/src/network/widgets/debug_network_chaos_banner.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/fake_share_sheet.dart';
import '../utils/test_app.dart';

void main() {
  late DebugNetworkLog networkLog;
  late DebugNetworkChaos chaos;

  setUp(() {
    networkLog = DebugNetworkLog(capacity: 10);
    chaos = DebugNetworkChaos();
  });

  Future<void> pumpScreen(WidgetTester tester, Widget screen) async {
    tester.view
      ..physicalSize = const Size(430, 1200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(TestApp(home: screen));
    await tester.pumpAndSettle();
  }

  group('the network inspector lists, searches and filters the calls', () {
    testWidgets('should show an empty message before any call', (tester) async {
      // Arrange

      // Act
      await pumpScreen(
        tester,
        DebugNetworkInspectorScreen(networkLog: networkLog, chaos: chaos),
      );

      // Assert
      expect(
        find.text('No calls yet. Use the app and they appear here.'),
        findsOneWidget,
      );
    });

    testWidgets('should list each captured call with its status', (
      tester,
    ) async {
      // Arrange
      _recordCall(networkLog, path: '/v1/profile', statusCode: 200);
      _recordCall(networkLog, path: '/v1/wallet/balance', statusCode: 500);

      // Act
      await pumpScreen(
        tester,
        DebugNetworkInspectorScreen(networkLog: networkLog, chaos: chaos),
      );

      // Assert
      expect(find.text('GET /v1/profile'), findsOneWidget);
      expect(find.text('GET /v1/wallet/balance'), findsOneWidget);
      expect(find.text('500'), findsOneWidget);
    });

    testWidgets('should keep only the calls of the chosen outcome', (
      tester,
    ) async {
      // Arrange
      _recordCall(networkLog, path: '/v1/profile', statusCode: 200);
      _recordCall(networkLog, path: '/v1/wallet/balance', statusCode: 500);
      await pumpScreen(
        tester,
        DebugNetworkInspectorScreen(networkLog: networkLog, chaos: chaos),
      );

      // Act
      await tester.tap(find.text('5xx'));
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('GET /v1/profile'), findsNothing);
      expect(find.text('GET /v1/wallet/balance'), findsOneWidget);
    });

    testWidgets('should keep only the calls that match the search', (
      tester,
    ) async {
      // Arrange
      _recordCall(networkLog, path: '/v1/profile', statusCode: 200);
      _recordCall(networkLog, path: '/v1/wallet/balance', statusCode: 200);
      await pumpScreen(
        tester,
        DebugNetworkInspectorScreen(networkLog: networkLog, chaos: chaos),
      );

      // Act
      await tester.enterText(find.byType(TextField), 'wallet');
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('GET /v1/profile'), findsNothing);
      expect(find.text('GET /v1/wallet/balance'), findsOneWidget);
    });

    testWidgets('should warn while the network chaos is on', (tester) async {
      // Arrange
      chaos.setGlobalFault(DebugNetworkFault.offline);

      // Act
      await pumpScreen(
        tester,
        DebugNetworkInspectorScreen(networkLog: networkLog, chaos: chaos),
      );

      // Assert
      expect(find.byType(DebugNetworkChaosBanner), findsOneWidget);
    });

    testWidgets('should empty the list when Clear calls is tapped', (
      tester,
    ) async {
      // Arrange
      _recordCall(networkLog, path: '/v1/profile', statusCode: 200);
      await pumpScreen(
        tester,
        DebugNetworkInspectorScreen(networkLog: networkLog, chaos: chaos),
      );

      // Act
      await tester.tap(find.byTooltip('Clear calls'));
      await tester.pumpAndSettle();

      // Assert
      expect(networkLog.calls, isEmpty);
      expect(find.text('GET /v1/profile'), findsNothing);
    });
  });

  group('the slowest endpoints', () {
    testWidgets('should be listed from the inspector, and open a call', (
      tester,
    ) async {
      // Arrange
      _recordCall(networkLog, path: '/v1/orders/1', statusCode: 200);
      _recordCall(networkLog, path: '/v1/orders/2', statusCode: 200);
      await pumpScreen(
        tester,
        DebugNetworkInspectorScreen(networkLog: networkLog, chaos: chaos),
      );

      // Act
      await tester.tap(find.byTooltip('Slowest endpoints'));
      await tester.pumpAndSettle();
      final isListed = find.text('GET /v1/orders/{id}').evaluate().isNotEmpty;
      final isTimed = find
          .text('average 90 ms · longest 90 ms · 2 calls')
          .evaluate()
          .isNotEmpty;
      await tester.tap(find.text('GET /v1/orders/{id}'));
      await tester.pumpAndSettle();

      // Assert
      expect(isListed, isTrue);
      expect(isTimed, isTrue);
      expect(find.byType(DebugNetworkCallScreen), findsOneWidget);
    });

    testWidgets('should be copied as text', (tester) async {
      // Arrange
      _recordCall(networkLog, path: '/v1/orders/1', statusCode: 500);
      var copiedText = '';
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = '${(call.arguments as Map<Object?, Object?>)['text']}';
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await pumpScreen(
        tester,
        DebugSlowEndpointsScreen(networkLog: networkLog, chaos: chaos),
      );

      // Act
      await tester.tap(find.byTooltip('Copy the endpoints'));
      await tester.pumpAndSettle();

      // Assert
      expect(copiedText, contains('GET /v1/orders/{id}'));
      expect(copiedText, contains('1 call · 1 failed'));
    });
  });

  group('the call screen shows a captured call', () {
    testWidgets('should show the overview and the masked response body', (
      tester,
    ) async {
      // Arrange
      final callId = _recordCall(
        networkLog,
        path: '/v1/profile',
        statusCode: 200,
        responseBody: const {'phoneNumber': '****4567'},
      );

      // Act
      await pumpScreen(
        tester,
        DebugNetworkCallScreen(
          callId: callId,
          networkLog: networkLog,
          chaos: chaos,
        ),
      );

      // Assert
      expect(find.text('Overview'), findsOneWidget);
      expect(find.textContaining('****4567'), findsOneWidget);
    });

    testWidgets('should copy the masked response body', (tester) async {
      // Arrange
      final copiedTexts = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedTexts.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final callId = _recordCall(
        networkLog,
        path: '/v1/profile',
        statusCode: 200,
        responseBody: const {'phoneNumber': '****4567'},
      );
      await pumpScreen(
        tester,
        DebugNetworkCallScreen(
          callId: callId,
          networkLog: networkLog,
          chaos: chaos,
        ),
      );

      // Act
      await tester.tap(find.byTooltip('Copy the response body'));
      await tester.pump();

      // Assert
      expect(copiedTexts.single, contains('****4567'));
    });

    testWidgets('should turn the call into a mock rule for its path', (
      tester,
    ) async {
      // Arrange
      final callId = _recordCall(
        networkLog,
        path: '/v1/profile',
        statusCode: 200,
        responseBody: const {'name': 'Shop'},
      );
      await pumpScreen(
        tester,
        DebugNetworkCallScreen(
          callId: callId,
          networkLog: networkLog,
          chaos: chaos,
        ),
      );

      // Act
      await tester.tap(find.byTooltip('Mock this response'));
      await tester.pump();

      // Assert
      final rule = chaos.settings.rules.single;
      expect(rule.pathContains, '/v1/profile');
      expect(rule.fault, DebugNetworkFault.mockResponse);
      expect(rule.mockStatusCode, 200);
      expect(rule.mockBody, contains('"name": "Shop"'));
    });

    testWidgets('should keep a JSON string body a string in the rule', (
      tester,
    ) async {
      // Arrange
      final callId = _recordCall(
        networkLog,
        path: '/v1/code',
        statusCode: 200,
        responseBody: '123',
      );
      await pumpScreen(
        tester,
        DebugNetworkCallScreen(
          callId: callId,
          networkLog: networkLog,
          chaos: chaos,
        ),
      );

      // Act
      await tester.tap(find.byTooltip('Mock this response'));
      await tester.pump();

      // Assert
      expect(chaos.settings.rules.single.mockBody, '"123"');
    });

    testWidgets('should share an answered call as a mock file', (tester) async {
      // Arrange
      final shareSheet = FakeShareSheet.install();
      addTearDown(shareSheet.uninstall);
      final callId = _recordCall(
        networkLog,
        path: '/v1/profile',
        statusCode: 200,
        responseBody: const {'name': 'Shop'},
      );
      await pumpScreen(
        tester,
        DebugNetworkCallScreen(
          callId: callId,
          networkLog: networkLog,
          chaos: chaos,
        ),
      );

      // Act
      await tester.runAsync(() async {
        await tester.tap(find.text('Share as mock file'));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();

      // Assert
      final paths = shareSheet.sharedArguments.single['paths'];
      expect(
        (paths! as List<Object?>).single,
        endsWith('/v1.profile.get.yaml'),
      );
    });

    testWidgets('should say so when the call was cleared', (tester) async {
      // Arrange

      // Act
      await pumpScreen(
        tester,
        DebugNetworkCallScreen(
          callId: 99,
          networkLog: networkLog,
          chaos: chaos,
        ),
      );

      // Assert
      expect(
        find.text('This call was cleared or dropped from the list.'),
        findsOneWidget,
      );
    });
  });

  group('the resend screen guards a resend', () {
    testWidgets('should turn Send off in prod', (tester) async {
      // Arrange
      final call = _callWith(path: '/v1/profile', statusCode: 200);

      // Act
      await pumpScreen(
        tester,
        DebugNetworkResendScreen(call: call, isProduction: true),
      );

      // Assert
      expect(find.text('Resending is turned off in prod.'), findsOneWidget);
      final sendButton = tester.widget<DkButton>(find.byType(DkButton));
      expect(sendButton.onPressed, isNull);
    });

    testWidgets('should warn about masked values outside prod', (tester) async {
      // Arrange
      final call = _callWith(
        path: '/v1/auth/verify',
        statusCode: 200,
        method: 'POST',
        requestBody: const {'otp': '(redacted)'},
      );

      // Act
      await pumpScreen(
        tester,
        DebugNetworkResendScreen(call: call, isProduction: false),
      );

      // Assert
      expect(find.textContaining('holds masked values'), findsOneWidget);
    });
  });

  group('the chaos screen changes the injected faults', () {
    testWidgets('should set the network when a preset is tapped', (
      tester,
    ) async {
      // Arrange
      await pumpScreen(tester, DebugNetworkChaosScreen(chaos: chaos));

      for (final preset in [
        DebugNetworkPreset.slow,
        DebugNetworkPreset.unstable,
        DebugNetworkPreset.noNetwork,
        DebugNetworkPreset.normal,
      ]) {
        // Act
        await tester.tap(find.text(preset.label));
        await tester.pumpAndSettle();

        // Assert
        expect(chaos.settings.preset, preset);
      }
    });

    testWidgets('should set the drop rate when a share is tapped', (
      tester,
    ) async {
      // Arrange
      await pumpScreen(tester, DebugNetworkChaosScreen(chaos: chaos));

      // Act
      await tester.tap(find.text('50%'));
      await tester.pumpAndSettle();

      // Assert
      expect(chaos.settings.dropRate, 0.5);
    });

    testWidgets('should set the delay when a latency chip is tapped', (
      tester,
    ) async {
      // Arrange
      await pumpScreen(tester, DebugNetworkChaosScreen(chaos: chaos));

      // Act
      await tester.tap(find.text('2 s'));
      await tester.pumpAndSettle();

      // Assert
      expect(chaos.settings.latency, const Duration(seconds: 2));
    });

    testWidgets(
      'should set the fault for every request when a fault is tapped',
      (tester) async {
        // Arrange
        await pumpScreen(tester, DebugNetworkChaosScreen(chaos: chaos));

        // Act
        await tester.tap(find.text('Offline'));
        await tester.pumpAndSettle();

        // Assert
        expect(chaos.settings.globalFault, DebugNetworkFault.offline);
      },
    );

    testWidgets('should list a rule and remove it when its button is tapped', (
      tester,
    ) async {
      // Arrange
      chaos.addRule(path: '/v1/profile', fault: DebugNetworkFault.timeout);
      await pumpScreen(tester, DebugNetworkChaosScreen(chaos: chaos));

      // Act
      await tester.tap(find.byTooltip('Remove rule'));
      await tester.pumpAndSettle();

      // Assert
      expect(chaos.settings.rules, isEmpty);
      expect(find.text('Path contains /v1/profile'), findsNothing);
    });
  });

  group('the call screen and resend screen refuse what cannot work', () {
    testWidgets('should not mock an answer kept only in part', (tester) async {
      // Arrange
      final callId = _recordCall(
        networkLog,
        path: '/v1/photo',
        statusCode: 200,
        responseBody: '(binary, 2048 bytes)',
      );
      await pumpScreen(
        tester,
        DebugNetworkCallScreen(
          callId: callId,
          networkLog: networkLog,
          chaos: chaos,
        ),
      );

      // Act
      await tester.tap(find.byTooltip('Mock this response'));
      await tester.pump();

      // Assert
      expect(chaos.settings.rules, isEmpty);
      expect(find.textContaining('Only a part'), findsOneWidget);
    });

    testWidgets('should not mock a path with a masked segment', (tester) async {
      // Arrange
      final callId = _recordCall(
        networkLog,
        path: '/v1/users/****4567',
        statusCode: 200,
        responseBody: const {'name': 'Shop'},
      );
      await pumpScreen(
        tester,
        DebugNetworkCallScreen(
          callId: callId,
          networkLog: networkLog,
          chaos: chaos,
        ),
      );

      // Act
      await tester.tap(find.byTooltip('Mock this response'));
      await tester.pump();

      // Assert
      expect(chaos.settings.rules, isEmpty);
    });

    testWidgets('should turn Send off for a form data body', (tester) async {
      // Arrange
      final call = _callWith(
        path: '/v1/documents',
        statusCode: 200,
        method: 'POST',
        requestBody: '(form-data fields: 2, files: 1)',
      );

      // Act
      await pumpScreen(
        tester,
        DebugNetworkResendScreen(call: call, isProduction: false),
      );

      // Assert
      expect(find.textContaining('cannot be sent again'), findsOneWidget);
      final sendButton = tester.widget<DkButton>(find.byType(DkButton));
      expect(sendButton.onPressed, isNull);
    });

    testWidgets('should show why a resend failed, masked', (tester) async {
      // Arrange
      Future<Object?> fail({
        required String method,
        required String url,
        required Map<String, dynamic> headers,
        Object? body,
      }) async => throw StateError('refused, password: hunter2');
      final DebugKitRequestSender sender = fail;
      DevScope.configure(DevScopeConfig(requestSender: sender));
      addTearDown(DevScope.reset);
      final call = _callWith(path: '/v1/profile', statusCode: 200);
      await pumpScreen(
        tester,
        DebugNetworkResendScreen(call: call, isProduction: false),
      );

      // Act
      await tester.tap(find.byType(DkButton));
      await tester.pump();
      await tester.pump();

      // Assert
      expect(find.textContaining('Resend failed'), findsOneWidget);
      expect(find.textContaining('hunter2'), findsNothing);
      await tester.pumpAndSettle(const Duration(seconds: 4));
    });

    testWidgets('should stop loading when the app gave no sender', (
      tester,
    ) async {
      // Arrange
      final call = _callWith(path: '/v1/profile', statusCode: 200);
      await pumpScreen(
        tester,
        DebugNetworkResendScreen(call: call, isProduction: false),
      );

      // Act
      await tester.tap(find.byType(DkButton));
      await tester.pump();

      // Assert
      final sendButton = tester.widget<DkButton>(find.byType(DkButton));
      expect(sendButton.isLoading, isFalse);
      expect(sendButton.onPressed, isNotNull);
    });
  });
}

int _recordCall(
  DebugNetworkLog networkLog, {
  required String path,
  required int statusCode,
  Object? responseBody,
}) {
  final callId = networkLog.nextCallId();
  networkLog.recordStarted(
    _callWith(path: path, statusCode: statusCode, id: callId).completedWith(
      statusCode: statusCode,
      responseBody: responseBody,
      duration: const Duration(milliseconds: 90),
    ),
  );
  return callId;
}

DebugNetworkCall _callWith({
  required String path,
  required int statusCode,
  int id = 1,
  String method = 'GET',
  Object? requestBody,
}) {
  return DebugNetworkCall(
    id: id,
    method: method,
    url: 'https://api.example.com$path',
    requestHeaders: const {},
    requestBody: requestBody,
    startedAt: DateTime(2026, 12, 8, 10),
    statusCode: statusCode,
  );
}
