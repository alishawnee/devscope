import 'package:devscope/devscope.dart';
import 'package:devscope/src/app_version/debug_app_version.dart'
    show debugIsVersion, debugVersionChoices;
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void configure({Set<String> hiddenModuleIds = const {}}) =>
      DevScope.configure(
        DevScopeConfig(
          talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
          opensOnShake: false,
          usesDebugAppVersion: true,
          hiddenModuleIds: hiddenModuleIds,
        ),
      );

  tearDown(() {
    DebugKitRuntime.isEnabledOverride = null;
    DevScope.reset();
  });

  group('DebugAppVersion gives the app its version', () {
    test('should give the chosen one, then the installed one again', () {
      // Arrange
      configure();
      var changes = 0;
      void countChange() => changes++;
      DebugAppVersion.instance.addListener(countChange);
      addTearDown(() => DebugAppVersion.instance.removeListener(countChange));

      // Act
      final before = DebugAppVersion.of('3.2.1');
      DebugAppVersion.instance
        ..pretend('1.0.0')
        ..pretend('1.0.0');
      final pretended = DebugAppVersion.of('3.2.1');
      DebugAppVersion.instance.reset();

      // Assert
      expect(before, '3.2.1');
      expect(pretended, '1.0.0');
      expect(DebugAppVersion.of('3.2.1'), '3.2.1');
      expect(DebugAppVersion.instance.installed, '3.2.1');
      expect(changes, 2);
      expect(
        [for (final step in DebugTimeline.instance.events) step.title],
        containsAllInOrder([
          'App version shown to the app: 1.0.0',
          'App version back to the installed one',
        ]),
      );
    });

    test('should give the installed one with the tool hidden', () {
      // Arrange
      configure(hiddenModuleIds: {'app-version'});

      // Act
      DebugAppVersion.instance.pretend('1.0.0');

      // Assert
      expect(DebugAppVersion.of('3.2.1'), '3.2.1');
    });

    test('should give the installed one with the kit off', () {
      // Arrange
      configure();
      DebugAppVersion.instance.pretend('1.0.0');

      // Act
      DebugKitRuntime.isEnabledOverride = false;

      // Assert
      expect(DebugAppVersion.of('3.2.1'), '3.2.1');
    });

    test('should be the installed one again after a reset of the kit', () {
      // Arrange
      configure();
      DebugAppVersion.instance.pretend('1.0.0');

      // Act
      DevScope.reset();

      // Assert
      expect(DebugAppVersion.instance.pretended, isNull);
    });
  });

  group('debugVersionChoices offers versions to try', () {
    for (final (installed, expected) in [
      ('3.2.1', ['0.0.1', '3.2.0', '4.0.0']),
      ('3.0.0', ['0.0.1', '2.0.0', '4.0.0']),
      ('3.2.1-dev+12', ['0.0.1', '3.2.0', '4.0.0']),
      ('412', ['1', '411', '413']),
      ('0.0.1', ['0.0.0', '1.0.0']),
      ('0.0.2', ['0.0.1', '1.0.0']),
      ('1.0', ['0.1', '0.0', '2.0']),
      ('dev', <String>[]),
    ]) {
      test('should offer $expected next to $installed', () {
        expect(debugVersionChoices(installed).values, expected);
      });
    }
  });

  test('debugIsVersion should tell a version from another text', () {
    for (final version in ['1.0.0', '412', '2.3.0-dev+12']) {
      expect(debugIsVersion(version), isTrue, reason: version);
    }
    for (final text in ['', 'v1', '1.0 beta', 'latest']) {
      expect(debugIsVersion(text), isFalse, reason: text);
    }
  });
}
