import 'dart:async';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DebugNotificationLog log;

  setUp(() => log = DebugNotificationLog());
  tearDown(() {
    DebugKitRuntime.isEnabledOverride = null;
    DebugKitRuntime.reset();
    DebugTimeline.instance.clear();
  });

  test('should keep a notification masked, with its link as received', () {
    // Arrange
    const link = 'myapp://reset?token=abc123';

    // Act
    log.record(
      title: 'Your code',
      body: 'otp: 482913',
      data: {'deep_link': link, 'pin': '4821', 'screen': 'reset'},
    );

    // Assert
    final notification = log.newestFirst.single;
    expect(notification.title, 'Your code');
    expect(notification.body, isNot(contains('482913')));
    expect('${notification.data}', isNot(contains('abc123')));
    expect('${notification.data}', isNot(contains('4821')));
    expect('${notification.data}', contains('screen: reset'));
    expect('${notification.link}', link);
  });

  test('should mask the password of a link in the data', () {
    // Arrange

    // Act
    log.record(data: {'link': 'myapp://ali:hunter2@orders/5'});

    // Assert
    final notification = log.newestFirst.single;
    expect('${notification.data}', isNot(contains('hunter2')));
    expect('${notification.link}', contains('hunter2'));
  });

  test('should list a message once and mark it when it is tapped', () {
    // Arrange
    log.record(id: 'm1', title: 'Order shipped');

    // Act
    log
      ..record(id: 'm1', title: 'Order shipped', isTapped: true)
      ..record(id: 'm1', title: 'Order shipped')
      ..record(id: 'm2', title: 'Opened the app', isTapped: true);

    // Assert
    expect(
      [for (final item in log.newestFirst) (item.id, item.wasTapped)],
      [('m2', true), ('m1', true)],
    );
    expect(
      [for (final step in DebugTimeline.instance.events) step.title],
      ['Notification received', 'Notification tapped', 'Notification tapped'],
    );
  });

  test('should put no text of it on the timeline', () {
    // Arrange

    // Act
    log.record(title: 'Ali sent you money');

    // Assert
    final step = DebugTimeline.instance.events.single;
    expect(step.title, 'Notification received');
    expect(step.detail, isNull);
  });

  test('should keep the last ones only, newest first', () {
    // Arrange

    // Act
    for (var index = 0; index <= DebugNotificationLog.capacity; index++) {
      log.record(title: 'Number $index');
    }

    // Assert
    expect(log.length, DebugNotificationLog.capacity);
    expect(log.newestFirst.first.title, 'Number 50');
    expect(log.newestFirst.last.title, 'Number 1');
  });

  group('sendTest hands a test notification to the app', () {
    late Talker talker;

    void use(FutureOr<void> Function(DebugTestNotification)? handler) {
      talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
      DebugKitRuntime.use(
        DevScopeConfig(talker: talker, onTestNotification: handler),
      );
    }

    test(
      'should hand it over unmasked and list it masked, as a test',
      () async {
        // Arrange
        final handled = <DebugTestNotification>[];
        use(handled.add);

        // Act
        await log.sendTest(
          const DebugTestNotification(
            title: 'Order shipped',
            data: {'link': 'myapp://orders/5', 'pin': '4821'},
            isTapped: true,
          ),
        );

        // Assert
        expect(handled.single.data['pin'], '4821');
        expect(handled.single.isTapped, isTrue);
        final listed = log.newestFirst.single;
        expect(listed.isTest, isTrue);
        expect(listed.wasTapped, isTrue);
        expect('${listed.link}', 'myapp://orders/5');
        expect('${listed.data}', isNot(contains('4821')));
        expect(
          DebugTimeline.instance.events.single.title,
          'Test notification tapped',
        );
      },
    );

    test('should stay one entry when the app records it too', () async {
      // Arrange
      use(
        (notification) =>
            log.record(id: notification.id, title: notification.title),
      );

      // Act
      await log.sendTest(const DebugTestNotification(title: 'First'));
      await log.sendTest(const DebugTestNotification(title: 'Second'));

      // Assert
      expect(
        [for (final item in log.newestFirst) (item.title, item.isTest)],
        [('Second', true), ('First', true)],
      );
    });

    test('should log and keep why the app could not handle it', () async {
      // Arrange
      use((notification) => throw StateError('no handler for it'));

      // Act
      await log.sendTest(const DebugTestNotification(title: 'Order'));

      // Assert
      expect(log.newestFirst.single.error, contains('no handler for it'));
      expect(
        talker.history.map((entry) => entry.message),
        contains(contains('could not handle a test notification')),
      );
    });

    test('should do nothing without a handler', () async {
      // Arrange
      use(null);

      // Act
      await log.sendTest(const DebugTestNotification(title: 'Order'));

      // Assert
      expect(log.newestFirst, isEmpty);
    });
  });

  test('should record nothing with the kit off or the tool hidden', () {
    // Arrange
    DebugKitRuntime.isEnabledOverride = false;

    // Act
    log.record(title: 'Kit off');
    DebugKitRuntime.isEnabledOverride = null;
    DebugKitRuntime.use(
      DevScopeConfig(
        talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
        hiddenModuleIds: {DebugBuiltInModuleIds.deepLinks},
      ),
    );
    log.record(title: 'Tool hidden');

    // Assert
    expect(log.newestFirst, isEmpty);
  });
}
