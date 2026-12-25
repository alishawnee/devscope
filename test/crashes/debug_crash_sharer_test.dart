import 'dart:io';

import 'package:devscope/src/crashes/debug_crash.dart';
import 'package:devscope/src/crashes/debug_crash_sharer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/fake_share_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeShareSheet shareSheet;

  setUp(() => shareSheet = FakeShareSheet.install());
  tearDown(() => shareSheet.uninstall());

  group('shareDebugCrash', () {
    test('should share the crash text as crash.txt', () async {
      // Arrange
      final crash = _crash();

      // Act
      await shareDebugCrash(crash);

      // Assert
      final arguments = shareSheet.sharedArguments.single;
      final path = (arguments['paths'] as List<Object?>).single! as String;
      expect(path, endsWith('/$debugCrashFileName'));
      expect(File(path).readAsStringSync(), crash.toText());
      expect(arguments['mimeTypes'], ['text/plain']);
    });

    test('should name the error type in the subject', () async {
      // Arrange
      final crash = _crash();

      // Act
      await shareDebugCrash(crash);

      // Assert
      expect(shareSheet.sharedArguments.single['subject'], 'Crash: StateError');
    });

    test('should anchor the share sheet to the given origin', () async {
      // Arrange
      const origin = Rect.fromLTWH(10, 20, 30, 40);

      // Act
      await shareDebugCrash(_crash(), sharePositionOrigin: origin);

      // Assert
      final arguments = shareSheet.sharedArguments.single;
      expect(arguments['originX'], 10);
      expect(arguments['originY'], 20);
      expect(arguments['originWidth'], 30);
      expect(arguments['originHeight'], 40);
    });

    test('should let a share sheet failure reach the caller', () async {
      // Arrange
      shareSheet.error = PlatformException(code: 'no_activity');

      // Act
      final sharing = shareDebugCrash(_crash());

      // Assert
      await expectLater(sharing, throwsA(isA<PlatformException>()));
    });
  });
}

DebugCrash _crash() => DebugCrash(
  id: 'crash-1',
  at: DateTime.utc(2026, 3, 1, 10),
  source: DebugCrashSource.flutter,
  errorType: 'StateError',
  message: 'Bad state: no element',
  stackTrace: '#0 main (package:app/main.dart:1)',
  routeLocation: '/accounts',
  timelineLines: const ['tap Transfer'],
);
