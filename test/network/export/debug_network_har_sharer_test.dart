import 'dart:convert';
import 'dart:io';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/network/export/debug_network_har_sharer.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/fake_share_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeShareSheet shareSheet;
  late Talker talker;

  setUp(() {
    shareSheet = FakeShareSheet.install();
    talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
    DevScope.configure(DevScopeConfig(talker: talker, opensOnShake: false));
  });
  tearDown(() {
    shareSheet.uninstall();
    DevScope.reset();
  });

  group('shareDebugNetworkHar', () {
    test('should share the calls as network.har JSON', () async {
      // Arrange
      final calls = [_call()];

      // Act
      await shareDebugNetworkHar(calls);

      // Assert
      final arguments = shareSheet.sharedArguments.single;
      final path = (arguments['paths'] as List<Object?>).single! as String;
      expect(path, endsWith('/$debugNetworkHarFileName'));
      final har =
          jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
      final entries =
          (har['log'] as Map<String, dynamic>)['entries'] as List<dynamic>;
      final request =
          (entries.single as Map<String, dynamic>)['request']
              as Map<String, dynamic>;
      expect(request['url'], 'https://api.example.com/v1/profile');
    });

    test('should anchor the share sheet to the given origin', () async {
      // Arrange
      const origin = Rect.fromLTWH(10, 20, 30, 40);

      // Act
      await shareDebugNetworkHar([_call()], sharePositionOrigin: origin);

      // Assert
      final arguments = shareSheet.sharedArguments.single;
      expect(arguments['originX'], 10);
      expect(arguments['originY'], 20);
      expect(arguments['originWidth'], 30);
      expect(arguments['originHeight'], 40);
    });

    test('should still share a file when there are no calls', () async {
      // Arrange

      // Act
      await shareDebugNetworkHar(const []);

      // Assert
      final path =
          (shareSheet.sharedArguments.single['paths'] as List<Object?>).single!
              as String;
      final har =
          jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
      expect((har['log'] as Map<String, dynamic>)['entries'], isEmpty);
    });
  });

  group('shareDebugNetworkHarFrom', () {
    testWidgets('should share without a toast when the sheet opens', (
      tester,
    ) async {
      // Arrange
      final context = await _pumpScreen(tester);

      // Act
      await tester.runAsync(() => shareDebugNetworkHarFrom(context, [_call()]));
      await tester.pump();

      // Assert
      expect(shareSheet.sharedArguments, hasLength(1));
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('should log and toast a failure instead of throwing', (
      tester,
    ) async {
      // Arrange
      shareSheet.error = PlatformException(code: 'no_activity');
      final context = await _pumpScreen(tester);

      // Act
      await tester.runAsync(() => shareDebugNetworkHarFrom(context, [_call()]));
      await tester.pump();

      // Assert
      expect(find.text('The network log could not be shared'), findsOneWidget);
      expect(
        talker.history.map((data) => data.message),
        contains('The network log could not be shared'),
      );
    });
  });
}

Future<BuildContext> _pumpScreen(WidgetTester tester) async {
  await tester.pumpWidget(
    const MaterialApp(home: Scaffold(body: Text('network'))),
  );
  return tester.element(find.text('network'));
}

DebugNetworkCall _call() => DebugNetworkCall(
  id: 1,
  method: 'GET',
  url: 'https://api.example.com/v1/profile',
  requestHeaders: const {'accept': 'application/json'},
  requestBody: null,
  startedAt: DateTime.utc(2026, 3, 1, 10),
  statusCode: 200,
  responseBody: const {'name': 'Sara'},
  duration: const Duration(milliseconds: 120),
);
