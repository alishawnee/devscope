import 'package:devscope/devscope.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    DebugKitRuntime.isEnabledOverride = null;
    DevScope.reset();
  });

  group('the kit off gives a Talker that is switched off', () {
    test('should keep no history of an unguarded log', () {
      // Arrange
      DebugKitRuntime.isEnabledOverride = false;

      // Act
      DevScope.talker.info('Signed in as user@example.com');
      DevScope.talker.error('Payment failed', StateError('declined'));

      // Assert
      expect(DevScope.talker.history, isEmpty);
    });

    test('should print nothing and emit nothing', () async {
      // Arrange
      DebugKitRuntime.isEnabledOverride = false;
      final talker = DevScope.talker;
      final emitted = <Object>[];
      final subscription = talker.stream.listen(emitted.add);

      // Act
      talker.warning('token=abc');
      await Future<void>.delayed(Duration.zero);
      await subscription.cancel();

      // Assert
      expect(talker.settings.enabled, isFalse);
      expect(talker.settings.useConsoleLogs, isFalse);
      expect(talker.settings.useHistory, isFalse);
      expect(emitted, isEmpty);
    });

    // isEnabledOverride turns off only what DebugKitRuntime gives (config,
    // Talker); configure still starts its recorders. This is not a release
    // build, where DebugKit.isEnabled is a false constant and configure
    // returns at once.
    test('should give the switched-off Talker after configure', () {
      // Arrange
      DebugKitRuntime.isEnabledOverride = false;
      final appTalker = Talker(settings: TalkerSettings(useConsoleLogs: false));

      // Act
      DevScope.configure(DevScopeConfig(talker: appTalker));

      // Assert
      expect(DevScope.talker, isNot(same(appTalker)));
      expect(DevScope.talker.settings.enabled, isFalse);
    });
  });

  group('the kit on keeps the app Talker', () {
    test('should use the app Talker given to configure', () {
      // Arrange
      final appTalker = Talker(settings: TalkerSettings(useConsoleLogs: false));

      // Act
      DevScope.configure(DevScopeConfig(talker: appTalker));
      DevScope.talker.info('hello');

      // Assert
      expect(DevScope.talker, same(appTalker));
      expect(appTalker.history, hasLength(1));
    });
  });
}
