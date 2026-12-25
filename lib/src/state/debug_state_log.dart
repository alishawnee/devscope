import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/shared/debug_build_safe_notifier.dart';
import 'package:devscope/src/shared/debug_text_cut.dart';
import 'package:flutter/foundation.dart';
// Prefixed: Flutter's foundation exports `internal` only in recent
// versions, and the floor is 3.44.
import 'package:meta/meta.dart' as meta;

/// Where a piece of app state is now.
enum DebugStateStatus {
  data,
  loading,
  error,
  disposed;

  String get label => switch (this) {
    data => 'Data',
    loading => 'Loading',
    error => 'Error',
    disposed => 'Disposed',
  };
}

/// One value a piece of state held, masked and cut short.
@immutable
class DebugStateChange {
  const DebugStateChange({
    required this.at,
    required this.status,
    required this.summary,
    this.stackTrace,
  });

  final DateTime at;
  final DebugStateStatus status;
  final String summary;

  /// Where an error was thrown, masked and cut short; null for a value.
  final String? stackTrace;
}

/// What the State tool knows about one piece of state (a provider, a bloc,
/// a controller, a notifier).
class DebugStateEntry {
  DebugStateEntry({required this.label, required this.firstSeenAt});

  final String label;
  final DateTime firstSeenAt;

  /// The newest change last; at most [DebugStateLog.maxChanges].
  final List<DebugStateChange> changes = [];
  int updateCount = 0;

  DebugStateChange? get latest => changes.isEmpty ? null : changes.last;
  DebugStateStatus get status => latest?.status ?? DebugStateStatus.loading;
  DateTime get lastChangedAt => latest?.at ?? firstSeenAt;
}

/// The live state of the app for the State tool: each piece's status, its
/// last values (masked) and how often it changed. In memory only.
///
/// It works with any state management. Feed it from the library's own
/// observer (a Riverpod `ProviderObserver`, see the README), or with
/// [DebugStateWatch.watch] (a Bloc, a GetX value, a notifier, a stream). A
/// piece is told apart by its `key` object (the provider, the bloc, the
/// notifier).
///
/// Every `record` call is a no-op when the kit is off (also when a test
/// turned it off with `DebugKitRuntime.isEnabledOverride`, or a QA build is
/// inert) and when the State tool is hidden (`state` in
/// `DevScopeConfig.hiddenModuleIds`), as for the Timeline and the network
/// tools.
class DebugStateLog extends ChangeNotifier with DebugBuildSafeNotifier {
  DebugStateLog({this._clock = DateTime.now});

  static final DebugStateLog instance = DebugStateLog();

  /// The values kept per piece of state.
  static const int maxChanges = 5;

  /// The longest value summary kept.
  static const int maxSummaryLength = 2000;

  /// The most pieces followed; the one changed longest ago goes first.
  static const int maxEntries = 400;

  final DateTime Function() _clock;

  /// Each source's entry id, by identity: a GetX `Rx` or an `Equatable`
  /// source compares by its value, which changes, so equality would split
  /// one source into many entries. An `Expando` holds the source weakly, so
  /// the log never keeps a disposed Bloc or notifier (and all it refers to)
  /// alive.
  final Expando<int> _sourceIds = Expando('DebugStateLog source id');

  /// Ids of keys an `Expando` cannot hold (strings, numbers, booleans,
  /// records), by equality: they are values, with nothing to keep alive.
  final Map<Object, int> _valueKeyIds = {};

  int _nextId = 0;

  /// The entries by their source's id; no reference to the source itself.
  final Map<int, DebugStateEntry> _entries = {};

  /// Most recently changed first.
  List<DebugStateEntry> get entries => _entries.values.toList()
    ..sort(
      (first, second) => second.lastChangedAt.compareTo(first.lastChangedAt),
    );

  /// Whether the State tool records now: the kit runs
  /// ([DebugKitRuntime.isEnabled]) and the `state` tool is not hidden.
  @meta.internal
  static bool get isRecording =>
      DebugKit.isEnabled &&
      DebugKitRuntime.isEnabled &&
      !DebugKitRuntime.isHidden(DebugBuiltInModuleIds.state);

  /// [key] now holds [value] (shown as its masked `toString`).
  void recordValue(
    Object key, {
    required String label,
    Object? value,
    DebugStateStatus status = DebugStateStatus.data,
  }) {
    if (!DebugKit.isEnabled || !isRecording) return;
    _record(
      key,
      label,
      status,
      status == DebugStateStatus.loading ? 'Loading' : summarize('$value'),
    );
  }

