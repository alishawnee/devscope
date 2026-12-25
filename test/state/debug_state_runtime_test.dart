import 'package:devscope/devscope.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DebugStateLog stateLog;

  setUp(() => stateLog = DebugStateLog());

  tearDown(() {
    DebugKitRuntime.isEnabledOverride = null;
    DebugKitRuntime.reset();
    DebugStateLog.instance.clear();
  });

  // Only the configuration `DevScope.configure` hands to the runtime; no
  // recorder, shake or crash handler is started.
  void hideStateTool() => DebugKitRuntime.use(
    DevScopeConfig(
      talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
      hiddenModuleIds: {DebugBuiltInModuleIds.state},
    ),
  );

  group('the State tool records nothing with the kit off at run time', () {
    test('should record no value, error or disposal', () {
      // Arrange
      final cartKey = Object();
      stateLog.recordValue(cartKey, label: 'CartBloc', value: 'empty');
      DebugKitRuntime.isEnabledOverride = false;

      // Act
      stateLog.recordValue(cartKey, label: 'CartBloc', value: '2 items');
      stateLog.recordError(Object(), label: 'profile', error: 'failed');
      stateLog.recordDisposed(cartKey);

      // Assert
      expect(stateLog.entries, hasLength(1));
      expect(stateLog.entries.single.latest!.summary, 'empty');
      expect(stateLog.entries.single.status, DebugStateStatus.data);
    });

    test('should not follow a notifier given to watch', () {
      // Arrange
      DebugKitRuntime.isEnabledOverride = false;
      final counter = ValueNotifier<int>(0);
      addTearDown(counter.dispose);

      // Act
      final stopWatching = stateLog.watch(counter, label: 'counter');
      counter.value = 1;
      stopWatching();

      // Assert
      expect(stateLog.entries, isEmpty);
    });

    testWidgets('should not record a screen with DebugStateTracking', (
      tester,
    ) async {
      // Arrange
      DebugKitRuntime.isEnabledOverride = false;
      await tester.pumpWidget(const MaterialApp(home: _CheckoutScreen()));

      // Act
      await tester.tap(find.text('Add'));
      await tester.pump();

      // Assert
      expect(DebugStateLog.instance.entries, isEmpty);
    });
  });

  group('the State tool records nothing when it is hidden', () {
    test('should record no value', () {
      // Arrange
      hideStateTool();

      // Act
      stateLog.recordValue(Object(), label: 'CartBloc', value: 'empty');
      stateLog.recordError(Object(), label: 'profile', error: 'failed');

      // Assert
      expect(DebugStateLog.isRecording, isFalse);
      expect(stateLog.entries, isEmpty);
    });

    test('should not follow a notifier given to watch', () {
      // Arrange
      hideStateTool();
      final counter = ValueNotifier<int>(0);
      addTearDown(counter.dispose);

      // Act
      stateLog.watch(counter, label: 'counter');
      counter.value = 1;

      // Assert
      expect(stateLog.entries, isEmpty);
    });

    testWidgets('should not record a screen with DebugStateTracking', (
      tester,
    ) async {
      // Arrange
      hideStateTool();
      await tester.pumpWidget(const MaterialApp(home: _CheckoutScreen()));

      // Act
      await tester.tap(find.text('Add'));
      await tester.pump();

      // Assert
      expect(DebugStateLog.instance.entries, isEmpty);
    });

    test('should record again once the tool is shown', () {
      // Arrange
      hideStateTool();
      DebugKitRuntime.reset();

      // Act
      stateLog.recordValue(Object(), label: 'CartBloc', value: 'empty');

      // Assert
      expect(DebugStateLog.isRecording, isTrue);
      expect(stateLog.entries, hasLength(1));
    });
  });
}

class _CheckoutScreen extends StatefulWidget {
  const _CheckoutScreen();

  @override
  State<_CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<_CheckoutScreen>
    with DebugStateTracking {
  int itemCount = 0;

  @override
  Object? get debugStateValue => 'items: $itemCount';

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => setState(() => itemCount++),
    child: const Text('Add'),
  );
}
