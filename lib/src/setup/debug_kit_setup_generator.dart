//
// Plain Dart (no Flutter import): `bin/setup.dart` runs it with `dart run`.

/// The libraries of an app the setup command writes code for.
class DebugKitAppLibraries {
  const DebugKitAppLibraries({
    required this.packageName,
    this.riverpodPackage,
    this.isRiverpod2 = false,
    this.isRiverpodVersionGuessed = false,
    this.blocPackage,
    this.hasBlocOnDone = false,
    this.hasProvider = false,
    this.hasGetX = false,
    this.hasDio = false,
    this.hasGoRouter = false,
  });

  /// Reads the app's `pubspec.yaml`: its name and the libraries it depends
  /// on directly (under `dependencies:`). The Riverpod major version comes
  /// from [pubspecLock] (the version resolved) when given, else from the
  /// constraint; a `git:`, `path:` or `any` dependency has no version there.
  factory DebugKitAppLibraries.fromPubspec(
    String pubspec, {
    String? pubspecLock,
  }) {
    final nameMatch = RegExp(
      r'^name:\s*([A-Za-z0-9_]+)',
      multiLine: true,
    ).firstMatch(pubspec);
    if (nameMatch == null) {
      throw const FormatException('pubspec.yaml has no name');
    }
    final dependencies = _directDependencies(pubspec);
    String? riverpodPackage;
    for (final candidate in const ['flutter_riverpod', 'hooks_riverpod']) {
      if (dependencies.containsKey(candidate)) {
        riverpodPackage = candidate;
        break;
      }
    }
    final riverpodConstraint = riverpodPackage == null
        ? ''
        : dependencies[riverpodPackage]!;
    final lockedMajor = riverpodPackage == null || pubspecLock == null
        ? null
        : _lockedVersion(pubspecLock, riverpodPackage)?.major;
    final constraintMajor = RegExp(
      r'(?:\^|>=?\s*|^)\s*(\d+)\.',
    ).firstMatch(riverpodConstraint)?.group(1);
    final riverpodMajor = lockedMajor ?? constraintMajor;
    final blocPackage = dependencies.containsKey('flutter_bloc')
        ? 'flutter_bloc'
        : dependencies.containsKey('bloc')
        ? 'bloc'
        : null;
    // `onDone` came in bloc 9.1; flutter_bloc 9 depends on bloc 9.
    final blocVersion = blocPackage == null || pubspecLock == null
        ? null
        : _lockedVersion(pubspecLock, 'bloc');
    return DebugKitAppLibraries(
      packageName: nameMatch.group(1)!,
      riverpodPackage: riverpodPackage,
      isRiverpod2: riverpodMajor == '2',
      isRiverpodVersionGuessed:
          riverpodPackage != null && riverpodMajor == null,
      blocPackage: blocPackage,
      hasBlocOnDone: switch (blocVersion) {
        (major: final major, :final minor) =>
          int.parse(major) > 9 || (major == '9' && int.parse(minor) >= 1),
        null => false,
      },
      hasProvider: dependencies.containsKey('provider'),
      hasGetX: dependencies.containsKey('get'),
      hasDio: dependencies.containsKey('dio'),
      hasGoRouter: dependencies.containsKey('go_router'),
    );
  }

  final String packageName;

  /// `flutter_riverpod` or `hooks_riverpod`, when the app uses Riverpod.
  final String? riverpodPackage;
  final bool isRiverpod2;

  /// True when the app's Riverpod version could not be read (no
  /// `pubspec.lock`, and a `git:`, `path:` or `any` dependency): the
  /// Riverpod 3 code is written, which a Riverpod 2 app must adapt.
  final bool isRiverpodVersionGuessed;

  /// The version [package] resolved to in [pubspecLock].
  static ({String major, String minor})? _lockedVersion(
    String pubspecLock,
    String package,
  ) {
    // A lock file saved on Windows ends its lines with `\r\n`.
    pubspecLock = pubspecLock.replaceAll('\r', '');
    final entry = RegExp(
      '^  ${RegExp.escape(package)}:\n((?:    .*\n?)*)',
      multiLine: true,
    ).firstMatch(pubspecLock);
    if (entry == null) return null;
    final version = RegExp(
      r'^    version: "(\d+)\.(\d+)',
      multiLine: true,
    ).firstMatch(entry.group(1)!);
    if (version == null) return null;
    return (major: version.group(1)!, minor: version.group(2)!);
  }

