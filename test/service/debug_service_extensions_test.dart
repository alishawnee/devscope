import 'package:devscope/devscope.dart';
import 'package:devscope/src/service/debug_service_extensions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(DevScope.reset);

  group('the extensions keep their limit within 1 to 1000', () {
    for (final (limit, expected) in [
      ('-1', 1),
      ('0', 1),
      ('abc', 300),
      ('', 300),
      ('5000', 1000),
      ('20', 20),
    ]) {
      test('should read the limit "$limit" as $expected', () {
        // Arrange
        final parameters = {'limit': limit};

        // Act
        final kept = debugServiceExtensionLimit(parameters, defaultLimit: 300);

        // Assert
        expect(kept, expected);
      });
    }

    test('should use the default without a limit', () {
      // Arrange

      // Act
      final kept = debugServiceExtensionLimit(const {}, defaultLimit: 50);

      // Assert
      expect(kept, 50);
    });
  });

  group('the extensions answer a bad limit instead of failing', () {
    test('should give the last log line, masked, for limit -1', () {
      // Arrange
      final talker = Talker(settings: TalkerSettings(useConsoleLogs: false))
        ..info('first')
        ..info('pin: 1234');
      DevScope.configure(DevScopeConfig(talker: talker, opensOnShake: false));

      // Act
      final answer = debugLogsExtensionAnswer(const {'limit': '-1'});

      // Assert
      final lines = answer['lines']! as List<Object?>;
      expect(lines, hasLength(1));
      expect(lines.single, contains('pin: (redacted)'));
    });

    test('should answer the network with limit -1', () {
      // Arrange

      // Act
      Map<String, Object?> answer() =>
          debugNetworkExtensionAnswer(const {'limit': '-1'});

      // Assert
      expect(answer, returnsNormally);
    });
  });
}
