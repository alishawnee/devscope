import 'package:devscope/devscope.dart';
import 'package:devscope/src/qa/debug_qa_build.dart';
import 'package:devscope/src/qa/debug_qa_lock.dart';
import 'package:devscope/src/qa/debug_qa_policy.dart';
import 'package:flutter_test/flutter_test.dart';

// DebugKit.isEnabled is a compile-time constant, on in tests: these run
// unless `flutter test --dart-define=DEBUG_KIT=false`.
void main() => group('QA builds', _tests, skip: !DebugKit.isEnabled);

void _tests() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DateTime now;

  setUp(() {
    now = DateTime(2027, 1, 10, 12);
    DebugQaBuild.clockOverride = () => now;
  });

  tearDown(() {
    DebugQaBuild.resetOverrides();
    DevScope.reset();
  });

  const pin = '483920';
  final access = DevScopeQaAccess.pin(DevScopeQaAccess.sha256Hex(pin));

  group('the constants keep a test (debug) build as it was', () {
    test('should not be a QA build, with the kit on', () {
      // Arrange

      // Act
      const isQaBuild = DebugKit.isQaBuild;
      const isEnabled = DebugKit.isEnabled;

      // Assert
      expect(isQaBuild, isFalse);
      expect(isEnabled, isTrue);
      expect(DebugKit.qaExpires, isNull);
      expect(DebugQaBuild.isQaBuild, isFalse);
      expect(DebugQaBuild.expiry, DebugQaExpiry.notQaBuild);
    });

    test('should name the defines and the marker', () {
      // Arrange

      // Act

      // Assert
      expect(DebugKit.qaBuildFlag, 'DEVSCOPE_QA_BUILD');
      expect(DebugKit.qaExpiresFlag, 'DEVSCOPE_QA_EXPIRES');
      expect(DebugKit.qaMaxDaysFlag, 'DEVSCOPE_QA_MAX_DAYS');
      expect(DebugKit.qaBuildMarker, 'devscope QA build');
    });
  });

  group('the expiry of a QA build', () {
    setUp(() => DebugQaBuild.isQaBuildOverride = true);

    for (final (raw, expected) in [
      ('', DebugQaExpiry.missing),
      ('soon', DebugQaExpiry.invalid),
      ('2027-1-20', DebugQaExpiry.invalid),
      ('2027-02-30', DebugQaExpiry.invalid),
      ('2027-01-09', DebugQaExpiry.expired),
      ('2027-01-10', DebugQaExpiry.valid),
      ('2027-03-11', DebugQaExpiry.valid),
      ('2027-03-12', DebugQaExpiry.tooFarAhead),
      ('2099-12-31', DebugQaExpiry.tooFarAhead),
    ]) {
      test('should read "$raw" as ${expected.name} on 2027-01-10', () {
        // Arrange
        DebugQaBuild.expiresOverride = raw;

        // Act
        final expiry = DebugQaBuild.expiry;

        // Assert
        expect(expiry, expected);
        expect(
          DebugQaBuild.expiryProblem,
          expected == DebugQaExpiry.valid ? isNull : isNotNull,
        );
      });
    }

    test('should allow more days ahead with a larger cap', () {
      // Arrange
      DebugQaBuild.expiresOverride = '2027-04-10';
      DebugQaBuild.maxDaysOverride = 90;

      // Act
      final expiry = DebugQaBuild.expiry;

      // Assert
      expect(expiry, DebugQaExpiry.valid);
    });

    test('should never allow more than 90 days ahead', () {
      // Arrange
      DebugQaBuild.expiresOverride = '2027-04-11';
      DebugQaBuild.maxDaysOverride = 365;

      // Act
      final expiry = DebugQaBuild.expiry;

      // Assert
      expect(DebugQaBuild.maxDays, 90);
      expect(expiry, DebugQaExpiry.tooFarAhead);
    });

    test('should stop the kit once the last day is over', () {
      // Arrange
      DebugQaBuild.expiresOverride = '2027-01-10';
      DevScope.configure(
        DevScopeConfig(
          talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
          opensOnShake: false,
          qaAccess: access,
        ),
      );
      final isEnabledOnTheLastDay = DevScope.talker.settings.enabled;

      // Act
      now = DateTime(2027, 1, 11, 0, 0, 1);

      // Assert
      expect(isEnabledOnTheLastDay, isTrue);
      expect(DebugQaPolicy.allowsKit, isFalse);
      expect(DevScope.talker.settings.enabled, isFalse);
    });

    test('should show the expiry on the badge', () {
      // Arrange
      DebugQaBuild.expiresOverride = '2027-01-31';

      // Act
      final text = DebugQaBuild.badgeText;

      // Assert
      expect(text, 'QA BUILD · expires 2027-01-31');
      expect(DebugQaBuild.expires, DateTime(2027, 1, 31));
    });
  });

  group('the QA PIN', () {
    test('should hash a PIN as SHA-256 hex', () {
      // Arrange

      // Act
      final hash = DevScopeQaAccess.sha256Hex('1234');

      // Assert
      expect(
        hash,
        '03ac674216f3e15c761ee1a5e255f067953623c8b388b4459e13f978d7c846f4',
      );
    });

    test('should match the right PIN only, whatever the hash case', () {
      // Arrange
      final upper = DevScopeQaAccess.pin(
        DevScopeQaAccess.sha256Hex(pin).toUpperCase(),
      );

      // Act

      // Assert
      expect(upper.matchesPin(pin), isTrue);
      expect(upper.matchesPin('483921'), isFalse);
      expect(upper.matchesPin(''), isFalse);
    });

    test('should refuse a hash that is not 64 hex digits', () {
      // Arrange
      const broken = DevScopeQaAccess.pin(pin);

      // Act

      // Assert
      expect(broken.isValid, isFalse);
      expect(broken.matchesPin(pin), isFalse);
    });
  });

  group('the QA lock', () {
    test('should unlock with the right PIN', () {
      // Arrange

      // Act
      final result = DebugQaLock.tryPin(access, pin);

      // Assert
      expect(result, DebugQaPinResult.unlocked);
      expect(DebugQaLock.isUnlocked, isTrue);
    });

    test('should wait after the free attempts, twice as long each time', () {
      // Arrange
      DebugQaLock.tryPin(access, '1');
      DebugQaLock.tryPin(access, '2');

      // Act
      final third = DebugQaLock.tryPin(access, '3');
      final firstWait = DebugQaLock.retryIn;
      final whileWaiting = DebugQaLock.tryPin(access, pin);
      now = now.add(const Duration(seconds: 31));
      final fourth = DebugQaLock.tryPin(access, '4');
      final secondWait = DebugQaLock.retryIn;

      // Assert
      expect(third, DebugQaPinResult.wrong);
      expect(firstWait, const Duration(seconds: 30));
      expect(whileWaiting, DebugQaPinResult.waiting);
      expect(DebugQaLock.isUnlocked, isFalse);
      expect(fourth, DebugQaPinResult.wrong);
      expect(secondWait, const Duration(minutes: 1));
    });

    test('should never wait more than 15 minutes', () {
      // Arrange
      for (var i = 0; i < 12; i++) {
        DebugQaLock.tryPin(access, 'wrong');
        now = now.add(const Duration(hours: 1));
      }

      // Act
      DebugQaLock.tryPin(access, 'wrong');

      // Assert
      expect(DebugQaLock.retryIn, DebugQaLock.maxWait);
    });

    test('should clear the wait after the right PIN', () {
      // Arrange
      for (var i = 0; i < 3; i++) {
        DebugQaLock.tryPin(access, 'wrong');
      }
      now = now.add(const Duration(seconds: 31));

      // Act
      final result = DebugQaLock.tryPin(access, pin);

      // Assert
      expect(result, DebugQaPinResult.unlocked);
      expect(DebugQaLock.retryIn, isNull);
    });

    test('should lock again after lockAfter idle', () {
      // Arrange
      DebugQaLock.start(access);
      DebugQaLock.markUnlocked();

      // Act
      now = now.add(const Duration(minutes: 4, seconds: 59));
      final isUnlockedBefore = DebugQaLock.isUnlocked;
      now = now.add(const Duration(minutes: 5));
      final isUnlockedAfter = DebugQaLock.isUnlocked;

      // Assert
      expect(isUnlockedBefore, isTrue);
      expect(isUnlockedAfter, isFalse);
    });

    test('should lock and close the panel after lockAfter away', () {
      // Arrange
      var lockCount = 0;
      DebugQaLock.start(access, onLock: () => lockCount++);
      DebugQaLock.markUnlocked();

      // Act
      DebugQaLock.didGoToBackground();
      now = now.add(const Duration(minutes: 6));
      DebugQaLock.didComeBack();

      // Assert
      expect(lockCount, 1);
      expect(DebugQaLock.isUnlocked, isFalse);
    });

    test('should stay unlocked after a short time away', () {
      // Arrange
      var lockCount = 0;
      DebugQaLock.start(access, onLock: () => lockCount++);
      DebugQaLock.markUnlocked();

      // Act
      DebugQaLock.didGoToBackground();
      now = now.add(const Duration(minutes: 1));
      DebugQaLock.didComeBack();

      // Assert
      expect(lockCount, 0);
      expect(DebugQaLock.isUnlocked, isTrue);
    });
  });
}
