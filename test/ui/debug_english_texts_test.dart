import 'package:devscope/src/ui/debug_kit_route.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late _SlowTextsDelegate delegate;
  late GlobalKey<NavigatorState> navigatorKey;

  setUp(() {
    delegate = _SlowTextsDelegate();
    navigatorKey = GlobalKey();
  });

  Widget app(Locale locale) => MaterialApp(
    navigatorKey: navigatorKey,
    locale: locale,
    supportedLocales: const [Locale('en'), Locale('en', 'GB')],
    localizationsDelegates: [delegate],
    home: const Text('app'),
  );

  Future<void> openPage(WidgetTester tester) async {
    navigatorKey.currentState!.push(
      debugKitRoute<void>(
        builder: (context) =>
            Text(Localizations.of<_SlowTexts>(context, _SlowTexts)!.greeting),
      ),
    );
    await tester.pump();
  }

  group("a panel page takes the app's texts as they are", () {
    testWidgets('should show at once, without loading them again', (
      tester,
    ) async {
      // Arrange
      await tester.pumpWidget(app(const Locale('en')));
      await tester.pumpAndSettle();

      // Act
      await openPage(tester);

      // Assert
      expect(find.text('hello en', skipOffstage: false), findsOneWidget);
      expect(delegate.loadCount, 1);
      await tester.pumpAndSettle();
    });

    testWidgets("should follow a change of the app's language", (tester) async {
      // Arrange
      await tester.pumpWidget(app(const Locale('en')));
      await tester.pumpAndSettle();
      await openPage(tester);
      await tester.pumpAndSettle();

      // Act
      await tester.pumpWidget(app(const Locale('en', 'GB')));
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('hello en_GB'), findsOneWidget);
      expect(delegate.loadCount, 2);
    });
  });
}

class _SlowTexts {
  const _SlowTexts(this.greeting);

  final String greeting;
}

class _SlowTextsDelegate extends LocalizationsDelegate<_SlowTexts> {
  int loadCount = 0;

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<_SlowTexts> load(Locale locale) {
    loadCount++;
    return Future.delayed(
      const Duration(milliseconds: 100),
      () => _SlowTexts('hello $locale'),
    );
  }

  @override
  bool shouldReload(_SlowTextsDelegate old) => false;
}
