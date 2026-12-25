import 'package:devscope/devscope.dart';
import 'package:devscope/src/logger/dev_default_talker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('buildDefaultTalker keeps a long, printed history', () {
    test('should keep five thousand lines', () {
      // Arrange

      // Act
      final talker = buildDefaultTalker();

      // Assert
      expect(talker.settings.maxHistoryItems, defaultTalkerHistoryItems);
      expect(defaultTalkerHistoryItems, 5000);
    });

    test('should be the Talker of a config built without one', () {
      // Arrange

      // Act
      final config = DevScopeConfig();

      // Assert
      expect(config.talker.settings.maxHistoryItems, defaultTalkerHistoryItems);
    });
  });
}
