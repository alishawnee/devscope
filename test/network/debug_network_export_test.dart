import 'dart:convert';

import 'package:devscope/src/network/export/debug_network_curl.dart';
import 'package:devscope/src/network/export/debug_network_har.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('debugCurlCommandFor builds a shell-safe curl command', () {
    test('should include the method, URL, headers and JSON body', () {
      // Arrange
      final call = _postCall();

      // Act
      final command = debugCurlCommandFor(call);

      // Assert
      expect(
        command,
        "curl -X POST 'https://api.example.com/v1/transfers' "
        "-H 'Authorization: (redacted)' "
        "--data-raw '{\"amount\":25000,\"note\":\"it'\\''s rent\"}'",
      );
    });

    test('should leave out the body of a call without one', () {
      // Arrange
      final call = _getCall();

      // Act
      final command = debugCurlCommandFor(call);

      // Assert
      expect(command, "curl -X GET 'https://api.example.com/v1/profile'");
    });
  });

  test('a copied call should leave out the content length', () {
    // Arrange
    final call = DebugNetworkCall(
      id: 8,
      method: 'POST',
      url: 'https://api.example.com/v1/pin',
      requestHeaders: const {'Content-Length': '14', 'X-App': 'shop'},
      requestBody: const {'pin': '(redacted)'},
      startedAt: DateTime(2026, 12, 8),
    );

    // Act
    final command = debugCurlCommandFor(call);

    // Assert
    expect(command, contains('X-App'));
    expect(command.toLowerCase(), isNot(contains('content-length')));
  });

  test('a call whose URL is not UTF-8 should be exported', () {
    // Arrange
    final call = DebugNetworkCall(
      id: 7,
      method: 'GET',
      url: 'https://api.example.com/v1/search?q=%E9',
      requestHeaders: const {},
      requestBody: null,
      startedAt: DateTime(2026, 12, 8),
    );

    // Act
    final entry = _entryOf(call);

    // Assert
    expect((entry['request'] as Map)['queryString'], [
      {'name': 'q', 'value': 'é'},
    ]);
  });

  test('a HEAD call should be copied with --head', () {
    // Arrange
    final call = DebugNetworkCall(
      id: 9,
      method: 'HEAD',
      url: 'https://api.example.com/v1/file',
      requestHeaders: const {},
      requestBody: null,
      startedAt: DateTime(2026, 12, 8),
    );

    // Act
    final command = debugCurlCommandFor(call);

    // Assert
    expect(command, "curl --head 'https://api.example.com/v1/file'");
  });

  group('debugHarFor exports the calls as an HTTP archive', () {
    test('should list the calls oldest first with their status and body', () {
      // Arrange
      final calls = [_postCall(), _getCall()];

      // Act
      final archive = jsonDecode(debugHarFor(calls)) as Map<String, dynamic>;

      // Assert
      final entries = (archive['log'] as Map)['entries'] as List;
      expect(archive['log']['version'], '1.2');
      expect(entries, hasLength(2));
      expect(entries.first['request']['method'], 'GET');
      expect(entries.last['request']['postData']['text'], contains('25000'));
      expect(entries.last['response']['status'], 201);
    });

    test('should name each body by its content type', () {
      // Arrange
      final call = DebugNetworkCall(
        id: 4,
        method: 'POST',
        url: 'https://api.example.com/v1/login',
        requestHeaders: const {
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        requestBody: 'lang=ar',
        startedAt: DateTime(2026, 12, 8),
        statusCode: 502,
        responseHeaders: const {'content-type': 'text/html'},
        responseBody: '<html></html>',
      );

      // Act
      final entry = _entryOf(call);

      // Assert
      expect(
        entry['request']['postData']['mimeType'],
        'application/x-www-form-urlencoded',
      );
      expect(entry['response']['content']['mimeType'], 'text/html');
    });

    test('should list every value of a repeated query parameter', () {
      // Arrange
      final call = DebugNetworkCall(
        id: 5,
        method: 'GET',
        url: 'https://api.example.com/v1/items?id=1&id=2',
        requestHeaders: const {},
        requestBody: null,
        startedAt: DateTime(2026, 12, 8),
      );

      // Act
      final entry = _entryOf(call);

      // Assert
      expect(entry['request']['queryString'], [
        {'name': 'id', 'value': '1'},
        {'name': 'id', 'value': '2'},
      ]);
    });

    test('should note the screen that made the call on its entry', () {
      // Arrange
      final call = DebugNetworkCall(
        id: 3,
        method: 'GET',
        url: 'https://api.example.com/v1/profile',
        requestHeaders: const {},
        requestBody: null,
        startedAt: DateTime(2026, 12, 8),
        screenLocation: '/accounts',
        injectedFault: 'Offline',
      );

      // Act
      final archive = jsonDecode(debugHarFor([call])) as Map<String, dynamic>;

      // Assert
      final entry = ((archive['log'] as Map)['entries'] as List).single as Map;
      expect(entry['comment'], 'Screen: /accounts; Injected: Offline');
    });

    test('should note an injected fault on its entry', () {
      // Arrange
      final call = _getCall(injectedFault: 'Offline');

      // Act
      final archive = jsonDecode(debugHarFor([call])) as Map<String, dynamic>;

      // Assert
      final entry = ((archive['log'] as Map)['entries'] as List).single as Map;
      expect(entry['comment'], 'Injected: Offline');
    });

    test('should give a call still waiting valid non-negative timings', () {
      // Arrange
      final pendingCall = DebugNetworkCall(
        id: 4,
        method: 'GET',
        url: 'https://api.example.com/v1/wallet',
        requestHeaders: const {},
        requestBody: null,
        startedAt: DateTime(2026, 12, 8),
      );

      // Act
      final archive = jsonDecode(debugHarFor([pendingCall])) as Map;

      // Assert
      final entry = ((archive['log'] as Map)['entries'] as List).single as Map;
      final timings = entry['timings'] as Map;
      expect(entry['time'], 0);
      expect([
        timings['send'],
        timings['wait'],
        timings['receive'],
      ], everyElement(greaterThanOrEqualTo(0)));
    });
  });
}

DebugNetworkCall _postCall() => DebugNetworkCall(
  id: 2,
  method: 'POST',
  url: 'https://api.example.com/v1/transfers',
  requestHeaders: const {'Authorization': '(redacted)'},
  requestBody: const {'amount': 25000, 'note': "it's rent"},
  startedAt: DateTime(2026, 12, 8, 10, 5),
  statusCode: 201,
  duration: const Duration(milliseconds: 300),
);

DebugNetworkCall _getCall({String? injectedFault}) => DebugNetworkCall(
  id: 1,
  method: 'GET',
  url: 'https://api.example.com/v1/profile',
  requestHeaders: const {},
  requestBody: null,
  startedAt: DateTime(2026, 12, 8, 10),
  statusCode: 200,
  duration: const Duration(milliseconds: 80),
  injectedFault: injectedFault,
);

Map<String, dynamic> _entryOf(DebugNetworkCall call) {
  final archive = jsonDecode(debugHarFor([call])) as Map<String, dynamic>;
  return ((archive['log'] as Map)['entries'] as List).single
      as Map<String, dynamic>;
}