  /// [key] failed with [error], thrown at [stackTrace].
  void recordError(
    Object key, {
    required String label,
    required Object error,
    StackTrace? stackTrace,
  }) {
    if (!DebugKit.isEnabled || !isRecording) return;
    _record(
      key,
      label,
      DebugStateStatus.error,
      summarize('$error'),
      stackTrace: stackTrace == null ? null : summarize('$stackTrace'),
    );
  }

  /// [key] was disposed (closed, unmounted); its last value is kept.
  void recordDisposed(Object key) {
    if (!DebugKit.isEnabled || !isRecording) return;
    final id = _existingIdOf(key);
    final entry = id == null ? null : _entries[id];
    if (entry == null || entry.status == DebugStateStatus.disposed) return;
    _addChange(
      entry,
      DebugStateChange(
        at: _clock(),
        status: DebugStateStatus.disposed,
        summary: entry.latest?.summary ?? '',
      ),
    );
  }

  void clear() {
    _entries.clear();
    _valueKeyIds.clear();
    notifyListenersAfterBurst();
  }

  /// Whether the log holds an entry for [key]; for tests.
  @visibleForTesting
  bool hasEntryFor(Object key) {
    final id = _existingIdOf(key);
    return id != null && _entries.containsKey(id);
  }

  static bool _isValueKey(Object key) =>
      key is String || key is num || key is bool || key is Record;

  int? _existingIdOf(Object key) =>
      _isValueKey(key) ? _valueKeyIds[key] : _sourceIds[key];

  int _idOf(Object key) {
    if (_isValueKey(key)) return _valueKeyIds[key] ??= _nextId++;
    return _sourceIds[key] ??= _nextId++;
  }

  void _record(
    Object key,
    String label,
    DebugStateStatus status,
    String summary, {
    String? stackTrace,
  }) {
    final id = _idOf(key);
    var entry = _entries[id];
    if (entry == null) {
      // Room is made before the insert: `putIfAbsent` must not see the map
      // change inside its callback.
      _dropOldestIfFull();
      entry = _entries[id] = DebugStateEntry(
        label: label,
        firstSeenAt: _clock(),
      );
    }
    entry.updateCount++;
    _addChange(
      entry,
      DebugStateChange(
        at: _clock(),
        status: status,
        summary: summary,
        stackTrace: stackTrace,
      ),
    );
  }

  void _addChange(DebugStateEntry entry, DebugStateChange change) {
    entry.changes.add(change);
    if (entry.changes.length > maxChanges) entry.changes.removeAt(0);
    notifyListenersAfterBurst();
  }

  void _dropOldestIfFull() {
    if (_entries.length < maxEntries) return;
    final oldest = _entries.entries.reduce(
      (first, second) =>
          first.value.lastChangedAt.isBefore(second.value.lastChangedAt)
          ? first
          : second,
    );
    _entries.remove(oldest.key);
    _valueKeyIds.removeWhere((_, id) => id == oldest.key);
  }

  /// [text] masked and cut to [maxSummaryLength].
  ///
  /// A long text (a list state's `toString`) is cut to four times that
  /// before it is masked, so it is not masked whole on every change; the
  /// word the cut falls in is dropped, so no secret is kept half masked
  /// (unless one word fills the whole part, which is then cut where it
  /// ends). No cut splits a character made of two UTF-16 code units.
  @meta.internal
  static String summarize(String text) {
    final masked = SensitiveDataRedactor.standard.redactText(
      _cutBeforeMasking(text),
    );
    if (masked.length <= maxSummaryLength) return masked;
    return '${masked.substring(0, debugSafeCutEnd(masked, maxSummaryLength - 1))}…';
  }

  static String _cutBeforeMasking(String text) {
    const maxMaskedLength = maxSummaryLength * 4;
    if (text.length <= maxMaskedLength) return text;
    var end = maxMaskedLength;
    while (end > 0 && !_isWordBreak(text.codeUnitAt(end - 1))) {
      end--;
    }
    if (end == 0) end = maxMaskedLength;
    return text.substring(0, debugSafeCutEnd(text, end));
  }

  /// A space, a line break or punctuation that ends a value in a
  /// `toString`: `,`, `;`, `(`, `)`, `[`, `]`, `{`, `}`, `"` or `'`.
  static bool _isWordBreak(int codeUnit) =>
      codeUnit <= 0x20 || _wordBreakCharacters.contains(codeUnit);

  static final Set<int> _wordBreakCharacters = ',;()[]{}"\''.codeUnits.toSet();
}
