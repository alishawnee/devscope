import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:devscope/src/timeline/debug_timeline_event.dart';
import 'package:flutter_test/flutter_test.dart';

// A file of its own: the defaults are built at most once per test isolate.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('asking whether a tool is hidden builds nothing', () {
    test('should not build the default config before configure', () {
      // Arrange

      // Act
      final isTimelineHidden = DebugKitRuntime.isHidden(
        DebugBuiltInModuleIds.timeline,
      );
      DebugTimeline.instance.record(DebugTimelineEventKind.lifecycle, 'step');
      final hasBuiltAfterChecks = DebugKitRuntime.hasBuiltDefaults;
      final config = DebugKitRuntime.config;

      // Assert
      expect(isTimelineHidden, isFalse);
      expect(config.hiddenModuleIds, isEmpty);
      expect(DebugTimeline.instance.events, hasLength(1));
      expect(hasBuiltAfterChecks, isFalse);
      expect(DebugKitRuntime.hasBuiltDefaults, isTrue);
    });
  });
}