  /// `flutter_bloc` or `bloc`, when the app uses Bloc.
  final String? blocPackage;

  /// True when `pubspec.lock` resolves bloc 9.1 or later, whose
  /// `BlocObserver` has `onDone`. Without a lock file it is false: the
  /// observer written then compiles on every bloc version.
  final bool hasBlocOnDone;

  /// Whether the app uses Provider (`provider`) or GetX (`get`): their state
  /// is followed with `DebugStateLog.instance.watch`, no file needed.
  final bool hasProvider;
  final bool hasGetX;
  final bool hasDio;
  final bool hasGoRouter;

  bool get hasRiverpod => riverpodPackage != null;
  bool get hasBloc => blocPackage != null;

  /// The libraries found, for the command's summary.
  List<String> get names => [
    if (riverpodPackage case final riverpod?)
      '$riverpod ${isRiverpod2 ? 2 : 3}',
    ?blocPackage,
    if (hasProvider) 'provider',
    if (hasGetX) 'get',
    if (hasDio) 'dio',
    if (hasGoRouter) 'go_router',
  ];

  /// The names and version constraints under `dependencies:` (not
  /// `dev_dependencies:`): the keys at that block's own indent, whatever it
  /// is (two spaces, four…), with Windows line endings too.
  static Map<String, String> _directDependencies(String pubspec) {
    final dependencies = <String, String>{};
    var isInDependencies = false;
    int? entryIndent;
    for (final rawLine in pubspec.split('\n')) {
      final line = rawLine.replaceAll('\r', '');
      if (line.trim().isEmpty || line.trimLeft().startsWith('#')) continue;
      final indent = line.length - line.trimLeft().length;
      if (indent == 0) {
        isInDependencies = line.startsWith('dependencies:');
        entryIndent = null;
        continue;
      }
      if (!isInDependencies) continue;
      entryIndent ??= indent;
      if (indent != entryIndent) continue;
      final match = RegExp(
        r'^([A-Za-z0-9_]+):\s*(.*)$',
      ).firstMatch(line.trimLeft());
      if (match != null) dependencies[match.group(1)!] = match.group(2)!;
    }
    return dependencies;
  }
}

/// The files `dart run devscope:setup` writes, by path inside the app.
class DebugKitSetupGenerator {
  const DebugKitSetupGenerator({
    required this.libraries,
    this.folder = defaultFolder,
  });

  static const String defaultFolder = 'lib/core/debug/devscope';

  /// Whether [folder] is a folder inside `lib/` the files can go to: no
  /// empty, `.` or `..` segment, so nothing is written outside `lib/`.
  static bool isFolderInsideLib(String folder) =>
      folder.startsWith('lib/') &&
      folder
          .split('/')
          .every(
            (segment) =>
                segment.isNotEmpty && segment != '.' && segment != '..',
          );

  final DebugKitAppLibraries libraries;

  /// Where the files go, inside the app (it must start with `lib/`).
  final String folder;

  /// The import of a file in [folder] from elsewhere in the app.
  String importOf(String fileName) =>
      "import 'package:${libraries.packageName}/"
      "${folder.substring('lib/'.length)}/$fileName';";

  Map<String, String> files() => {
    '$folder/devscope_setup.dart': _setupFile(),
    '$folder/app_debug_modules.dart': _modulesFile,
    '$folder/app_debug_quick_actions.dart': _quickActionsFile,
    if (libraries.hasRiverpod)
      '$folder/debug_provider_observer.dart': _providerObserverFile(),
    if (libraries.hasBloc)
      '$folder/debug_bloc_observer.dart': _blocObserverFile(),
    if (libraries.hasDio) '$folder/debug_dio.dart': _dioFile,
    '$folder/README.md': steps().join('\n'),
  };

