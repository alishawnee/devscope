import 'package:devscope/src/network/export/debug_network_curl.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/network/replay/debug_network_resender.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('resend sends a captured call again through the app sender', () {
    test('should send a GET to the captured URL', () async {
      // Arrange
      final apiClient = _RecordingRequestSender();
      final resender = DebugNetworkResender(apiClient.send);

      // Act
      await resender.resend(_callWith(method: 'GET'));

      // Assert
      expect(apiClient.lastMethod, 'GET');
      expect(apiClient.lastPath, 'https://api.example.com/v1/profile');
    });

    test('should send the edited JSON body with a POST', () async {
      // Arrange
      final apiClient = _RecordingRequestSender();
      final resender = DebugNetworkResender(apiClient.send);

      // Act
      await resender.resend(
        _callWith(method: 'POST'),
        bodyText: '{"amount": 1000}',
      );

      // Assert
      expect(apiClient.lastMethod, 'POST');
      expect(apiClient.lastData, {'amount': 1000});
    });

    test('should send a PUT with its body', () async {
      // Arrange
      final apiClient = _RecordingRequestSender();
      final resender = DebugNetworkResender(apiClient.send);

      // Act
      await resender.resend(_callWith(method: 'PUT'), bodyText: 'plain text');

      // Assert
      expect(apiClient.lastMethod, 'PUT');
      expect(apiClient.lastData, 'plain text');
    });

    test(
      'should drop the headers the client sets and the masked ones',
      () async {
        // Arrange
        final apiClient = _RecordingRequestSender();
        final resender = DebugNetworkResender(apiClient.send);
        final call = _callWith(
          method: 'POST',
          requestHeaders: {
            'Authorization': '(redacted)',
            'X-Request-Id': 'abc',
            'Idempotency-Key': 'key-1',
            'X-Phone': '****4567',
          },
        );

        // Act
        await resender.resend(call);

        // Assert
        expect(apiClient.lastHeaders, {'Idempotency-Key': 'key-1'});
      },
    );
  });

  group('DebugNetworkResender spots masked values a resend would send', () {
    test('should report a body holding a masked value', () {
      // Arrange
      final call = _callWith(
        method: 'POST',
        requestBody: {'otp': '(redacted)'},
      );

      // Act
      final hasMaskedValues = DebugNetworkResender.wouldSendMaskedValue(
        method: call.method,
        url: DebugNetworkResender.editableUrlOf(call),
        bodyText: DebugNetworkResender.editableBodyOf(call),
      );

      // Assert
      expect(hasMaskedValues, isTrue);
    });

    test('should report a URL holding a partly masked value', () {
      // Arrange
      final call = _callWith(
        method: 'GET',
        url: 'https://api.example.com/v1/lookup?phone=****4567',
      );

      // Act
      final hasMaskedValues = DebugNetworkResender.wouldSendMaskedValue(
        method: call.method,
        url: DebugNetworkResender.editableUrlOf(call),
        bodyText: DebugNetworkResender.editableBodyOf(call),
      );

      // Assert
      expect(hasMaskedValues, isTrue);
    });

    test('should report nothing for a call without masked values', () {
      // Arrange
      final call = _callWith(method: 'POST', requestBody: {'amount': 5});

      // Act
      final hasMaskedValues = DebugNetworkResender.wouldSendMaskedValue(
        method: call.method,
        url: DebugNetworkResender.editableUrlOf(call),
        bodyText: DebugNetworkResender.editableBodyOf(call),
      );

      // Assert
      expect(hasMaskedValues, isFalse);
    });

    test('should leave the body of a GET out of the check', () {
      // Arrange
      const method = 'GET';

      // Act
      final hasMaskedValues = DebugNetworkResender.wouldSendMaskedValue(
        method: method,
        url: 'https://api.example.com/v1/lookup',
        bodyText: '{"otp": "(redacted)"}',
      );

      // Assert
      expect(hasMaskedValues, isFalse);
    });

    test('should give the body as JSON one field per line for editing', () {
      // Arrange
      final call = _callWith(method: 'POST', requestBody: {'amount': 5});

      // Act
      final bodyText = DebugNetworkResender.editableBodyOf(call);

      // Assert
      expect(bodyText, '{\n  "amount": 5\n}');
    });
  });

  group('DebugNetworkResender handles what the inspector stored', () {
    test('should spot masks the stored URL percent-encodes', () {
      // Arrange
      final call = _callWith(
        method: 'GET',
        url:
            'https://api.example.com/a?token=%28redacted%29&phone=%2A%2A%2A%2A4567',
      );

      // Act
      final hasMaskedValues = DebugNetworkResender.wouldSendMaskedValue(
        method: call.method,
        url: DebugNetworkResender.editableUrlOf(call),
        bodyText: DebugNetworkResender.editableBodyOf(call),
      );

      // Assert
      expect(hasMaskedValues, isTrue);
    });

    test('should give the URL with its masks readable for editing', () {
      // Arrange
      final call = _callWith(
        method: 'GET',
        url:
            'https://api.example.com/a?token=%28redacted%29&phone=%2A%2A%2A%2A4567',
      );

      // Act
      final url = DebugNetworkResender.editableUrlOf(call);

      // Assert
      expect(url, 'https://api.example.com/a?token=(redacted)&phone=****4567');
    });

    test('should send the edited URL', () async {
      // Arrange
      final apiClient = _RecordingRequestSender();
      final resender = DebugNetworkResender(apiClient.send);

      // Act
      await resender.resend(
        _callWith(method: 'GET'),
        url: 'https://api.example.com/a?token=real',
      );

      // Assert
      expect(apiClient.lastPath, 'https://api.example.com/a?token=real');
    });

    for (final method in ['HEAD', 'head']) {
      test('should send a $method without the captured body', () async {
        // Arrange
        final apiClient = _RecordingRequestSender();
        final resender = DebugNetworkResender(apiClient.send);

        // Act
        await resender.resend(
          _callWith(method: method, requestBody: {'pin': '(redacted)'}),
          bodyText: '{"pin": "(redacted)"}',
        );

        // Assert
        expect(apiClient.lastData, isNull);
      });
    }

    test('should send a DELETE with its edited body', () async {
      // Arrange
      final apiClient = _RecordingRequestSender();
      final resender = DebugNetworkResender(apiClient.send);

      // Act
      await resender.resend(
        _callWith(method: 'DELETE', requestBody: {'cardId': 12}),
        bodyText: '{"cardId": 12}',
      );

      // Assert
      expect(apiClient.lastMethod, 'DELETE');
      expect(apiClient.lastData, {'cardId': 12});
    });

    test('should refuse a body that still holds a masked value', () async {
      // Arrange
      final apiClient = _RecordingRequestSender();
      final resender = DebugNetworkResender(apiClient.send);

      // Act
      final sending = resender.resend(
        _callWith(method: 'DELETE', requestBody: {'pin': '(redacted)'}),
        bodyText: '{"pin": "(redacted)"}',
      );

      // Assert
      await expectLater(sending, throwsA(isA<DebugResendRefused>()));
      expect(apiClient.lastMethod, isNull);
    });

    for (final url in ['', '  ', '/v1/profile']) {
      test('should refuse the URL "$url", which is not a full one', () async {
        // Arrange
        final apiClient = _RecordingRequestSender();
        final resender = DebugNetworkResender(apiClient.send);

        // Act
        final sending = resender.resend(
          _callWith(method: 'POST'),
          url: url,
          bodyText: '{"amount": 1}',
        );

        // Assert
        await expectLater(sending, throwsA(isA<DebugResendRefused>()));
        expect(apiClient.lastMethod, isNull);
      });
    }
  });

  group('DebugNetworkResender refuses bodies it did not keep', () {
    test('should refuse a form data body', () async {
      // Arrange
      final apiClient = _RecordingRequestSender();
      final resender = DebugNetworkResender(apiClient.send);
      final call = _callWith(
        method: 'POST',
        requestBody: '(form-data fields: 2, files: 1)',
      );

      // Act
      final canResend = DebugNetworkResender.canResend(call);

      // Assert
      expect(canResend, isFalse);
      await expectLater(
        resender.resend(call),
        throwsA(isA<DebugResendRefused>()),
      );
      expect(apiClient.lastMethod, isNull);
    });

    test('should leave out a binary body from the cURL command', () {
      // Arrange
      final call = _callWith(method: 'PUT', requestBody: '(binary, 120 bytes)');

      // Act
      final command = debugCurlCommandFor(call);

      // Assert
      expect(command, isNot(contains('--data-raw')));
      expect(command, contains('# Body not kept: (binary, 120 bytes)'));
    });

    test('should keep a truncated body note on one comment line', () {
      // Arrange
      final call = _callWith(
        method: 'POST',
        requestBody: 'line one\nrm -rf x… (truncated, 300000 bytes)',
      );

      // Act
      final command = debugCurlCommandFor(call);

      // Assert
      expect(command, isNot(contains('--data-raw')));
      expect(command.split('\n').last, startsWith('# Body not kept: line one'));
      expect(command.split('\n'), hasLength(2));
      expect(DebugNetworkResender.canResend(call), isFalse);
    });

    test('should refuse and leave out a JSON body with a cut value', () {
      // Arrange
      final call = _callWith(
        method: 'POST',
        requestBody: {
          'name': 'Ali',
          'document': 'abc… (truncated, 1048576 bytes)',
        },
      );

      // Act
      final command = debugCurlCommandFor(call);

      // Assert
      expect(command, isNot(contains('--data-raw')));
      expect(command, contains('# Body not kept: (JSON, truncated)'));
      expect(DebugNetworkResender.canResend(call), isFalse);
    });
  });

  group('DebugNetworkResender names the headers it leaves out', () {
    test('should list the masked headers the client does not set', () {
      // Arrange
      final call = _callWith(
        method: 'GET',
        requestHeaders: {
          'Authorization': '(redacted)',
          'X-Api-Key': '(redacted)',
          'Accept': 'application/json',
        },
      );

      // Act
      final dropped = DebugNetworkResender.droppedMaskedHeaders(call);

      // Assert
      expect(dropped, ['X-Api-Key']);
    });
  });
}

DebugNetworkCall _callWith({
  required String method,
  String url = 'https://api.example.com/v1/profile',
  Map<String, String> requestHeaders = const {},
  Object? requestBody,
}) {
  return DebugNetworkCall(
    id: 1,
    method: method,
    url: url,
    requestHeaders: requestHeaders,
    requestBody: requestBody,
    startedAt: DateTime(2026, 12, 8),
  );
}

class _RecordingRequestSender {
  String? lastMethod;
  String? lastPath;
  Object? lastData;
  Map<String, dynamic>? lastHeaders;

  Future<Object?> send({
    required String method,
    required String url,
    required Map<String, dynamic> headers,
    Object? body,
  }) async {
    lastMethod = method;
    lastPath = url;
    lastData = body;
    lastHeaders = headers;
    return null;
  }
}
