import 'package:devscope/devscope.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_panel_snapshot.dart';
import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/navigation/debug_current_route.dart';
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:devscope/src/timeline/debug_timeline_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(DevScope.reset);

  group('DevScope.reset puts every holder back as before configure', () {
    test('should leave no state of a used kit behind', () {
      // Arrange
      final talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
      DevScope.configure(
        DevScopeConfig(
          talker: talker,
          featureFlags: const [
            DebugFeatureFlag(
              key: 'new-home',
              title: 'New home',
              defaultValue: false,
            ),
          ],
          // Not a built-in secret (as `merchantPin` is, by its `pin`
          // ending): masked only while the app rules are set.
          redaction: const DebugKitRedactionRules(
            extraSecretKeys: {'merchantRef'},
          ),
        ),
      );
      DebugNetworkRecorder.instance.start(
        method: 'GET',
        url: Uri.parse('https://api.example.com/v1/a'),
      );
      DebugFeatureFlags.instance.setOverride('new-home', true);
      DebugNetworkChaos.instance.setGlobalFault(DebugNetworkFault.offline);
      DebugTimeline.instance.record(DebugTimelineEventKind.tap, 'Pay');
      DebugStateLog.instance.recordValue(Object(), label: 'cart', value: 1);
      DebugUiOverrides.instance.setGridShown(true);
      DebugCurrentRoute.remember('/accounts');

      // Act
      DevScope.reset();

      // Assert
      expect(DebugKitRuntime.talker, isNot(same(talker)));
      expect(DebugNetworkLog.instance.calls, isEmpty);
      expect(DebugNetworkLog.instance.nextCallId(), 1);
      expect(DebugFeatureFlags.instance.flags, isEmpty);
      expect(DebugFeatureFlags.instance.hasOverrides, isFalse);
      expect(DebugNetworkChaos.instance.settings.isActive, isFalse);
      expect(DebugTimeline.instance.events, isEmpty);
      expect(DebugStateLog.instance.entries, isEmpty);
      expect(DebugUiOverrides.instance.isGridShown, isFalse);
      expect(DebugCurrentRoute.location, isNull);
      expect(DebugPanelState.isOpen.value, isFalse);
      expect(DebugPanelSnapshot.latest, isNull);
      expect(
        SensitiveDataRedactor.standard.isSecretKey('merchantRef'),
        isFalse,
      );
    });
  });
}