  /// What the developer still adds by hand (the app's own files are never
  /// edited), as Markdown.
  List<String> steps() {
    final setupImport = importOf('devscope_setup.dart');
    final navigatorOwner = libraries.hasGoRouter
        ? '`GoRouter(navigatorKey: devScopeNavigatorKey, '
              'observers: devScopeNavigatorObservers())`'
        : '`MaterialApp(navigatorKey: devScopeNavigatorKey, '
              'navigatorObservers: devScopeNavigatorObservers())`';
    return [
      '# devscope setup',
      '',
      'Generated by `dart run devscope:setup`. These files are yours: '
          'edit them freely, the command never overwrites them (unless '
          '`--force`). Everything is off in release builds.',
      '',
      'Finish the setup in the app, after adding `$setupImport`:',
      '',
      for (final (index, step) in [
        'First in `main()`: `configureDevScope();` (after the '
            '`ensureInitialized()` of a custom binding, such as '
            'Sentry\'s, if the app has one).',
        'On the app\'s navigator: $navigatorOwner. If it already has a '
            'navigator key, pass that one instead: '
            '`configureDevScope(navigatorKey: yourKey)`.',
        'In `MaterialApp`: `builder: devScopeBuilder` (or call it inside '
            'your own builder).',
        if (libraries.hasRiverpod)
          'On the root `ProviderScope`: '
              '`observers: devScopeProviderObservers()`.',
        if (libraries.hasDio) 'On every `Dio`: `addDevScopeInterceptors(dio);`',
      ].indexed)
        '${index + 1}. $step',
      '',
      'Then add the app\'s own tools in `app_debug_modules.dart` and its '
          'quick actions (mock data, sign-in…) in '
          '`app_debug_quick_actions.dart`.',
      '',
      ...stateSteps(),
    ];
  }

  /// One line per state management the app uses, for the State tool; the
  /// ones every app has (`ValueNotifier`, streams, `setState`) last. An app
  /// with several libraries gets a line for each.
  List<String> stateSteps() => [
    'State tool (the kit depends on none of these libraries):',
    '',
    if (libraries.hasRiverpod)
      '- Riverpod: the `ProviderScope` observers above; to narrow them, '
          'pass `include`, `ignore` or `summarize` to '
          '`devScopeProviderObservers`.',
    if (libraries.hasBloc)
      '- Bloc / Cubit: every one is followed already: '
          '`configureDevScope` calls `useDevScopeBlocObserver()`, which '
          'wraps the `Bloc.observer` set before it (set yours first); to '
          'narrow it, pass `include`, `ignore`, `summarize` or `statusOf` '
          'to that call in `devscope_setup.dart`.',
    if (libraries.hasProvider)
      '- Provider: `DebugStateLog.instance.watch(notifier)` for each '
          '`ChangeNotifier` to follow.',
    if (libraries.hasGetX)
      '- GetX: `DebugStateLog.instance.watch(controller)`, or '
          '`watch(count)` for an `Rx` value.',
    '- `ValueNotifier` or broadcast `Stream`: '
        '`DebugStateLog.instance.watch(source)`.',
    '- `setState` screens: `with DebugStateTracking` on the `State` class.',
  ];

