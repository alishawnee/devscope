import 'package:devscope/src/crashes/debug_crash_details_screen.dart';
import 'package:devscope/src/crashes/debug_crash_store.dart';
import 'package:devscope/src/crashes/widgets/debug_crash_tile.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/debug_kit_route.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Every uncaught error, newest first, this run's and the previous runs';
/// tap one for its stack trace and the steps before it.
class DebugCrashesScreen extends StatefulWidget {
  const DebugCrashesScreen({super.key, this.store});

  /// [DebugCrashStore.instance] when null.
  final DebugCrashStore? store;

  @override
  State<DebugCrashesScreen> createState() => _DebugCrashesScreenState();
}

class _DebugCrashesScreenState extends State<DebugCrashesScreen>
    with DebugDarkModeWhileOpen {
  DebugCrashStore get store => widget.store ?? DebugCrashStore.instance;

  @override
  void initState() {
    super.initState();
    // Opening the list counts as seeing them (the badge goes).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) store.markSeen();
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final crashes = store.crashes;
        return DkPanelPage(
          title: const DkText('Crashes', style: DkTextStyle.titleLg),
          actions: [
            DkIconButton.sm(
              icon: Icons.delete_sweep_outlined,
              tooltip: 'Delete every crash',
              iconColor: DkColors.white,
              onPressed: crashes.isEmpty ? null : store.clear,
            ),
          ],
          body: crashes.isEmpty
              ? const Center(
                  child: DkText(
                    'No crash recorded.',
                    style: DkTextStyle.caption,
                  ),
                )
              : ListView.builder(
                  padding: DkSpacing.space4.allInsets,
                  itemCount: crashes.length,
                  itemBuilder: (context, index) => DebugCrashTile(
                    crash: crashes[index],
                    onTap: () => Navigator.of(context).push(
                      debugKitRoute<void>(
                        builder: (context) =>
                            DebugCrashDetailsScreen(crash: crashes[index]),
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}
