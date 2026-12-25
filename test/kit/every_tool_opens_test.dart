import 'package:devscope/devscope.dart';
import 'package:devscope/src/device/debug_power_and_network.dart';
import 'package:devscope/src/modules/built_in_debug_modules.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/talker_finders.dart';

/// A project that gives the kit nothing but a logger: no router, no client
/// for resend, no theme, no quick actions, no flags. Every built-in tool
/// still opens.
void main() {
  setUp(() {
    DevScope.configure(
      DevScopeConfig(
        talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
        opensOnShake: false,
      ),
    );
  });

  tearDown(DevScope.reset);

  group('every built-in tool opens in a project that wires nothing', () {
    for (final module in builtInDebugModules()) {
      testWidgets('should open ${module.title} without an error', (
        tester,
      ) async {
        // Arrange
        tester.view
          ..physicalSize = const Size(800, 2400)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        // Act
        await tester.pumpWidget(
          MaterialApp(home: Builder(builder: module.build)),
        );
        // Past the device readers' limit, which tests never answer.
        await tester.pump(
          DebugPowerAndNetworkReader.defaultTimeout +
              const Duration(seconds: 1),
        );

        // Assert
        expect(tester.takeException(), isNull);
        expect(anyScaffold, findsWidgets);
      });
    }
  });
}