  String _setupFile() {
    final libraryImports = [
      "import 'package:devscope/devscope.dart';",
      "import 'package:flutter/widgets.dart';",
      if (libraries.hasGoRouter) "import 'package:go_router/go_router.dart';",
    ];
    final localImports = [
      "import 'app_debug_modules.dart';",
      "import 'app_debug_quick_actions.dart';",
      if (libraries.hasBloc) "import 'debug_bloc_observer.dart';",
    ];
    final exports = [
      if (libraries.hasDio) "export 'debug_dio.dart';",
      if (libraries.hasRiverpod) "export 'debug_provider_observer.dart';",
    ];
    final routerFields = libraries.hasGoRouter
        ? '''
      currentRouteLocation: _currentLocation,
      routeStack: () => [
        for (final match
            in _router()?.routerDelegate.currentConfiguration.matches ??
                const [])
          match.matchedLocation,
      ],
      openLocation: (context, location) async => GoRouter.of(context).go(location),
'''
        : '';
    final routerHelper = libraries.hasGoRouter
        ? '''

/// The navigator key [configureDevScope] attached the panel to: the app's
/// own when it passed one.
GlobalKey<NavigatorState> _attachedNavigatorKey = devScopeNavigatorKey;

GoRouter? _router() {
  final navigatorContext = _attachedNavigatorKey.currentContext;
  return navigatorContext == null ? null : GoRouter.maybeOf(navigatorContext);
}

/// The screen on top. `context.push` leaves the router's own `uri` at the
/// screen below, so a pushed one is read from its match.
String _currentLocation() {
  final configuration = _router()?.routerDelegate.currentConfiguration;
  if (configuration == null || configuration.matches.isEmpty) return 'unknown';
  final top = configuration.last;
  final uri = top is ImperativeRouteMatch ? top.matches.uri : configuration.uri;
  return uri.toString();
}
'''
        : '';
    return '''
// Generated by `dart run devscope:setup`. Edit freely: the command
// never overwrites this file (unless `--force`).
${libraryImports.join('\n')}

${localImports.join('\n')}
${exports.isEmpty ? '' : '\n${exports.join('\n')}\n'}
/// The app's navigator, where the bug button sits and the panel opens. Pass
/// it to ${libraries.hasGoRouter ? '`GoRouter`' : '`MaterialApp`'} as `navigatorKey`, or give
/// [configureDevScope] the key the app already has.
final GlobalKey<NavigatorState> devScopeNavigatorKey =
    GlobalKey<NavigatorState>();

/// Sets up the debug panel. Call it first in `main()`; it does nothing in
/// release builds (or with `--dart-define=DEBUG_KIT=false`).
///
/// An app with its own binding (for example Sentry's
/// `SentryWidgetsFlutterBinding`) calls that binding's `ensureInitialized()`
/// before this: once Flutter's default binding exists, another cannot
/// replace it.
void configureDevScope({GlobalKey<NavigatorState>? navigatorKey}) {
  if (!DebugKit.isEnabled) return;
  WidgetsFlutterBinding.ensureInitialized();
  final attachedNavigatorKey = navigatorKey ?? devScopeNavigatorKey;
${libraries.hasGoRouter ? '  _attachedNavigatorKey = attachedNavigatorKey;\n' : ''}  DevScope.configure(
    DevScopeConfig(
      // Shown on the panel's header and in bug reports; set `isProduction`
      // to turn Edit and resend off there.
      // environment: () => const DebugKitEnvironmentInfo(
      //   name: 'staging',
      //   baseUrl: 'https://staging.example.com',
      // ),
      extraModules: appDebugModules(),
      quickActions: (context, showActions) =>
          showActions(appDebugQuickActions(context)),
$routerFields    ),
  );
${libraries.hasBloc ? '  useDevScopeBlocObserver();\n' : ''}  DevScope.attach(attachedNavigatorKey);
}

/// `MaterialApp.builder`: the panel's text scale, direction, color vision
/// and overlays. Returns the app as it is in release builds.
Widget devScopeBuilder(BuildContext context, Widget? child) {
  final app = child ?? const SizedBox.shrink();
  return DebugKit.isEnabled ? DebugUiOverridesScope(child: app) : app;
}

/// The navigator observers that put each screen on the panel's Timeline.
List<NavigatorObserver> devScopeNavigatorObservers() => [
  if (DebugKit.isEnabled) DevScope.navigatorObserver(),
];
$routerHelper''';
  }

  static const String _modulesFile = '''
// Generated by `dart run devscope:setup`. Edit freely.
import 'package:devscope/devscope.dart';

/// The app's own tools, each a tile on the debug home after the built-in
/// ones. Add a [DebugModule] for each:
///
/// ```dart
/// class SessionDebugModule extends DebugModule {
///   @override
///   String get id => 'session';
///   @override
///   String get title => 'Session';
///   @override
///   IconData get icon => Icons.badge_outlined;
///   @override
///   DebugModuleGroup get group => DebugModuleGroup.inspect;
///   @override
///   Widget build(BuildContext context) => const SessionDebugScreen();
/// }
/// ```
List<DebugModule> appDebugModules() => const [];
''';

