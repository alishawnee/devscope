import 'package:devscope/devscope.dart';
import 'package:flutter_test/flutter_test.dart';

/// Configures the kit with a fresh, quiet Talker. Call from `setUpAll`: the
/// kit is reset after the file's last test, so the next file starts clean.
void initTestLogger() {
  TestWidgetsFlutterBinding.ensureInitialized();
  addTearDown(DevScope.reset);
  DevScope.configure(
    DevScopeConfig(
      talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
    ),
  );
}
