import 'dart:async';

import 'package:devscope/devscope.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(DevScope.reset);

  group('the debug home shows every tool as a tile', () {
    testWidgets('should show the app quick actions and a section per group', (
      tester,
    ) async {
      // Arrange
      _configure(quickActions: [_quickAction(label: 'Run with mock data')]);

      // Act
      await _pumpDebugHome(tester);

      // Assert
      for (final sectionTitle in [
        'QUICK ACTIONS',
        'INSPECT',
        'TEST AND SIMULATE',
      ]) {
        expect(find.text(sectionTitle), findsOneWidget);
      }
      expect(find.text('Run with mock data'), findsOneWidget);
    });

    testWidgets('should leave out Quick actions when the app gives none', (
      tester,
    ) async {
      // Arrange
      _configure();

      // Act
      await _pumpDebugHome(tester);

      // Assert
      expect(find.text('QUICK ACTIONS'), findsNothing);
    });

    testWidgets('should show the Screens section only with navigation', (
      tester,
    ) async {
      // Arrange
      _configure(routeStack: () => const ['/home']);

      // Act
      await _pumpDebugHome(tester);

      // Assert
      expect(find.text('SCREENS'), findsOneWidget);
      expect(find.text('Navigation'), findsOneWidget);
    });

    testWidgets('should show each module as a tile in its group', (
      tester,
    ) async {
      // Arrange
      _configure();

      // Act
      await _pumpDebugHome(
        tester,
        modules: [_FakeDebugModule(group: DebugModuleGroup.screens)],
      );

      // Assert
      expect(find.text(_FakeDebugModule.moduleTitle), findsOneWidget);
      expect(find.text('INSPECT'), findsNothing);
    });

    testWidgets('should open the page of a module when its tile is tapped', (
      tester,
    ) async {
      // Arrange
      _configure();
      await _pumpDebugHome(tester, modules: [_FakeDebugModule()]);

      // Act
      await tester.tap(find.text(_FakeDebugModule.moduleTitle));
      await tester.pumpAndSettle();

      // Assert
      expect(find.text(_FakeDebugModule.pageLabel), findsOneWidget);
    });

    testWidgets('should update a tile when its module status changes', (
      tester,
    ) async {
      // Arrange
      _configure();
      final module = _FakeDebugModule();
      await _pumpDebugHome(tester, modules: [module]);

      // Act
      module.status.value = '3';
      await tester.pump();

      // Assert
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('should show an extra module of the app after the built-in', (
      tester,
    ) async {
      // Arrange
      _configure(extraModules: [_FakeDebugModule()]);

      // Act
      await _pumpDebugHome(tester);

      // Assert
      expect(find.text('Logs'), findsOneWidget);
      expect(find.text(_FakeDebugModule.moduleTitle), findsOneWidget);
    });

    testWidgets('should show Feature flags only when the app has flags', (
      tester,
    ) async {
      // Arrange
      _configure();

      // Act
      await _pumpDebugHome(tester);

      // Assert
      expect(find.text('Feature flags'), findsNothing);
      expect(find.text('Storage'), findsNothing);
      expect(find.text('Timeline'), findsOneWidget);
      expect(find.text('State'), findsOneWidget);
    });

    testWidgets('should leave out a hidden built-in module', (tester) async {
      // Arrange
      _configure(hiddenModuleIds: const {'device'});

      // Act
      await _pumpDebugHome(tester);

      // Assert
      expect(find.text('Device'), findsNothing);
      expect(find.text('Logs'), findsOneWidget);
    });
  });

  group('the debug home survives what the app gives it', () {
    testWidgets('should keep the tools when the quick actions throw', (
      tester,
    ) async {
      // Arrange
      final talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
      DevScope.configure(
        DevScopeConfig(
          talker: talker,
          quickActions: (_, _) => throw StateError('not ready'),
        ),
      );

      // Act
      await _pumpDebugHome(tester);

      // Assert
      expect(tester.takeException(), isNull);
      expect(find.textContaining('quick actions (see Logs)'), findsOneWidget);
      expect(find.text('Logs'), findsOneWidget);
      expect(
        talker.history.where(
          (data) => '${data.message}'.contains('quickActions failed'),
        ),
        hasLength(1),
      );
    });

    testWidgets('should keep the tools when one of the app throws', (
      tester,
    ) async {
      // Arrange
      _configure(extraModules: [_BrokenModule()]);

      // Act
      await _pumpDebugHome(tester);
      DevScope.configure(DevScopeConfig());

      // Assert
      expect(tester.takeException(), isNull);
      expect(find.text('Broken module'), findsOneWidget);
      expect(find.text('Logs'), findsOneWidget);
    });
  });

  group('the debug home runs the app quick actions', () {
    testWidgets('should run a quick action when its tile is tapped', (
      tester,
    ) async {
      // Arrange
      var runCount = 0;
      _configure(
        quickActions: [
          _quickAction(label: 'Log out', onTap: (_) async => runCount++),
        ],
      );
      await _pumpDebugHome(tester);

      // Act
      await tester.tap(find.text('Log out'));
      await tester.pumpAndSettle();

      // Assert
      expect(runCount, 1);
    });

    testWidgets('should run an action while another with its label runs', (
      tester,
    ) async {
      // Arrange
      final first = Completer<void>();
      final runs = <String>[];
      _configure(
        quickActions: [
          _quickAction(
            label: 'Log out',
            onTap: (_) {
              runs.add('first');
              return first.future;
            },
          ),
          _quickAction(
            label: 'Log out',
            onTap: (_) async => runs.add('second'),
          ),
        ],
      );
      await _pumpDebugHome(tester);

      // Act: the first again while it runs, then the other.
      await tester.tap(find.text('Log out').first);
      await tester.pump();
      await tester.tap(find.text('Log out').first, warnIfMissed: false);
      await tester.tap(find.text('Log out').last);
      await tester.pump();

      // Assert
      expect(runs, ['first', 'second']);
      first.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('should ignore a tap on a quick action that is off', (
      tester,
    ) async {
      // Arrange
      var runCount = 0;
      _configure(
        quickActions: [
          _quickAction(
            label: 'Log out',
            isEnabled: false,
            onTap: (_) async => runCount++,
          ),
        ],
      );
      await _pumpDebugHome(tester);

      // Act
      await tester.tap(find.text('Log out'));
      await tester.pumpAndSettle();

      // Assert
      expect(runCount, 0);
    });

    testWidgets('should tell the tester when a quick action fails', (
      tester,
    ) async {
      // Arrange
      _configure(
        quickActions: [
          _quickAction(
            label: 'Log out',
            onTap: (_) async => throw StateError('offline'),
          ),
        ],
      );
      await _pumpDebugHome(tester);

      // Act
      await tester.tap(find.text('Log out'));
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('Log out failed'), findsOneWidget);
    });
  });

  group('a running quick action is not started twice', () {
    testWidgets('should ignore a second tap while the action runs', (
      tester,
    ) async {
      // Arrange
      var runCount = 0;
      final finish = Completer<void>();
      DevScope.configure(
        DevScopeConfig(
          talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
          opensOnShake: false,
          // New action objects on every build, as the generated setup does.
          quickActions: (context, showActions) => showActions([
            _quickAction(
              label: 'Log out',
              onTap: (_) {
                runCount++;
                return finish.future;
              },
            ),
          ]),
        ),
      );
      await _pumpDebugHome(tester);

      // Act
      await tester.tap(find.text('Log out'));
      await tester.pump();
      await tester.tap(find.text('Log out'));
      await tester.pump();
      finish.complete();
      await tester.pumpAndSettle();

      // Assert
      expect(runCount, 1);
    });
  });
}

void _configure({
  List<DebugKitQuickAction> quickActions = const [],
  List<DebugModule> extraModules = const [],
  Set<String> hiddenModuleIds = const {},
  List<String> Function()? routeStack,
}) {
  DevScope.configure(
    DevScopeConfig(
      talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
      quickActions: quickActions.isEmpty
          ? null
          : (context, showActions) => showActions(quickActions),
      extraModules: extraModules,
      hiddenModuleIds: hiddenModuleIds,
      routeStack: routeStack,
    ),
  );
}

DebugKitQuickAction _quickAction({
  required String label,
  bool isEnabled = true,
  Future<void> Function(BuildContext context)? onTap,
}) {
  return DebugKitQuickAction(
    label: label,
    icon: Icons.bolt,
    isEnabled: isEnabled,
    onTap: onTap ?? (_) async {},
  );
}

Future<void> _pumpDebugHome(
  WidgetTester tester, {
  List<DebugModule>? modules,
}) async {
  tester.view
    ..physicalSize = const Size(800, 2400)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: DebugHomeScreen(modules: modules)));
  await tester.pumpAndSettle();
}

/// A tool of the app that throws wherever the home reads it.
class _BrokenModule extends DebugModule {
  @override
  String get id => 'broken-module';

  @override
  String get title => 'Broken module';

  @override
  IconData get icon => Icons.extension_outlined;

  @override
  String? get statusLabel => throw StateError('no status');

  @override
  Listenable? get statusListenable => throw StateError('no listenable');

  @override
  void init() => throw StateError('no init');

  @override
  void dispose() => throw StateError('no dispose');

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class _FakeDebugModule extends DebugModule {
  _FakeDebugModule({this.group = DebugModuleGroup.inspect});

  static const String moduleTitle = 'Fake module';
  static const String pageLabel = 'fake module page';

  final ValueNotifier<String?> status = ValueNotifier(null);

  @override
  final DebugModuleGroup group;

  @override
  String get id => 'fake-module';

  @override
  String get title => moduleTitle;

  @override
  IconData get icon => Icons.extension_outlined;

  @override
  String? get statusLabel => status.value;

  @override
  Listenable get statusListenable => status;

  @override
  Widget build(BuildContext context) => const Text(pageLabel);
}