  static const String _quickActionsFile = '''
// Generated by `dart run devscope:setup`. Edit freely.
import 'package:devscope/devscope.dart';
import 'package:flutter/widgets.dart';

/// The tiles at the top of the debug home (the Quick actions section is
/// hidden while this is empty). Wrap them in your state's builder in
/// `devscope_setup.dart` when they depend on state:
///
/// ```dart
/// DebugKitQuickAction(
///   label: 'Log out',
///   icon: Icons.logout_rounded,
///   onTap: (context) async => authService.logOut(),
/// ),
/// ```
List<DebugKitQuickAction> appDebugQuickActions(BuildContext context) =>
    const [];
''';

  /// The observer file: the filter and the overrides differ between
  /// Riverpod 2 and 3 (Riverpod 3 passes a `ProviderObserverContext`); the
  /// rest is shared.
  String _providerObserverFile() {
    final riverpodImport =
        "import 'package:${libraries.riverpodPackage}/"
        "${libraries.riverpodPackage}.dart';";
    final version = libraries.isRiverpod2 ? 2 : 3;
    final filter = libraries.isRiverpod2 ? _riverpod2Filter : _riverpod3Filter;
    final overrides = libraries.isRiverpod2
        ? _riverpod2Overrides
        : _riverpod3Overrides;
    return '''
// Generated by `dart run devscope:setup` (Riverpod $version). Edit freely.
import 'package:devscope/devscope.dart';
$riverpodImport

$filter
/// What the State tool shows for a provider's value (the data inside an
/// `AsyncData`, or a plain value). The result is still masked and cut short
/// by the kit.
typedef DevScopeValueSummarizer = Object? Function(Object? value);

/// Follows every provider in the panel's State tool: its status (data,
/// loading, error, disposed), how often it changed and its last values,
/// masked.
///
/// - `AsyncLoading` is recorded as loading and `AsyncError` as an error;
///   the data of an `AsyncData` is recorded as the value.
/// - A provider is named by its `name` (generated providers have one), else
///   by its type without type arguments (`FutureProvider`).
/// - Every callback does nothing when the kit is off (always in release
///   builds), so the recording code is dropped there.
/// - An [include] or [summarize] that throws is recorded as the provider's
///   error, never thrown into Riverpod.
final class DevScopeProviderObserver extends ProviderObserver {
  /// [include] keeps only the providers it returns true for; [ignore]
  /// leaves out providers by name or type name (`'routerProvider'`,
  /// `'StreamProvider'`); [summarize] turns a value into what the tool
  /// shows.
  DevScopeProviderObserver({
    this.include,
    Iterable<String> ignore = const [],
    this.summarize,
  }) : ignore = Set.unmodifiable(ignore);

  /// Keeps only the providers it returns true for; every provider when
  /// null.
  final DevScopeProviderFilter? include;

  /// Provider names or type names (without type arguments) never recorded.
  final Set<String> ignore;

  /// What the tool shows for a value; the value itself when null or when it
  /// returns null.
  final DevScopeValueSummarizer? summarize;
$overrides
$_providerRecording}

/// For the root `ProviderScope`: `observers: devScopeProviderObservers()`.
/// Empty in release builds. Takes the options of
/// [DevScopeProviderObserver].
List<ProviderObserver> devScopeProviderObservers({
  DevScopeProviderFilter? include,
  Iterable<String> ignore = const [],
  DevScopeValueSummarizer? summarize,
}) => DebugKit.isEnabled
    ? [
        DevScopeProviderObserver(
          include: include,
          ignore: ignore,
          summarize: summarize,
        ),
      ]
    : const [];
''';
  }

  static const String _riverpod2Filter = '''
/// Decides whether a provider is followed in the State tool.
typedef DevScopeProviderFilter =
    bool Function(ProviderBase<Object?> provider);
''';

  static const String _riverpod3Filter = '''
/// Decides whether a provider is followed in the State tool.
typedef DevScopeProviderFilter =
    bool Function(ProviderObserverContext context);
''';

