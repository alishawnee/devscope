import 'package:devscope/src/ui/debug_kit_route.dart';
import 'package:devscope/src/ui/dk_tokens.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('debugKitRoute', () {
    testWidgets('should push a named page inside the panel shell', (
      tester,
    ) async {
      // Arrange
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(navigatorKey: navigatorKey, home: const Text('app')),
      );
      final route = debugKitRoute<void>(
        name: 'debug/logs',
        builder: (_) => const Text('logs page'),
      );

      // Act
      navigatorKey.currentState!.push(route);
      await tester.pumpAndSettle();

      // Assert
      expect(route.settings.name, 'debug/logs');
      expect(
        find.ancestor(
          of: find.text('logs page'),
          matching: find.byType(DebugPanelShell),
        ),
        findsOneWidget,
      );
    });
  });

  group('DebugKitPageRoute moves in the panel colors, not the app theme', () {
    test('should keep the predictive back swipe on black on Android', () {
      // Arrange

      // Act
      final builder = DebugKitPageRoute.transitionsBuilderFor(
        TargetPlatform.android,
      );

      // Assert
      expect(builder, isA<PredictiveBackPageTransitionsBuilder>());
      expect(
        (builder as PredictiveBackPageTransitionsBuilder).fallbackColor,
        DkColors.black,
      );
    });

    test('should zoom on a black background on the other platforms', () {
      // Arrange

      // Act
      final builders = [
        DebugKitPageRoute.transitionsBuilderFor(TargetPlatform.windows),
        DebugKitPageRoute.transitionsBuilderFor(TargetPlatform.linux),
        DebugKitPageRoute.transitionsBuilderFor(TargetPlatform.fuchsia),
      ];

      // Assert
      expect(
        builders.map(
          (builder) => (builder as ZoomPageTransitionsBuilder).backgroundColor,
        ),
        everyElement(DkColors.black),
      );
    });

    test('should slide like iOS on Apple platforms', () {
      // Arrange

      // Act
      final builders = [
        DebugKitPageRoute.transitionsBuilderFor(TargetPlatform.iOS),
        DebugKitPageRoute.transitionsBuilderFor(TargetPlatform.macOS),
      ];

      // Assert
      expect(builders, everyElement(isA<CupertinoPageTransitionsBuilder>()));
    });

    testWidgets(
      "should ignore a light app's own page animation when a page opens",
      (tester) async {
        // Arrange
        final navigatorKey = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: navigatorKey,
            theme: ThemeData(
              platform: TargetPlatform.android,
              pageTransitionsTheme: const PageTransitionsTheme(
                builders: {
                  TargetPlatform.android: ZoomPageTransitionsBuilder(),
                },
              ),
            ),
            home: const Text('app'),
          ),
        );
        final route = debugKitRoute<void>(builder: (_) => const Text('page'));

        // Act
        navigatorKey.currentState!.push(route);
        await tester.pumpAndSettle();

        // Assert
        expect(route, isA<DebugKitPageRoute<void>>());
        final pageRoute = route as DebugKitPageRoute<void>;
        expect(
          pageRoute.transitionDuration,
          const PredictiveBackPageTransitionsBuilder().transitionDuration,
        );
        expect(pageRoute.delegatedTransition, isNull);
      },
    );
  });

  group('DebugPanelShell', () {
    testWidgets('should give Material texts and toasts to a Cupertino app', (
      tester,
    ) async {
      // Arrange

      // Act
      await tester.pumpWidget(
        const CupertinoApp(home: DebugPanelShell(child: Text('page'))),
      );

      // Assert
      final context = tester.element(find.text('page'));
      expect(MaterialLocalizations.of(context).okButtonLabel, 'OK');
      expect(ScaffoldMessenger.maybeOf(context), isNotNull);
    });

    testWidgets("should be in English and keep the app's locale", (
      tester,
    ) async {
      // Arrange

      // Act
      await tester.pumpWidget(
        const MaterialApp(
          locale: Locale('ar'),
          supportedLocales: [Locale('ar')],
          localizationsDelegates: [
            _CustomMaterialLocalizationsDelegate(),
            _RightToLeftDelegate(),
          ],
          home: DebugPanelShell(child: Text('page')),
        ),
      );

      // Flutter warns that this small app has no Arabic Cupertino texts.
      tester.takeException();

      // Assert
      final context = tester.element(find.text('page'));
      expect(MaterialLocalizations.of(context).okButtonLabel, 'OK');
      expect(Directionality.of(context), TextDirection.ltr);
      expect(Localizations.localeOf(context), const Locale('ar'));
    });

    testWidgets('should give the page its own scaffold messenger', (
      tester,
    ) async {
      // Arrange

      // Act
      await tester.pumpWidget(
        const MaterialApp(home: DebugPanelShell(child: Text('page'))),
      );

      // Assert
      final appMessenger = find.byType(ScaffoldMessenger).first;
      final pageMessenger = find.ancestor(
        of: find.text('page'),
        matching: find.byType(ScaffoldMessenger),
      );
      expect(pageMessenger, findsNWidgets(2));
      expect(
        tester.element(pageMessenger.first),
        isNot(tester.element(appMessenger)),
      );
    });
  });
}

class _CustomMaterialLocalizations extends DefaultMaterialLocalizations {
  const _CustomMaterialLocalizations();

  @override
  String get okButtonLabel => 'Okay then';
}

class _RightToLeftTexts extends DefaultWidgetsLocalizations {
  const _RightToLeftTexts();

  @override
  TextDirection get textDirection => TextDirection.rtl;
}

class _RightToLeftDelegate extends LocalizationsDelegate<WidgetsLocalizations> {
  const _RightToLeftDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<WidgetsLocalizations> load(Locale locale) =>
      SynchronousFuture(const _RightToLeftTexts());

  @override
  bool shouldReload(_RightToLeftDelegate old) => false;
}

class _CustomMaterialLocalizationsDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const _CustomMaterialLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      SynchronousFuture(const _CustomMaterialLocalizations());

  @override
  bool shouldReload(_CustomMaterialLocalizationsDelegate old) => false;
}
