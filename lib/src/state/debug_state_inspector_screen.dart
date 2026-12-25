import 'package:devscope/src/state/debug_state_details_screen.dart';
import 'package:devscope/src/state/debug_state_log.dart';
import 'package:devscope/src/state/widgets/debug_state_entry_tile.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/debug_kit_route.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_choice_chips.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Every piece of app state recorded, most recently changed first: its status,
/// how often it changed and its value (masked). Search by name or value,
/// and filter to the ones loading or in error.
class DebugStateInspectorScreen extends StatefulWidget {
  const DebugStateInspectorScreen({super.key, this.stateLog});

  /// [DebugStateLog.instance] when null.
  final DebugStateLog? stateLog;

  @override
  State<DebugStateInspectorScreen> createState() =>
      _DebugStateInspectorScreenState();
}

class _DebugStateInspectorScreenState extends State<DebugStateInspectorScreen>
    with DebugDarkModeWhileOpen {
  String searchQuery = '';
  DebugStateStatus? selectedStatus;

  DebugStateLog get stateLog => widget.stateLog ?? DebugStateLog.instance;

  bool matches(DebugStateEntry entry) {
    if (selectedStatus != null && entry.status != selectedStatus) return false;
    final query = searchQuery.trim().toLowerCase();
    if (query.isEmpty) return true;
    return entry.label.toLowerCase().contains(query) ||
        (entry.latest?.summary.toLowerCase().contains(query) ?? false);
  }

  void openEntry(DebugStateEntry entry) {
    Navigator.of(context).push(
      debugKitRoute<void>(
        builder: (context) => DebugStateDetailsScreen(entry: entry),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: stateLog,
      builder: (context, _) {
        final entries = stateLog.entries.where(matches).toList();
        return DkPanelPage(
          title: const DkText('State', style: DkTextStyle.titleLg),
          body: Column(
            children: [
              Padding(
                padding: DkSpacing.space4.allInsets,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DkTextField(
                      placeholder: 'Search a name or a value',
                      prefixIcon: Icons.search,
                      onChanged: (query) => setState(() => searchQuery = query),
                    ),
                    DkSpacing.verticalSpaceSm,
                    DebugChoiceChips<DebugStateStatus?>(
                      choices: const [
                        null,
                        DebugStateStatus.loading,
                        DebugStateStatus.error,
                        DebugStateStatus.disposed,
                      ],
                      selectedChoice: selectedStatus,
                      labelOf: (status) => status?.label ?? 'All',
                      onSelected: (status) =>
                          setState(() => selectedStatus = status),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: entries.isEmpty
                    ? const Center(
                        child: DkText(
                          'Nothing recorded yet. Feed the State tool '
                          'from your state management (see README).',
                          textAlign: TextAlign.center,
                          style: DkTextStyle.caption,
                        ),
                      )
                    : ListView.builder(
                        padding: DkSpacing.space4.horizontalInsets,
                        itemCount: entries.length,
                        itemBuilder: (context, index) => DebugStateEntryTile(
                          entry: entries[index],
                          onTap: () => openEntry(entries[index]),
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