  static const String _riverpod2Overrides = '''
  @override
  void didAddProvider(
    ProviderBase<Object?> provider,
    Object? value,
    ProviderContainer container,
  ) {
    if (!DebugKit.isEnabled) return;
    _recordValue(provider, provider.name, () => _includes(provider), value);
  }

  @override
  void didUpdateProvider(
    ProviderBase<Object?> provider,
    Object? previousValue,
    Object? newValue,
    ProviderContainer container,
  ) {
    if (!DebugKit.isEnabled) return;
    _recordValue(provider, provider.name, () => _includes(provider), newValue);
  }

  @override
  void providerDidFail(
    ProviderBase<Object?> provider,
    Object error,
    StackTrace stackTrace,
    ProviderContainer container,
  ) {
    if (!DebugKit.isEnabled) return;
    _recordFailure(
      provider,
      provider.name,
      () => _includes(provider),
      error,
      stackTrace,
    );
  }

  @override
  void didDisposeProvider(
    ProviderBase<Object?> provider,
    ProviderContainer container,
  ) {
    if (!DebugKit.isEnabled) return;
    // A provider left out has no entry, so this does nothing for it.
    DebugStateLog.instance.recordDisposed(provider);
  }

  bool _includes(ProviderBase<Object?> provider) =>
      include?.call(provider) ?? true;
''';

  static const String _riverpod3Overrides = '''
  @override
  void didAddProvider(ProviderObserverContext context, Object? value) {
    if (!DebugKit.isEnabled) return;
    _recordValue(
      context.provider,
      context.provider.name,
      () => _includes(context),
      value,
    );
  }

  @override
  void didUpdateProvider(
    ProviderObserverContext context,
    Object? previousValue,
    Object? newValue,
  ) {
    if (!DebugKit.isEnabled) return;
    _recordValue(
      context.provider,
      context.provider.name,
      () => _includes(context),
      newValue,
    );
  }

  @override
  void providerDidFail(
    ProviderObserverContext context,
    Object error,
    StackTrace stackTrace,
  ) {
    if (!DebugKit.isEnabled) return;
    _recordFailure(
      context.provider,
      context.provider.name,
      () => _includes(context),
      error,
      stackTrace,
    );
  }

  @override
  void didDisposeProvider(ProviderObserverContext context) {
    if (!DebugKit.isEnabled) return;
    // A provider left out has no entry, so this does nothing for it.
    DebugStateLog.instance.recordDisposed(context.provider);
  }

  bool _includes(ProviderObserverContext context) =>
      include?.call(context) ?? true;
''';

  /// How a provider's value is recorded, the same on Riverpod 2 and 3.
  static const String _providerRecording = '''
  /// Records [value], the new value of [provider] (named [name]), unless it
  /// is left out. A failing [include] or [summarize] is recorded as the
  /// provider's error.
  void _recordValue(
    Object provider,
    String? name,
    bool Function() isIncluded,
    Object? value,
  ) {
    final label = name ?? _typeName(provider);
    try {
      if (!_follows(provider, label, isIncluded)) return;
      switch (value) {
        case AsyncError(:final error, :final stackTrace):
          DebugStateLog.instance.recordError(
            provider,
            label: label,
            error: error,
            stackTrace: stackTrace,
          );
        case AsyncLoading():
          DebugStateLog.instance.recordValue(
            provider,
            label: label,
            status: DebugStateStatus.loading,
          );
        case AsyncData(value: final data):
          DebugStateLog.instance.recordValue(
            provider,
            label: label,
            value: _shown(data),
          );
        default:
          DebugStateLog.instance.recordValue(
            provider,
            label: label,
            value: _shown(value),
          );
      }
    } catch (error, stackTrace) {
      DebugStateLog.instance.recordError(
        provider,
        label: label,
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Records the error [provider] (named [name]) failed with, unless it is
  /// left out.
  void _recordFailure(
    Object provider,
    String? name,
    bool Function() isIncluded,
    Object error,
    StackTrace stackTrace,
  ) {
    final label = name ?? _typeName(provider);
    bool follows;
    try {
      follows = _follows(provider, label, isIncluded);
    } catch (_) {
      // A failing [include] must not hide the provider's own error.
      follows = true;
    }
    if (!follows) return;
    DebugStateLog.instance.recordError(
      provider,
      label: label,
      error: error,
      stackTrace: stackTrace,
    );
  }

  bool _follows(Object provider, String label, bool Function() isIncluded) =>
      !ignore.contains(label) &&
      !ignore.contains(_typeName(provider)) &&
      isIncluded();

  Object? _shown(Object? value) => summarize?.call(value) ?? value;

  /// [object]'s type name without its type arguments.
  static String _typeName(Object object) {
    final typeName = '\${object.runtimeType}';
    final genericStart = typeName.indexOf('<');
    return genericStart == -1 ? typeName : typeName.substring(0, genericStart);
  }
''';

