import 'package:devscope/devscope.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(DevScope.reset);

  Talker quietTalker() =>
      Talker(settings: TalkerSettings(useConsoleLogs: false));

  group('DevScope.configure adds its redaction to the app rules', () {
    test('should keep the rules set before when redaction is not set', () {
      // Arrange
      SensitiveDataRedactor.configureAppRules(
        extraSecretKeys: const {'merchantRef'},
        phonePatterns: [SensitiveDataRedactor.iraqiMobilePattern],
      );

      // Act
      DevScope.configure(DevScopeConfig(talker: quietTalker()));

      // Assert
      const redactor = SensitiveDataRedactor.standard;
      expect(redactor.isSecretKey('merchantRef'), isTrue);
      expect(redactor.redactText('to 07701234567'), 'to ****4567');
    });

    test('should merge its field names with the ones set before', () {
      // Arrange
      SensitiveDataRedactor.configureAppRules(
        extraSecretKeys: const {'merchantRef'},
        extraPartialKeys: const {'walletId'},
      );

      // Act
      DevScope.configure(
        DevScopeConfig(
          talker: quietTalker(),
          redaction: const DebugKitRedactionRules(
            extraSecretKeys: {'terminalCode'},
            extraPartialKeys: {'cardAlias'},
          ),
        ),
      );

      // Assert
      const redactor = SensitiveDataRedactor.standard;
      expect(redactor.isSecretKey('merchantRef'), isTrue);
      expect(redactor.isSecretKey('terminalCode'), isTrue);
      expect(redactor.isPartialKey('walletId'), isTrue);
      expect(redactor.isPartialKey('cardAlias'), isTrue);
    });

    test('should replace the phone formats only when it sets some', () {
      // Arrange
      SensitiveDataRedactor.configureAppRules(
        phonePatterns: [SensitiveDataRedactor.iraqiMobilePattern],
      );

      // Act
      DevScope.configure(
        DevScopeConfig(
          talker: quietTalker(),
          redaction: DebugKitRedactionRules(
            phonePatterns: [SensitiveDataRedactor.internationalPhonePattern],
          ),
        ),
      );

      // Assert
      expect(SensitiveDataRedactor.phonePatterns, [
        SensitiveDataRedactor.internationalPhonePattern,
      ]);
    });
  });
}
