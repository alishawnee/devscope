import 'package:devscope/src/logs/debug_logs_screen.dart';
import 'package:devscope/src/logs/debug_masked_talker.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talker_flutter/talker_flutter.dart';

import '../utils/talker_finders.dart';
import '../utils/test_app.dart';

const String _bearerLine = 'Authorization: Bearer abc.def.ghi';
const String _pinLine = '{"pin":"1234"}';

Talker _talkerWithSecrets() {
  final talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
  talker
    ..info(_bearerLine)
    ..info(_pinLine);
  return talker;
}

void main() {
  group('the Logs tool shows the app Talker masked', () {
    testWidgets('should show logged secrets masked', (tester) async {
      // Arrange
      final talker = _talkerWithSecrets();

      // Act
      await tester.pumpWidget(TestApp(home: DebugLogsScreen(talker: talker)));
      await tester.pumpAndSettle();

      // Assert
      expect(find.textContaining('abc.def.ghi'), findsNothing);
      expect(find.textContaining('1234'), findsNothing);
      expect(find.textContaining('Bearer (redacted)'), findsOneWidget);
      expect(find.textContaining('"pin":"(redacted)"'), findsOneWidget);
    });

    testWidgets('should leave the app Talker history as it was', (
      tester,
    ) async {
      // Arrange
      final talker = _talkerWithSecrets();

      // Act
      await tester.pumpWidget(TestApp(home: DebugLogsScreen(talker: talker)));
      await tester.pumpAndSettle();

      // Assert
      expect(talker.history.map((data) => data.message), [
        _bearerLine,
        _pinLine,
      ]);
    });

    testWidgets('should mask a line logged after the screen opened', (
      tester,
    ) async {
      // Arrange
      final talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
      await tester.pumpWidget(TestApp(home: DebugLogsScreen(talker: talker)));
      await tester.pumpAndSettle();

      // Act
      talker.info('token=s3cr3t-value');
      await tester.pumpAndSettle();

      // Assert
      expect(find.textContaining('token=(redacted)'), findsOneWidget);
      expect(find.textContaining('s3cr3t'), findsNothing);
    });

    testWidgets('should mask the error text and keep its type', (tester) async {
      // Arrange
      final talker = Talker(settings: TalkerSettings(useConsoleLogs: false))
        ..error('Payment failed', StateError('pin=4321'));

      // Act
      await tester.pumpWidget(TestApp(home: DebugLogsScreen(talker: talker)));
      await tester.pumpAndSettle();

      // Assert
      expect(find.textContaining('4321'), findsNothing);
      expect(find.textContaining('StateError'), findsWidgets);
    });

    testWidgets('should copy a log line masked', (tester) async {
      // Arrange
      final copied = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          final arguments = call.arguments as Map<Object?, Object?>;
          copied.add(arguments['text']! as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final talker = Talker(settings: TalkerSettings(useConsoleLogs: false))
        ..info(_bearerLine);
      await tester.pumpWidget(TestApp(home: DebugLogsScreen(talker: talker)));
      await tester.pumpAndSettle();

      // Act
      await tester.tap(talkerCopyButton.first);
      await tester.pump();

      // Assert
      expect(copied, hasLength(1));
      expect(copied.single, contains('Bearer (redacted)'));
      expect(copied.single, isNot(contains('abc.def.ghi')));
    });

    testWidgets('should stop following the app Talker once closed', (
      tester,
    ) async {
      // Arrange
      final talker = _talkerWithSecrets();
      await tester.pumpWidget(TestApp(home: DebugLogsScreen(talker: talker)));
      await tester.pumpAndSettle();
      final shown = tester.widget<TalkerScreen>(find.byType(TalkerScreen));
      final shownCount = shown.talker.history.length;

      // Act
      await tester.pumpWidget(const SizedBox());
      talker.info('logged after closing');
      await tester.pump();

      // Assert
      expect(shown.talker.history, hasLength(shownCount));
    });
  });

  group('DebugMaskedTalker holds what copy and share export', () {
    test('should give only masked text for every line', () async {
      // Arrange
      final talker = _talkerWithSecrets();

      // Act
      final masked = DebugMaskedTalker(talker);
      final lines = masked.history.map((data) => data.generateTextMessage());
      final exported = lines.join('\n');
      await masked.dispose();

      // Assert
      expect(exported, contains('Bearer (redacted)'));
      expect(exported, isNot(contains('abc.def.ghi')));
      expect(exported, isNot(contains('1234')));
    });

    test('should keep the level, key and time of each line', () async {
      // Arrange
      final talker = Talker(settings: TalkerSettings(useConsoleLogs: false))
        ..warning('pin: 1234');
      final original = talker.history.single;

      // Act
      final masked = DebugMaskedTalker(talker);
      final copy = masked.history.single;
      await masked.dispose();

      // Assert
      expect(copy.logLevel, LogLevel.warning);
      expect(copy.key, original.key);
      expect(copy.time, original.time);
      expect(copy.message, 'pin: (redacted)');
    });

    test('should clean the app Talker history too', () async {
      // Arrange
      final talker = _talkerWithSecrets();
      final masked = DebugMaskedTalker(talker);

      // Act
      masked.cleanHistory();
      await masked.dispose();

      // Assert
      expect(masked.history, isEmpty);
      expect(talker.history, isEmpty);
    });
  });

  group('DebugMaskedTalker masks each line only when it is read', () {
    test('should mask nothing while it copies the history', () async {
      // Arrange
      final talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
      final lines = [
        for (var index = 0; index < 50; index++) _CountingLog('pin: $index'),
      ];
      lines.forEach(talker.logCustom);
      final textReadsBefore = _textReads(lines);

      // Act
      final masked = DebugMaskedTalker(talker);
      final textReadsAfterSeeding = _textReads(lines);
      final shown = masked.history.first.generateTextMessage();
      await masked.dispose();

      // Assert
      expect(masked.history, hasLength(50));
      expect(textReadsAfterSeeding, textReadsBefore);
      expect(_textReads(lines), textReadsBefore + 1);
      expect(shown, contains('pin: (redacted)'));
    });

    test('should keep only the masked start of a huge line', () async {
      // Arrange
      final talker = Talker(settings: TalkerSettings(useConsoleLogs: false))
        ..info('pin: 1234 ${'a' * SensitiveDataRedactor.maxTextChars}');

      // Act
      final masked = DebugMaskedTalker(talker);
      final message = masked.history.single.message!;
      final text = masked.history.single.generateTextMessage();
      await masked.dispose();

      // Assert
      expect(message, startsWith('pin: (redacted) '));
      expect(message, contains(SensitiveDataRedactor.truncatedMarker));
      expect(
        message.length,
        lessThan(SensitiveDataRedactor.keptPrefixChars + 100),
      );
      expect(text, isNot(contains('1234')));
      expect(
        text.length,
        lessThan(SensitiveDataRedactor.keptPrefixChars + 200),
      );
    });
  });
}

int _textReads(List<_CountingLog> lines) =>
    lines.fold(0, (sum, line) => sum + line.textReads);

/// A log that counts how often its full text is built.
class _CountingLog extends TalkerLog {
  _CountingLog(super.message);

  int textReads = 0;

  @override
  String generateTextMessage({
    TimeFormat timeFormat = TimeFormat.timeAndSeconds,
  }) {
    textReads++;
    return super.generateTextMessage(timeFormat: timeFormat);
  }
}