  String _blocObserverFile() {
    // `bloc` sorts before the kit, `flutter_bloc` after it.
    final imports = [
      "import 'package:${libraries.blocPackage}/${libraries.blocPackage}.dart';",
      "import 'package:devscope/devscope.dart';",
    ]..sort();
    return '''
// Generated by `dart run devscope:setup`. Edit freely.
${imports.join('\n')}

/// Decides whether a Bloc or Cubit is followed in the State tool.
typedef DevScopeBlocFilter = bool Function(BlocBase<dynamic> bloc);

/// What the State tool shows for a state. The result is still masked and
/// cut short by the kit.
typedef DevScopeStateSummarizer = Object? Function(Object? state);

/// Follows every Bloc and Cubit in the panel's State tool, from the moment
/// it is created until it closes: its status (data, loading, error,
/// closed), how often it changed and its last states, masked.
///
/// Every callback is passed on to [parent], the app's own observer, so it
/// keeps logging or reporting crashes; when the kit is off (always in
/// release builds) only [parent] runs.
///
/// - A state whose type ends in `Loading` or `InProgress` is loading, one
///   ending in `Failure`, `Failed` or `Error` an error; pass [statusOf] for
///   other naming.
/// - `onError` (an error added to the bloc, or thrown in an event handler)
///   is recorded as an error with its stack trace.
/// - An [include], [summarize] or [statusOf] that throws is recorded as the
///   bloc's error, never thrown into the bloc.
class DevScopeBlocObserver extends BlocObserver {
  /// [parent] gets every callback too. [include] keeps only the blocs it
  /// returns true for; [ignore] leaves out blocs by type name (`'AuthBloc'`,
  /// without type arguments); [summarize] turns a state into what the tool
  /// shows; [statusOf] reads a state's status.
  DevScopeBlocObserver({
    this.parent,
    this.include,
    Iterable<String> ignore = const [],
    this.summarize,
    this.statusOf,
  }) : ignore = Set.unmodifiable(ignore);

  /// The app's own observer, which gets every callback after the kit.
  final BlocObserver? parent;

  /// Keeps only the blocs it returns true for; every bloc when null.
  final DevScopeBlocFilter? include;

  /// Bloc type names (without type arguments) never recorded.
  final Set<String> ignore;

  /// What the tool shows for a state; the state itself when null or when it
  /// returns null.
  final DevScopeStateSummarizer? summarize;

  /// A state's status; [debugStateStatusOf] (the naming above) when null.
  final DebugStateStatusReader? statusOf;

  @override
  void onCreate(BlocBase<dynamic> bloc) {
    super.onCreate(bloc);
    _recordState(bloc, () => bloc.state);
    parent?.onCreate(bloc);
  }

  @override
  void onEvent(Bloc<dynamic, dynamic> bloc, Object? event) {
    super.onEvent(bloc, event);
    parent?.onEvent(bloc, event);
  }

  @override
  void onChange(BlocBase<dynamic> bloc, Change<dynamic> change) {
    super.onChange(bloc, change);
    _recordState(bloc, () => change.nextState);
    parent?.onChange(bloc, change);
  }

  @override
  void onTransition(
    Bloc<dynamic, dynamic> bloc,
    Transition<dynamic, dynamic> transition,
  ) {
    super.onTransition(bloc, transition);
    parent?.onTransition(bloc, transition);
  }

  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    super.onError(bloc, error, stackTrace);
    _recordError(bloc, error, stackTrace);
    parent?.onError(bloc, error, stackTrace);
  }
${libraries.hasBlocOnDone ? _blocOnDoneForwarding : ''}
  @override
  void onClose(BlocBase<dynamic> bloc) {
    super.onClose(bloc);
    _recordClosed(bloc);
    parent?.onClose(bloc);
  }

  /// Records the state [readState] gives, unless [bloc] is left out. A
  /// failing [include], [summarize] or [statusOf] is recorded as the bloc's
  /// error.
  void _recordState(BlocBase<dynamic> bloc, Object? Function() readState) {
    if (!DebugKit.isEnabled) return;
    final label = _labelOf(bloc);
    try {
      if (!_follows(bloc, label)) return;
      final Object? state = readState();
      final status = (statusOf ?? debugStateStatusOf)(state);
      final shown = summarize?.call(state) ?? state;
      if (status == DebugStateStatus.error) {
        DebugStateLog.instance.recordError(
          bloc,
          label: label,
          error: shown ?? 'error',
        );
        return;
      }
      DebugStateLog.instance.recordValue(
        bloc,
        label: label,
        value: shown,
        status: status,
      );
    } catch (error, stackTrace) {
      DebugStateLog.instance.recordError(
        bloc,
        label: label,
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  void _recordError(BlocBase<dynamic> bloc, Object error, StackTrace trace) {
    if (!DebugKit.isEnabled) return;
    final label = _labelOf(bloc);
    bool follows;
    try {
      follows = _follows(bloc, label);
    } catch (_) {
      // A failing [include] must not hide the bloc's own error.
      follows = true;
    }
    if (!follows) return;
    DebugStateLog.instance.recordError(
      bloc,
      label: label,
      error: error,
      stackTrace: trace,
    );
  }

  void _recordClosed(BlocBase<dynamic> bloc) {
    if (!DebugKit.isEnabled) return;
    // A bloc left out has no entry, so this does nothing for it.
    DebugStateLog.instance.recordDisposed(bloc);
  }

  bool _follows(BlocBase<dynamic> bloc, String label) =>
      !ignore.contains(label) && (include?.call(bloc) ?? true);

  /// [bloc]'s type name without its type arguments (`ListCubit<Item>` is
  /// `ListCubit`).
  static String _labelOf(BlocBase<dynamic> bloc) {
    final typeName = '\${bloc.runtimeType}';
    final genericStart = typeName.indexOf('<');
    return genericStart == -1 ? typeName : typeName.substring(0, genericStart);
  }
}

/// Sets `Bloc.observer` to a [DevScopeBlocObserver] around the observer
/// already set (the app's own, or bloc's default), which still gets every
/// callback. Call it after the app sets its own observer. Does nothing when
/// the kit is off (always in release builds) or when the observer is
/// already a [DevScopeBlocObserver]. Takes the options of
/// [DevScopeBlocObserver].
void useDevScopeBlocObserver({
  DevScopeBlocFilter? include,
  Iterable<String> ignore = const [],
  DevScopeStateSummarizer? summarize,
  DebugStateStatusReader? statusOf,
}) {
  if (!DebugKit.isEnabled) return;
  final currentObserver = Bloc.observer;
  if (currentObserver is DevScopeBlocObserver) return;
  Bloc.observer = DevScopeBlocObserver(
    parent: currentObserver,
    include: include,
    ignore: ignore,
    summarize: summarize,
    statusOf: statusOf,
  );
}
''';
  }

  /// `onDone`, in bloc 9.1 and later only.
  static const String _blocOnDoneForwarding = '''

  @override
  void onDone(
    Bloc<dynamic, dynamic> bloc,
    Object? event, [
    Object? error,
    StackTrace? stackTrace,
  ]) {
    super.onDone(bloc, event, error, stackTrace);
    parent?.onDone(bloc, event, error, stackTrace);
  }
''';

  static const String _dioFile = '''
// Generated by `dart run devscope:setup`. Edit freely.
import 'package:devscope/devscope.dart';
import 'package:dio/dio.dart';

/// Records every call of [dio] in the panel's network inspector, applies
/// its network chaos and serves its mocks: capture before the app's
/// interceptors, chaos then mocks after them
/// (`DevScope.addDioInterceptors`). Call it after adding the app's own
/// interceptors. Does nothing in release builds, nor when called again.
void addDevScopeInterceptors(Dio dio) => DevScope.addDioInterceptors(dio);
''';
}
