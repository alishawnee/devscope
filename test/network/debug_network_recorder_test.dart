import 'package:devscope/devscope.dart';
import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/navigation/debug_current_route.dart';
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DebugNetworkLog networkLog;
  late DebugTimeline timeline;
  late DateTime now;
  late DebugNetworkRecorder recorder;

  setUp(() {
    networkLog = DebugNetworkLog(capacity: 10);
    timeline = DebugTimeline();
    now = DateTime(2026, 12, 10, 9);
    recorder = DebugNetworkRecorder.forTest(
      networkLog: networkLog,
      timeline: timeline,
      clock: () => now,
    );
  });

  group('the recorder captures calls of any HTTP client', () {
    test('should record a call, masked, with its answer and duration', () {
      // Arrange
      final callId = recorder.start(
        method: 'post',
        url: Uri.parse('https://api.example.com/v1/transfer'),
        headers: const {'Authorization': 'Bearer abc.def.ghi'},
        body: const {'pin': '1234', 'amount': 50},
      );

      // Act
      now = now.add(const Duration(milliseconds: 120));
      recorder.complete(callId, statusCode: 201, body: '{"status":"done"}');

      // Assert
      final call = networkLog.calls.single;
      expect(call.method, 'POST');
      expect(call.statusCode, 201);
      expect(call.duration, const Duration(milliseconds: 120));
      expect(call.requestHeaders['Authorization'], isNot(contains('abc')));
      expect('${call.requestBody}', isNot(contains('1234')));
      expect(timeline.events.single.title, 'POST /v1/transfer');
    });

    test('should record a call whose URL is not UTF-8', () {
      // Act
      final callId = recorder.start(
        method: 'GET',
        url: Uri.parse('https://api.example.com/v1/search?q=%E9'),
      );

      // Assert
      expect(callId, isPositive);
      expect(networkLog.calls.single.path, '/v1/search');
    });

    test('should never throw into the app', () {
      // Arrange
      final failing = DebugNetworkRecorder.forTest(
        networkLog: networkLog,
        timeline: timeline,
        currentScreen: () => throw StateError('no screen'),
      );

      // Act
      final callId = failing.start(
        method: 'GET',
        url: Uri.parse('https://api.example.com/v1/search'),
      );

      // Assert
      expect(callId, -1);
      expect(networkLog.calls, isEmpty);
    });

    test('should record a call that got no answer', () {
      // Arrange
      final callId = recorder.start(
        method: 'GET',
        url: Uri.parse('https://api.example.com/v1/profile'),
      );

      // Act
      recorder.complete(callId, error: 'SocketException: no connection');

      // Assert
      final call = networkLog.calls.single;
      expect(call.statusCode, isNull);
      expect(call.errorDescription, contains('no connection'));
    });

    test('should ignore an unknown call id', () {
      // Arrange

      // Act
      recorder.complete(9999, statusCode: 200);

      // Assert
      expect(networkLog.calls, isEmpty);
    });
  });

  group('the recorder tags calls with the app screen', () {
    tearDown(() {
      DebugPanelState.isOpen.value = false;
      DebugCurrentRoute.reset();
      DevScope.reset();
    });

    test('should keep the app screen while the debug panel is open', () {
      // Arrange
      DevScope.configure(
        DevScopeConfig(
          talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
          opensOnShake: false,
          currentRouteLocation: () => '/debug-kit-home',
        ),
      );
      DebugCurrentRoute.remember('/checkout');
      DebugPanelState.isOpen.value = true;

      // Act
      recorder.start(
        method: 'get',
        url: Uri.parse('https://api.example.com/v1/profile'),
      );

      // Assert
      expect(networkLog.calls.single.screenLocation, '/checkout');
    });

    test('should keep the screen it read for the next crash', () {
      // Arrange
      DevScope.configure(
        DevScopeConfig(
          talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
          opensOnShake: false,
          currentRouteLocation: () => '/wallet',
        ),
      );

      // Act
      recorder.start(
        method: 'get',
        url: Uri.parse('https://api.example.com/v1/profile'),
      );

      // Assert
      expect(DebugCurrentRoute.location, '/wallet');
    });
  });
}
