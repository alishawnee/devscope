import 'package:devscope/devscope.dart';
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/service/debug_service_extensions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(DevScope.reset);

  group('ext.devscope.logs answers the newest lines, masked', () {
    test('should keep the last lines in order and mask them', () {
      // Arrange
      final talker = Talker(settings: TalkerSettings(useConsoleLogs: false))
        ..info('one')
        ..info('two')
        ..info('password=hunter2');
      DevScope.configure(DevScopeConfig(talker: talker, opensOnShake: false));

      // Act
      final answer = debugLogsExtensionAnswer(const {'limit': '2'});

      // Assert
      final lines = answer['lines']! as List<Object?>;
      expect(lines, hasLength(2));
      expect(lines.first, contains('two'));
      expect(lines.last, contains('password=(redacted)'));
      expect(lines.last, isNot(contains('hunter2')));
    });
  });

  group('ext.devscope.network answers the newest calls', () {
    test('should keep the last calls, oldest first, as a HAR', () {
      // Arrange
      final log = DebugNetworkLog.instance;
      final startedAt = DateTime.utc(2026, 12, 22, 9);
      for (final (index, path) in ['a', 'b', 'c'].indexed) {
        log.recordStarted(
          DebugNetworkCall(
            id: log.nextCallId(),
            method: 'GET',
            url: 'https://api.example.com/v1/$path',
            requestHeaders: const {},
            requestBody: null,
            startedAt: startedAt.add(Duration(minutes: index)),
          ),
        );
      }

      // Act
      final answer = debugNetworkExtensionAnswer(const {'limit': '2'});

      // Assert
      final entries = (answer['log']! as Map)['entries'] as List;
      final urls = [
        for (final entry in entries) ((entry as Map)['request'] as Map)['url'],
      ];
      expect(urls, [
        'https://api.example.com/v1/b',
        'https://api.example.com/v1/c',
      ]);
    });
  });

  group('the extensions are registered once', () {
    test('should register again without failing', () {
      // Arrange
      registerDebugServiceExtensions();

      // Act
      const registerAgain = registerDebugServiceExtensions;

      // Assert
      expect(registerAgain, returnsNormally);
    });
  });
}
