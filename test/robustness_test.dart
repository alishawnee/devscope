import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/crashes/debug_crash.dart';
import 'package:devscope/src/crashes/debug_crash_reporter.dart';
import 'package:devscope/src/crashes/debug_crash_store.dart';
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/panel/debug_panel_attacher.dart';
import 'package:devscope/src/platform/debug_platform.dart';
import 'package:devscope/src/redaction/debug_http_redactor.dart';
import 'package:devscope/src/setup/debug_kit_setup_generator.dart';
import 'package:dio/dio.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'utils/test_logger.dart';

DebugTextFile _crashFileIn(Directory directory) => DebugTextFile(
  DebugCrashStore.fileName,
  directoryPath: () async => directory.path,
);

void main() {
  setUpAll(initTestLogger);

  group('the crash store keeps saving after a bad entry', () {
    late Directory directory;

    setUp(() {
      directory = Directory.systemTemp.createTempSync('devscope_six');
    });

    tearDown(() => directory.deleteSync(recursive: true));

    test('should replace a file naming an unknown crash source', () async {
      // Arrange
      File('${directory.path}/${DebugCrashStore.fileName}').writeAsStringSync(
        jsonEncode({
          'crashes': [
            {
              'id': '1',
              'at': '2026-12-09T10:00:00.000Z',
              'source': 'native',
              'errorType': 'StateError',
              'message': 'from a newer kit',
              'stackTrace': '',
              'routeLocation': '/home',
              'timelineLines': <String>[],
            },
          ],
        }),
      );
      final store = DebugCrashStore(file: _crashFileIn(directory));
      await store.load();

      // Act
      DebugCrashReporter(
        store: store,
      ).record(DebugCrashSource.flutter, StateError('saved again'), null);
      await store.flush();

      // Assert
      final savedText = File(
        '${directory.path}/${DebugCrashStore.fileName}',
      ).readAsStringSync();
      expect(savedText, contains('saved again'));
    });

    test('should never count more unseen crashes than it keeps', () {
      // Arrange
      final store = DebugCrashStore(capacity: 2, file: _crashFileIn(directory));
      var now = DateTime(2026, 12, 9, 10);
      final reporter = DebugCrashReporter(store: store, clock: () => now);

      // Act
      for (final message in ['first', 'second', 'third']) {
        now = now.add(const Duration(minutes: 1));
        reporter.record(DebugCrashSource.flutter, StateError(message), null);
      }

      // Assert
      expect(store.crashes, hasLength(2));
      expect(store.unseenCount, 2);
    });
  });

  group('the redactor masks every credential field name', () {
    test('should mask a field named exactly passwd', () {
      // Arrange
      const redactor = SensitiveDataRedactor.standard;

      // Act
      final masked = redactor.redactValue({'passwd': 'hunter2'}) as Map;

      // Assert
      expect(masked['passwd'], SensitiveDataRedactor.redacted);
    });

    test('should mask the proxy and custom authorization headers', () {
      // Arrange
      const httpRedactor = DebugHttpRedactor();

      // Act
      final headers = httpRedactor.redactHeaders({
        'Proxy-Authorization': 'Basic dXNlcjpzZWNyZXQ=',
        'X-Authorization': 'Basic dXNlcjpzZWNyZXQ=',
      });

      // Assert
      expect(headers.values, everyElement(SensitiveDataRedactor.redacted));
    });
  });

  group('the capture never breaks the app request', () {
    test('should pass a response that sends Content-Length twice', () async {
      // Arrange
      final networkLog = DebugNetworkLog(capacity: 5);
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'))
        ..httpClientAdapter = _TwoContentLengthsAdapter()
        ..interceptors.add(
          DebugNetworkCaptureInterceptor(
            recorder: DebugNetworkRecorder.forTest(networkLog: networkLog),
          ),
        );

      // Act
      final response = await dio.get<Object?>('/v1/profile');

      // Assert
      expect(response.statusCode, 200);
      expect(networkLog.calls.single.statusCode, 200);
    });
  });

  group('the recorder masks with the redactor it was given', () {
    test('should mask an error text with the custom redactor', () {
      // Arrange
      final networkLog = DebugNetworkLog(capacity: 5);
      final recorder = DebugNetworkRecorder.forTest(
        networkLog: networkLog,
        httpRedactor: const DebugHttpRedactor(
          redactor: SensitiveDataRedactor(secretKeys: {'merchantcode'}),
        ),
      );
      final callId = recorder.start(
        method: 'GET',
        url: Uri.parse('https://api.example.com/v1/merchant'),
      );

      // Act
      recorder.complete(callId, error: 'refused merchantCode: 99812');

      // Assert
      expect(
        networkLog.calls.single.errorDescription,
        isNot(contains('99812')),
      );
    });
  });

  group('the setup command reads a lock file saved on Windows', () {
    test('should read the Riverpod version from a CRLF pubspec.lock', () {
      // Arrange
      const pubspec =
          'name: shop_app\ndependencies:\n  flutter_riverpod: any\n';
      const lock =
          'packages:\r\n'
          '  flutter_riverpod:\r\n'
          '    dependency: "direct main"\r\n'
          '    version: "2.6.1"\r\n';

      // Act
      final libraries = DebugKitAppLibraries.fromPubspec(
        pubspec,
        pubspecLock: lock,
      );

      // Assert
      expect(libraries.isRiverpod2, isTrue);
    });
  });

  group('attaching another navigator moves the bug button', () {
    tearDown(DebugPanelAttacher.removeBugButton);

    testWidgets('should show the button on the navigator attached last', (
      tester,
    ) async {
      // Arrange
      final firstNavigatorKey = GlobalKey<NavigatorState>();
      final secondNavigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          home: Row(
            children: [
              Expanded(child: _navigatorShowing('first', firstNavigatorKey)),
              Expanded(child: _navigatorShowing('second', secondNavigatorKey)),
            ],
          ),
        ),
      );
      DevScope.attach(firstNavigatorKey);
      await tester.pumpAndSettle();

      // Act
      DevScope.attach(secondNavigatorKey);
      await tester.pumpAndSettle();

      // Assert
      final bugButton = find.byIcon(Icons.bug_report_rounded);
      expect(
        find.descendant(
          of: find.byKey(secondNavigatorKey),
          matching: bugButton,
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byKey(firstNavigatorKey), matching: bugButton),
        findsNothing,
      );
    });
  });
}

Widget _navigatorShowing(String label, GlobalKey<NavigatorState> key) =>
    Navigator(
      key: key,
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        builder: (context) => Scaffold(body: Text(label)),
      ),
    );

class _TwoContentLengthsAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    '{"name": "Shop"}',
    200,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
      Headers.contentLengthHeader: ['16', '16'],
    },
  );

  @override
  void close({bool force = false}) {}
}
