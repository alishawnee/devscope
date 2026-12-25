import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:devscope/src/setup/debug_kit_setup_generator.dart';
import 'package:flutter_test/flutter_test.dart';

const String _plainPubspec = '''
name: shop_app
dependencies:
  flutter:
    sdk: flutter
  devscope:
    path: ../devscope
dev_dependencies:
  bloc: ^9.0.0
''';

const String _fullPubspec = '''
name: shop_app
dependencies:
  flutter:
    sdk: flutter
  # state
  flutter_riverpod: ^3.0.0
  flutter_bloc: ^9.1.0
  dio: ">=5.4.0 <6.0.0"
  go_router: ^16.0.0
''';

void main() {
  group('the setup command reads the libraries of the app', () {
    test('should read the app name and find no library in a plain app', () {
      // Arrange

      // Act
      final libraries = DebugKitAppLibraries.fromPubspec(_plainPubspec);

      // Assert
      expect(libraries.packageName, 'shop_app');
      expect(libraries.names, isEmpty);
    });

    test('should find Riverpod, Bloc, Dio and go_router', () {
      // Arrange

      // Act
      final libraries = DebugKitAppLibraries.fromPubspec(_fullPubspec);

      // Assert
      expect(libraries.names, [
        'flutter_riverpod 3',
        'flutter_bloc',
        'dio',
        'go_router',
      ]);
    });

    test('should tell Riverpod 2 apart from Riverpod 3', () {
      // Arrange
      final pubspec = _plainPubspec.replaceFirst(
        '  devscope:',
        '  hooks_riverpod: ^2.6.1\n  devscope:',
      );

      // Act
      final libraries = DebugKitAppLibraries.fromPubspec(pubspec);

      // Assert
      expect(libraries.riverpodPackage, 'hooks_riverpod');
      expect(libraries.isRiverpod2, isTrue);
    });

    test('should read a pubspec indented by four spaces with CRLF lines', () {
      // Arrange
      const pubspec =
          'name: shop_app\r\n'
          'dependencies:\r\n'
          '    flutter:\r\n'
          '        sdk: flutter\r\n'
          '    flutter_riverpod: ^3.0.0\r\n'
          '    dio: ^5.0.0\r\n';

      // Act
      final libraries = DebugKitAppLibraries.fromPubspec(pubspec);

      // Assert
      expect(libraries.names, ['flutter_riverpod 3', 'dio']);
    });

    test('should refuse a pubspec without a name', () {
      // Arrange

      // Act
      void readNamelessPubspec() =>
          DebugKitAppLibraries.fromPubspec('dependencies:\n  dio: ^5.0.0\n');

      // Assert
      expect(readNamelessPubspec, throwsFormatException);
    });
  });

  group('the setup command writes only the files the app needs', () {
    test('should write the setup, tools, quick actions and steps', () {
      // Arrange
      final generator = DebugKitSetupGenerator(
        libraries: DebugKitAppLibraries.fromPubspec(_plainPubspec),
      );

      // Act
      final paths = generator.files().keys;

      // Assert
      expect(paths, [
        'lib/core/debug/devscope/devscope_setup.dart',
        'lib/core/debug/devscope/app_debug_modules.dart',
        'lib/core/debug/devscope/app_debug_quick_actions.dart',
        'lib/core/debug/devscope/README.md',
      ]);
    });

    test('should add an observer for Riverpod and Bloc and a Dio helper', () {
      // Arrange
      final generator = DebugKitSetupGenerator(
        libraries: DebugKitAppLibraries.fromPubspec(_fullPubspec),
      );

      // Act
      final fileNames = generator.files().keys.map(
        (path) => path.split('/').last,
      );

      // Assert
      expect(
        fileNames,
        containsAll([
          'debug_provider_observer.dart',
          'debug_bloc_observer.dart',
          'debug_dio.dart',
        ]),
      );
    });

    for (final (app, pubspec) in [
      ('with flutter_bloc', _fullPubspec),
      ('with bloc', _fullPubspec.replaceFirst('flutter_bloc:', 'bloc:')),
    ]) {
      test('should sort the package imports of an app $app', () {
        // Arrange
        final generator = DebugKitSetupGenerator(
          libraries: DebugKitAppLibraries.fromPubspec(pubspec),
        );

        // Act
        final files = generator.files();

        // Assert
        for (final MapEntry(key: path, value: content) in files.entries) {
          if (!path.endsWith('.dart')) continue;
          final imports = [
            for (final line in content.split('\n'))
              if (line.startsWith("import 'package:")) line,
          ];
          expect(imports, [...imports]..sort(), reason: path);
        }
      });
    }

    test('should set the Bloc observer without replacing the app one', () {
      // Arrange
      final generator = DebugKitSetupGenerator(
        libraries: DebugKitAppLibraries.fromPubspec(_fullPubspec),
      );

      // Act
      final setupFile = generator
          .files()['lib/core/debug/devscope/devscope_setup.dart']!;

      // Assert
      final blocObserverFile = generator
          .files()['lib/core/debug/devscope/debug_bloc_observer.dart']!;
      expect(setupFile, contains('useDevScopeBlocObserver();'));
      expect(
        blocObserverFile,
        contains("import 'package:flutter_bloc/flutter_bloc.dart';"),
      );
      expect(blocObserverFile, contains('parent: currentObserver,'));
      expect(blocObserverFile, isNot(contains('_DefaultBlocObserver')));
      // No lock file: the observer must compile on bloc 8 too.
      expect(blocObserverFile, isNot(contains('onDone')));
      expect(setupFile, contains('GoRouter.of(context).go(location)'));
    });

    test('should keep the go_router code free of newer go_router types', () {
      // Arrange
      final generator = DebugKitSetupGenerator(
        libraries: DebugKitAppLibraries.fromPubspec(_fullPubspec),
      );

      // Act
      final setupFile = generator
          .files()['lib/core/debug/devscope/devscope_setup.dart']!;

      // Assert
      expect(setupFile, contains('currentConfiguration.matches'));
      expect(setupFile, contains('currentRouteLocation: _currentLocation'));
      expect(setupFile, contains('top is ImperativeRouteMatch'));
      expect(setupFile, isNot(contains('RouteMatchBase')));
    });

    test('should accept only a folder inside lib', () {
      // Arrange
      const folders = [
        'lib/debug',
        'lib/../../escape',
        'lib//debug',
        'test/debug',
        'lib/./debug',
      ];

      // Act
      final acceptedFolders = folders.where(
        DebugKitSetupGenerator.isFolderInsideLib,
      );

      // Assert
      expect(acceptedFolders, ['lib/debug']);
    });

    test('should write into the folder the developer chose', () {
      // Arrange
      final generator = DebugKitSetupGenerator(
        libraries: DebugKitAppLibraries.fromPubspec(_plainPubspec),
        folder: 'lib/debug',
      );

      // Act
      final setupImport = generator.importOf('devscope_setup.dart');

      // Assert
      expect(
        setupImport,
        "import 'package:shop_app/debug/devscope_setup.dart';",
      );
      expect(generator.files().keys.first, 'lib/debug/devscope_setup.dart');
    });
  });

  group('the Riverpod version comes from the lock file first', () {
    test('should read Riverpod 2 from pubspec.lock for a git dependency', () {
      // Arrange
      final pubspec = _plainPubspec.replaceFirst(
        '  devscope:',
        '  flutter_riverpod:\n    git:\n      url: https://example.com/r.git\n'
            '  devscope:',
      );
      const lock = '''
packages:
  flutter_riverpod:
    dependency: "direct main"
    description:
      path: "."
    source: git
    version: "2.6.1"
''';

      // Act
      final libraries = DebugKitAppLibraries.fromPubspec(
        pubspec,
        pubspecLock: lock,
      );

      // Assert
      expect(libraries.isRiverpod2, isTrue);
      expect(libraries.isRiverpodVersionGuessed, isFalse);
    });

    test('should say so when the version cannot be read', () {
      // Arrange
      final pubspec = _plainPubspec.replaceFirst(
        '  devscope:',
        '  flutter_riverpod: any\n  devscope:',
      );

      // Act
      final libraries = DebugKitAppLibraries.fromPubspec(pubspec);

      // Assert
      expect(libraries.isRiverpodVersionGuessed, isTrue);
    });
  });
  group('the setup command writes code that parses', () {
    const blocLock = '''
packages:
  bloc:
    dependency: transitive
    description:
      name: bloc
    source: hosted
    version: "9.2.1"
''';
    final variants = {
      'a plain app': DebugKitAppLibraries.fromPubspec(_plainPubspec),
      'an app with every library': DebugKitAppLibraries.fromPubspec(
        _fullPubspec,
      ),
      'an app on Riverpod 2': DebugKitAppLibraries.fromPubspec(
        _fullPubspec.replaceFirst('^3.0.0', '^2.6.0'),
      ),
      'an app on bloc 9.1 or later': DebugKitAppLibraries.fromPubspec(
        _fullPubspec,
        pubspecLock: blocLock,
      ),
    };
    for (final MapEntry(key: name, value: libraries) in variants.entries) {
      test('should write only valid Dart for $name', () {
        // Arrange
        final generator = DebugKitSetupGenerator(libraries: libraries);

        // Act
        final files = generator.files();

        // Assert
        for (final MapEntry(key: path, value: content) in files.entries) {
          if (!path.endsWith('.dart')) continue;
          final result = parseString(
            content: content,
            throwIfDiagnostics: false,
          );
          expect(result.errors, isEmpty, reason: path);
        }
      });
    }

    test('should pass onDone on from bloc 9.1', () {
      // Arrange
      final libraries = variants['an app on bloc 9.1 or later']!;

      // Act
      final blocObserverFile = DebugKitSetupGenerator(
        libraries: libraries,
      ).files()['lib/core/debug/devscope/debug_bloc_observer.dart']!;

      // Assert
      expect(libraries.hasBlocOnDone, isTrue);
      expect(
        blocObserverFile,
        contains('parent?.onDone(bloc, event, error, stackTrace);'),
      );
    });
  });

  group('the setup command says what to do for each state library', () {
    test('should give one State tool line per library an app uses', () {
      // Arrange
      final pubspec = _fullPubspec.replaceFirst(
        '  dio:',
        '  provider: ^6.1.0\n  get: ^4.7.0\n  dio:',
      );
      final libraries = DebugKitAppLibraries.fromPubspec(pubspec);

      // Act
      final lines = DebugKitSetupGenerator(
        libraries: libraries,
      ).stateSteps().where((line) => line.startsWith('- '));

      // Assert
      expect(libraries.names, containsAll(['provider', 'get']));
      expect(lines.map((line) => line.split(':').first), [
        '- Riverpod',
        '- Bloc / Cubit',
        '- Provider',
        '- GetX',
        '- `ValueNotifier` or broadcast `Stream`',
        '- `setState` screens',
      ]);
    });

    test('should give only the built-in lines to an app with none', () {
      // Arrange
      final libraries = DebugKitAppLibraries.fromPubspec(_plainPubspec);

      // Act
      final steps = DebugKitSetupGenerator(libraries: libraries).steps();

      // Assert
      final stateLines = steps.where((line) => line.startsWith('- '));
      expect(stateLines, hasLength(2));
      expect(steps.join('\n'), isNot(contains('Riverpod')));
    });
  });

  group('the generated observers take the add-on options', () {
    String fileOf(DebugKitAppLibraries libraries, String name) =>
        DebugKitSetupGenerator(
          libraries: libraries,
        ).files()['lib/core/debug/devscope/$name']!;

    test('should filter, ignore and summarize providers on Riverpod 3', () {
      // Arrange
      final libraries = DebugKitAppLibraries.fromPubspec(_fullPubspec);

      // Act
      final observerFile = fileOf(libraries, 'debug_provider_observer.dart');

      // Assert
      expect(
        observerFile,
        contains('bool Function(ProviderObserverContext context);'),
      );
      expect(observerFile, contains('List<ProviderObserver> '));
      for (final option in const ['include', 'ignore', 'summarize']) {
        expect(observerFile, contains('$option: $option,'), reason: option);
      }
      expect(observerFile, contains('} catch (error, stackTrace) {'));
    });

    test('should take a provider in the Riverpod 2 filter', () {
      // Arrange
      final libraries = DebugKitAppLibraries.fromPubspec(
        _fullPubspec.replaceFirst('^3.0.0', '^2.6.0'),
      );

      // Act
      final observerFile = fileOf(libraries, 'debug_provider_observer.dart');

      // Assert
      expect(
        observerFile,
        contains('bool Function(ProviderBase<Object?> provider);'),
      );
      expect(observerFile, isNot(contains('ProviderObserverContext')));
      expect(observerFile, contains('Iterable<String> ignore = const [],'));
    });

    test('should check that the kit is on in every recording callback', () {
      // Arrange
      final riverpod3 = DebugKitAppLibraries.fromPubspec(_fullPubspec);
      final riverpod2 = DebugKitAppLibraries.fromPubspec(
        _fullPubspec.replaceFirst('^3.0.0', '^2.6.0'),
      );
      const guard = 'if (!DebugKit.isEnabled) return;';

      // Act
      final files = [
        fileOf(riverpod3, 'debug_provider_observer.dart'),
        fileOf(riverpod2, 'debug_provider_observer.dart'),
        fileOf(riverpod3, 'debug_bloc_observer.dart'),
      ];

      // Assert
      // Four provider callbacks; three bloc recorders and the helper.
      final counts = [for (final file in files) guard.allMatches(file).length];
      expect(counts, [4, 4, 4]);
    });

    test('should chain the app Bloc observer and take its options', () {
      // Arrange
      final libraries = DebugKitAppLibraries.fromPubspec(_fullPubspec);

      // Act
      final observerFile = fileOf(libraries, 'debug_bloc_observer.dart');

      // Assert
      expect(observerFile, contains('final BlocObserver? parent;'));
      expect(
        observerFile,
        contains('parent?.onError(bloc, error, stackTrace);'),
      );
      expect(
        observerFile,
        contains('if (currentObserver is DevScopeBlocObserver) return;'),
      );
      for (final option in const [
        'include',
        'ignore',
        'summarize',
        'statusOf',
      ]) {
        expect(observerFile, contains('$option: $option,'), reason: option);
      }
    });
  });
}
