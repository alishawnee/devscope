import 'package:devscope/devscope.dart';
import 'package:devscope/src/qa/debug_qa_build.dart';
import 'package:devscope/src/service/debug_service_extensions.dart';
import 'package:flutter_test/flutter_test.dart';

// Its own file: the extensions are registered once per isolate.
// DebugKit.isEnabled is a compile-time constant, on in tests: these run
// unless `flutter test --dart-define=DEBUG_KIT=false`.
void main() =>
    group('QA builds and the VM service', _tests, skip: !DebugKit.isEnabled);

void _tests() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    DebugQaBuild.resetOverrides();
    DevScope.reset();
  });

  test('a QA build should not register the VM service extensions', () {
    // Arrange
    DebugQaBuild.isQaBuildOverride = true;
    DebugQaBuild.clockOverride = () => DateTime(2027, 1, 10);
    DebugQaBuild.expiresOverride = '2027-01-20';

    // Act
    DevScope.configure(
      DevScopeConfig(
        talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
        opensOnShake: false,
        qaAccess: DevScopeQaAccess.pin(DevScopeQaAccess.sha256Hex('1')),
      ),
    );
    registerDebugServiceExtensions();

    // Assert
    expect(areDebugServiceExtensionsRegistered, isFalse);
  });
}
