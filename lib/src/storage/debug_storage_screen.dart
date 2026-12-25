import 'dart:async';

import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/storage/debug_storage.dart';
import 'package:devscope/src/storage/debug_storage_entry.dart';
import 'package:devscope/src/storage/debug_storage_entry_screen.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/debug_kit_route.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_choice_chips.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The entries of each storage the app gave the kit, masked and searchable.
/// Tapping one opens it, to copy, change or delete it.
class DebugStorageScreen extends StatefulWidget {
  const DebugStorageScreen({super.key, this.storages});

  /// The configured ones when null.
  final List<DebugStorage>? storages;

  /// How long a storage has to be read.
  static const Duration readTimeout = Duration(seconds: 10);

  @override
  State<DebugStorageScreen> createState() => _DebugStorageScreenState();
}

class _DebugStorageScreenState extends State<DebugStorageScreen>
    with DebugDarkModeWhileOpen {
  late final List<DebugStorage> storages =
      widget.storages ?? DebugKitRuntime.config.storages;
  int selectedIndex = 0;
  String searchQuery = '';

  /// Null while the storage is read.
  List<DebugStorageEntry>? entries;
  bool hasFailed = false;

  /// Counts the reads: an answer of an earlier one is dropped.
  int readCount = 0;

  DebugStorage get storage => storages[selectedIndex];

  @override
  void initState() {
    super.initState();
    if (storages.isNotEmpty) unawaited(load());
  }

  Future<void> load() async {
    final read = ++readCount;
    final source = storage;
    List<DebugStorageEntry>? loaded;
    try {
      final values = await Future.sync(
        source.read,
      ).timeout(DebugStorageScreen.readTimeout);
      loaded = [
        for (final MapEntry(:key, :value) in values.entries)
          DebugStorageEntry(
            key: key,
            value: value,
            isHidden: source.hidesValues,
          ),
      ];
    } catch (error, stackTrace) {
      DebugKitRuntime.talker.warning(
        'Debug storage: ${source.name} could not be read',
        SensitiveDataRedactor.standard.redactText('$error'),
        stackTrace,
      );
    }
    if (!mounted || read != readCount) return;
    setState(() {
      entries = loaded ?? const [];
      hasFailed = loaded == null;
    });
  }

  void select(int index) {
    setState(() {
      selectedIndex = index;
      entries = null;
      hasFailed = false;
    });
    unawaited(load());
  }

  Future<void> openEntry(DebugStorageEntry entry) async {
    final change = await Navigator.of(context).push<String>(
      debugKitRoute<String>(
        builder: (context) => DebugStorageEntryScreen(
          storage: storage,
          entry: entry,
          onChanged: () {
            if (mounted) unawaited(load());
          },
        ),
      ),
    );
    if (change == null || !mounted) return;
    DkToast.showSuccess(context, change);
  }

  @override
  Widget build(BuildContext context) {
    final query = searchQuery.trim().toLowerCase();
    final shownEntries = [
      for (final entry in entries ?? const <DebugStorageEntry>[])
        if (query.isEmpty || entry.searchText.contains(query)) entry,
    ];
    return DkPanelPage(
      title: const DkText('Storage', style: DkTextStyle.titleLg),
      actions: [
        DkIconButton.sm(
          icon: Icons.refresh,
          tooltip: 'Reload',
          iconColor: DkColors.white,
          onPressed: storages.isEmpty ? null : load,
        ),
      ],
      body: Column(
        children: [
          Padding(
            padding: DkSpacing.space4.allInsets,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (storages.length > 1) ...[
                  DebugChoiceChips<int>(
                    choices: [
                      for (var index = 0; index < storages.length; index++)
                        index,
                    ],
                    selectedChoice: selectedIndex,
                    labelOf: (index) => storages[index].name,
                    onSelected: select,
                  ),
                  DkSpacing.verticalSpaceSm,
                ],
                DkTextField(
                  placeholder: 'Search a key or a value',
                  prefixIcon: Icons.search,
                  onChanged: (text) => setState(() => searchQuery = text),
                ),
              ],
            ),
          ),
          Expanded(
            child: shownEntries.isEmpty
                ? Center(
                    child: DkText(
                      emptyText,
                      textAlign: TextAlign.center,
                      style: DkTextStyle.caption,
                    ),
                  )
                : ListView.builder(
                    padding: DkSpacing.space4.horizontalInsets,
                    itemCount: shownEntries.length,
                    itemBuilder: (context, index) => _DebugStorageEntryTile(
                      entry: shownEntries[index],
                      onTap: () => openEntry(shownEntries[index]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  String get emptyText {
    if (storages.isEmpty) {
      return 'No storage yet. Give the kit one with '
          'DevScopeConfig.storages (see the docs).';
    }
    if (hasFailed) return '${storage.name} could not be read (see Logs).';
    final loaded = entries;
    if (loaded == null) return 'Reading ${storage.name}…';
    return loaded.isEmpty
        ? '${storage.name} is empty.'
        : 'No entry matches the search.';
  }
}

class _DebugStorageEntryTile extends StatelessWidget {
  const _DebugStorageEntryTile({required this.entry, required this.onTap});

  final DebugStorageEntry entry;
  final VoidCallback onTap;

  /// A long value is cut before it is laid out.
  static const int _previewLength = 200;

  @override
  Widget build(BuildContext context) {
    final text = entry.shownText;
    final preview = String.fromCharCodes(text.runes.take(_previewLength));
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: DkSpacing.space2.verticalInsets,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DkText(
                    entry.shownKey,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DkTextStyle.bodyMedium,
                  ),
                  DkText(
                    preview.replaceAll(RegExp(r'\s+'), ' '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DkTextStyle.caption,
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right,
              size: DkIconSize.sm,
              color: DkColors.gray500,
            ),
          ],
        ),
      ),
    );
  }
}
