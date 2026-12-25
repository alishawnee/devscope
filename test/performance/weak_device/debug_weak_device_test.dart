import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/performance/debug_performance_module.dart';
import 'package:devscope/src/performance/weak_device/debug_weak_device.dart';
import 'package:devscope/src/performance/weak_device/debug_weak_device_screen.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/test_app.dart';

/// Takes [milliseconds] to build.
class _HeavyWidget extends StatelessWidget {
  const _HeavyWidget(this.milliseconds);

  final int milliseconds;

  @override
  Widget build(BuildContext context) {
    final stopwatch = Stopwatch()..start();
    while (stopwatch.elapsedMilliseconds < milliseconds) {}
    return const SizedBox.shrink();
  }
}

class _MemoryObserver with WidgetsBindingObserver {
  int warningCount = 0;

  @override
  void didHaveMemoryPressure() => warningCount++;
}

void main() {
  late DebugWeakDevice weakDevice;
  late int ownImageMemory;

  setUp(() {
    weakDevice = DebugWeakDevice();
    TestWidgetsFlutterBinding.ensureInitialized();
    ownImageMemory = imageCache.maximumSizeBytes;
  });

  tearDown(() {
    weakDevice.reset();
    imageCache.maximumSizeBytes = ownImageMemory;
    DebugPanelState.reset();
  });

  group('DebugWeakDevice slows the frames down', () {
    testWidgets('should keep a frame for as many times its own work', (
      tester,
    ) async {
      // Arrange
      weakDevice.setSlowdown(4);
      final stopwatch = Stopwatch()..start();

      // Act
      await tester.pumpWidget(const _HeavyWidget(10));

      // Assert
      expect(stopwatch.elapsedMilliseconds, greaterThanOrEqualTo(40));
      expect(weakDevice.lastAddedTime.inMilliseconds, greaterThanOrEqualTo(30));
      weakDevice.reset();
    });

    testWidgets('should add at most a second to a frame', (tester) async {
      // Arrange
      weakDevice.setSlowdown(6);

      // Act
      await tester.pumpWidget(const _HeavyWidget(250));

      // Assert
      expect(weakDevice.lastAddedTime, DebugWeakDevice.maxAddedTime);
      weakDevice.reset();
    });

    testWidgets('should leave the panel quick', (tester) async {
      // Arrange
      DebugPanelState.isOpen.value = true;
      weakDevice.setSlowdown(4);

      // Act
      await tester.pumpWidget(const _HeavyWidget(10));

      // Assert
      expect(weakDevice.lastAddedTime, Duration.zero);
      weakDevice.reset();
    });

    testWidgets('should ask for no frame itself', (tester) async {
      // Arrange
      await tester.pumpWidget(const SizedBox.shrink());

      // Act
      weakDevice.setSlowdown(2);
      final asksAtFirst = tester.binding.hasScheduledFrame;
      await tester.pumpWidget(const _HeavyWidget(1));

      // Assert
      expect(asksAtFirst, isFalse);
      expect(tester.binding.hasScheduledFrame, isFalse);
      weakDevice.reset();
    });

    testWidgets('should leave nothing behind once off', (tester) async {
      // Arrange
      weakDevice.setSlowdown(4);
      await tester.pumpWidget(const _HeavyWidget(5));

      // Act
      weakDevice.setSlowdown(1);
      final addedBefore = weakDevice.lastAddedTime;
      await tester.pumpWidget(const _HeavyWidget(20));

      // Assert: the later frame was not even looked at.
      expect(weakDevice.lastAddedTime, addedBefore);
      expect(SchedulerBinding.instance.transientCallbackCount, 0);
      expect(weakDevice.isActive, isFalse);
    });

    testWidgets('should work with the screen reader on', (tester) async {
      // Arrange
      final semantics = tester.ensureSemantics();
      weakDevice.setSlowdown(2);

      // Act
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Text('Hello'),
        ),
      );

      // Assert
      expect(tester.takeException(), isNull);
      weakDevice.reset();
      semantics.dispose();
    });
  });

  group('DebugWeakDevice gives images little memory', () {
    test('should lower the image cache, then give it back', () {
      // Arrange
      imageCache.maximumSizeBytes = 100 << 20;

      // Act
      weakDevice.setLittleImageMemory(true);
      final lowered = imageCache.maximumSizeBytes;
      weakDevice.setLittleImageMemory(false);

      // Assert
      expect(lowered, DebugWeakDevice.littleImageMemoryBytes);
      expect(imageCache.maximumSizeBytes, 100 << 20);
    });

    test('should not raise a smaller cache of the app', () {
      // Arrange
      imageCache.maximumSizeBytes = 10 << 20;

      // Act
      weakDevice.setLittleImageMemory(true);

      // Assert
      expect(imageCache.maximumSizeBytes, 10 << 20);
    });

    test('should keep a size the app set meanwhile', () {
      // Arrange
      weakDevice.setLittleImageMemory(true);
      imageCache.maximumSizeBytes = 60 << 20;

      // Act
      weakDevice.setLittleImageMemory(false);

      // Assert
      expect(imageCache.maximumSizeBytes, 60 << 20);
    });
  });

  test('should say On on the tile only while it is on', () {
    // Arrange
    const module = DebugPerformanceModule();
    addTearDown(DebugWeakDevice.instance.reset);
    final labelOff = module.statusLabel;

    // Act
    DebugWeakDevice.instance.setLittleImageMemory(true);

    // Assert
    expect(labelOff, isNull);
    expect(module.statusLabel, 'On');
    expect(module.statusListenable, DebugWeakDevice.instance);
  });

  group('DebugWeakDeviceScreen', () {
    Future<void> pumpScreen(WidgetTester tester) => tester.pumpWidget(
      TestApp(home: DebugWeakDeviceScreen(weakDevice: weakDevice)),
    );

    testWidgets('should set the speed, and turn it all off', (tester) async {
      // Arrange
      await pumpScreen(tester);

      // Act
      await tester.tap(find.text('4x slower'));
      await tester.pump();
      final chosen = weakDevice.slowdown;
      await tester.tap(find.byTooltip('Turn everything off'));
      await tester.pumpAndSettle();

      // Assert
      expect(chosen, 4);
      expect(weakDevice.isActive, isFalse);
    });

    testWidgets('should send the app a low memory warning', (tester) async {
      // Arrange
      final observer = _MemoryObserver();
      WidgetsBinding.instance.addObserver(observer);
      addTearDown(() => WidgetsBinding.instance.removeObserver(observer));
      await pumpScreen(tester);

      // Act
      await tester.ensureVisible(find.text('Send it now'));
      await tester.tap(find.text('Send it now'));
      await tester.pump();

      // Assert
      expect(observer.warningCount, 1);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
    });
  });
}
