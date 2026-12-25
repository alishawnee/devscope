// Only the kit's public library: an app logs without importing talker_flutter.
import 'package:devscope/devscope.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('the kit exports the Talker an app logs to', () {
    test('should let an app build its own Talker and log to it', () {
      // Arrange
      final talker = Talker(
        settings: TalkerSettings(useConsoleLogs: false, maxHistoryItems: 10),
      );

      // Act
      talker.logCustom(TalkerLog('app message', logLevel: LogLevel.info));

      // Assert
      expect(talker.history.single.message, 'app message');
    });

    test('should let an app observe its routes with the same Talker', () {
      // Arrange
      final talker = Talker(settings: TalkerSettings(useConsoleLogs: false));

      // Act
      final NavigatorObserver observer = TalkerRouteObserver(talker);

      // Assert
      expect(observer, isA<TalkerRouteObserver>());
    });
  });
}
