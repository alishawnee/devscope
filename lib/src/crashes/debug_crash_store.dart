import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/crashes/debug_crash.dart';
import 'package:devscope/src/platform/debug_platform.dart';
import 'package:devscope/src/shared/debug_build_safe_notifier.dart';
import 'package:flutter/foundation.dart';

/// The recorded crashes, newest first, the last [capacity] only.
///
/// Unlike the rest of the kit, crashes are written to a file (masked, in
/// the app's private support folder, debug builds only; in memory on the
/// web): a crash that ends
/// the app would otherwise be lost before anyone saw it. Clearing them
/// deletes the file. Crashes older than [maxAge] are dropped when the file
/// is read.
class DebugCrashStore extends ChangeNotifier with DebugBuildSafeNotifier {
  DebugCrashStore({
    this.capacity = defaultCapacity,
    this.maxAge = defaultMaxAge,
    DebugTextFile? file,
    DateTime Function()? clock,
  }) : _file = file ?? DebugTextFile(fileName),
       _clock = clock ?? DateTime.now;

  static const int defaultCapacity = 20;

  /// How long a saved crash is kept, from its last occurrence.
  static const Duration defaultMaxAge = Duration(days: 7);
  static const String fileName = 'devscope_crashes.json';

  static final DebugCrashStore instance = DebugCrashStore();

  final int capacity;
  final Duration maxAge;
  final DebugTextFile _file;
  final DateTime Function() _clock;
  final List<DebugCrash> _crashes = [];
  Future<void> _pendingWrite = Future.value();
  int _unseenCount = 0;

  /// True after the file could not be read: writing then would replace an
  /// earlier run's crash nobody has seen.
  bool _readFailed = false;

  /// When the tester last opened the Crashes tool: the newest crash then.
  /// Saved with the crashes, so the ones already seen are not new again
  /// after a restart.
  DateTime? _seenUntil;

  /// The read-again-then-write in flight after a failed read, so writes
  /// asked for meanwhile share it instead of each reading the file again.
  Future<void>? _retryAfterFailedRead;

  /// Newest first.
  List<DebugCrash> get crashes => List.unmodifiable(_crashes);

  /// Crashes no one opened the Crashes tool for yet.
  int get unseenCount => _unseenCount;

  /// Reads the crashes of earlier runs. Call once at startup.
  ///
  /// A crash recorded while the file is read (the app failing on its first
  /// frame) is kept: the loaded crashes are merged in after it, newest
  /// first, and nothing is written until the read is done, so the file is
  /// never replaced before it was read.
  Future<void> load() => _loadFromFile();

  /// [load]; returns whether it already wrote the file (a damaged file is
  /// replaced at once), so a caller does not write it a second time.
  Future<bool> _loadFromFile() async {
    final loadDone = Completer<void>();
    final writesBefore = _pendingWrite;
    // Writes asked for meanwhile wait until the merged list is known.
    _pendingWrite = _pendingWrite.then((_) => loadDone.future);
    _isWriteQueued = false;
    var isFileDamaged = false;
    var hadExpiredCrashes = false;
    try {
      await writesBefore;
      final text = await _readText();
      if (text == null) return false;
      final contents = _decodeFile(text);
      if (contents == null) {
        isFileDamaged = true;
        return true;
      }
      final cutoff = _clock().subtract(maxAge);
      final kept = [
        for (final crash in contents.crashes)
          if (crash.lastAt.isAfter(cutoff)) crash,
      ];
      hadExpiredCrashes = kept.length < contents.crashes.length;
      _mergeFromFile(kept, seenUntil: contents.seenUntil);
      return hadExpiredCrashes;
    } finally {
      loadDone.complete();
      // Replaced with the crashes of this run (deleted when there are
      // none), so saving goes on; or written again without the crashes
      // past [maxAge].
      if (isFileDamaged || hadExpiredCrashes) await _write();
    }
  }

  /// The file's text, or null when there is none or it could not be read.
  Future<String?> _readText() async {
    try {
      final text = await _file.read();
      _readFailed = false;
      return text;
    } catch (error, stackTrace) {
      // A plugin not ready yet, a locked folder: the file may hold an
      // earlier run's crash, so it is not written until a read succeeds
      // (see [_write]).
      _readFailed = true;
      DebugKitRuntime.talker.warning(
        'Debug crashes: the saved crashes could not be read',
        error,
        stackTrace,
      );
      return null;
    }
  }

  /// The crashes saved in [text], with when they were last looked at; null
  /// when the file cannot be used: cut off by the crash, or naming something
  /// this version does not know (a crash source from a newer kit).
  ///
  /// Two layouts are read: `{"crashes": [...], "seenUntil": ...}`, written
  /// now, and a plain list of crashes, written by kits before the seen date
  /// was saved. The list is still read so updating the kit keeps the
  /// crashes saved before; this branch can go at the next major version.
  static ({List<DebugCrash> crashes, DateTime? seenUntil})? _decodeFile(
    String text,
  ) {
    try {
      final decoded = jsonDecode(text);
      final (crashesJson, seenUntilText) = switch (decoded) {
        {'crashes': final List<dynamic> crashes} => (
          crashes,
          decoded['seenUntil'],
        ),
        final List<dynamic> crashes => (crashes, null),
        _ => throw FormatException('Not a crashes file', text),
      };
      return (
        crashes: [
          for (final json in crashesJson)
            DebugCrash.fromJson(json as Map<String, dynamic>),
        ],
        seenUntil: seenUntilText is String
            ? DateTime.parse(seenUntilText)
            : null,
      );
    } on FormatException catch (error, stackTrace) {
      return _reportDamagedFile(error, stackTrace);
    } on TypeError catch (error, stackTrace) {
      return _reportDamagedFile(error, stackTrace);
    } on ArgumentError catch (error, stackTrace) {
      return _reportDamagedFile(error, stackTrace);
    }
  }

  static Null _reportDamagedFile(Object error, StackTrace stackTrace) {
    DebugKitRuntime.talker.warning(
      'Debug crashes: the saved crashes file is damaged; replacing it',
      error,
      stackTrace,
    );
    return null;
  }

  /// Adds the crashes [loaded] from the file that this run does not have,
  /// newest first, and counts those after [seenUntil] as new.
  void _mergeFromFile(List<DebugCrash> loaded, {DateTime? seenUntil}) {
    final ownSeenUntil = _seenUntil;
    if (seenUntil != null &&
        (ownSeenUntil == null || seenUntil.isAfter(ownSeenUntil))) {
      _seenUntil = seenUntil;
    }
    final knownIds = {for (final crash in _crashes) crash.id};
    final fromFile = [
      for (final crash in loaded)
        if (!knownIds.contains(crash.id)) crash,
    ];
    if (fromFile.isEmpty) return;
    final merged = [..._crashes, ...fromFile]
      ..sort((first, second) => second.at.compareTo(first.at));
    _crashes
      ..clear()
      ..addAll(merged.take(capacity));
    // Only crashes after the tester last opened the Crashes tool are new.
    final newSeenUntil = _seenUntil;
    final unseenFromFile = fromFile
        .where(
          (crash) => newSeenUntil == null || crash.lastAt.isAfter(newSeenUntil),
        )
        .length;
    _unseenCount = math.min(_unseenCount + unseenFromFile, _crashes.length);
    notifyListenersSafely();
  }

  /// Reads the file again (merging its crashes in), and writes only once
  /// that succeeded, unless the read already replaced a damaged file.
  Future<void> _readAgainThenWrite() async {
    final hasWritten = await _loadFromFile();
    if (!_readFailed && !hasWritten) await _write();
  }

  /// How long after its last occurrence the same bug counts as a repeat.
  static const Duration _repeatWindow = Duration(seconds: 5);

  /// How often the repeats alone are saved: an error on every frame must
  /// not write the file on every frame.
  static const Duration _repeatSaveInterval = Duration(seconds: 1);

  DateTime? _repeatSavedAt;

  /// Keeps [crash]; the same bug again within 5 seconds of its last
  /// occurrence only counts once more, so errors repeating on every frame,
  /// in turns too, stay one entry each instead of pushing the other crashes
  /// out. The saved count of repeats can be up to a second behind.
  void add(DebugCrash crash) {
    final signature = crash.signature;
    final repeated = _crashes.indexWhere(
      (known) =>
          crash.at.difference(known.lastAt) < _repeatWindow &&
          known.signature == signature,
    );
    if (repeated >= 0) {
      _crashes[repeated] = _crashes[repeated].withOneMoreOccurrence(
        lastAt: crash.at,
      );
      final savedAt = _repeatSavedAt;
      if (savedAt != null &&
          crash.at.difference(savedAt).abs() < _repeatSaveInterval) {
        notifyListenersSafely();
        return;
      }
      _repeatSavedAt = crash.at;
    } else {
      _crashes.insert(0, crash);
      if (_crashes.length > capacity) _crashes.removeLast();
      _unseenCount = math.min(_unseenCount + 1, _crashes.length);
    }
    notifyListenersSafely();
    _write();
  }

  void markSeen() {
    if (_unseenCount == 0) return;
    _unseenCount = 0;
    _seenUntil = _newestLastAt();
    notifyListenersSafely();
    _write();
  }

  DateTime? _newestLastAt() {
    DateTime? newest;
    for (final crash in _crashes) {
      if (newest == null || crash.lastAt.isAfter(newest)) newest = crash.lastAt;
    }
    return newest;
  }

  /// Drops the crashes in memory and leaves the file as it is; for
  /// `DevScope.reset`.
  void forgetInMemory() {
    _crashes.clear();
    _unseenCount = 0;
    _seenUntil = null;
    notifyListenersSafely();
  }

  Future<void> clear() async {
    _crashes.clear();
    _unseenCount = 0;
    _seenUntil = null;
    notifyListenersSafely();
    await _write();
  }

  /// Drops every crash, in memory and on disk, also when the file could not
  /// be read before; for `DevScope.clearPersistedData`.
  Future<void> clearPersisted() async {
    await flush();
    _readFailed = false;
    await clear();
  }

  /// Waits for the last write, a retry after a failed read included; for
  /// tests.
  @visibleForTesting
  Future<void> flush() async {
    await _retryAfterFailedRead;
    await _pendingWrite;
  }

  /// Whether the last of [_pendingWrite] is a write that has not started:
  /// it will write what changes until then too.
  bool _isWriteQueued = false;

  Future<void> _write() {
    if (_readFailed) {
      return _retryAfterFailedRead ??= _readAgainThenWrite().whenComplete(
        () => _retryAfterFailedRead = null,
      );
    }
    // One write at a time, in order, each writing the crashes as they are
    // when it runs, so the file always holds the latest (merged) list.
    if (_isWriteQueued) return _pendingWrite;
    _isWriteQueued = true;
    return _pendingWrite = _pendingWrite.then((_) async {
      _isWriteQueued = false;
      try {
        if (_crashes.isEmpty) {
          await _file.delete();
          return;
        }
        final seenUntil = _seenUntil;
        await _file.write(
          jsonEncode({
            if (seenUntil != null)
              'seenUntil': seenUntil.toUtc().toIso8601String(),
            'crashes': [for (final crash in _crashes) crash.toJson()],
          }),
        );
      } catch (error, stackTrace) {
        // A full disk or a missing folder must never crash the app again.
        DebugKitRuntime.talker.warning(
          'Debug crashes: the crashes could not be saved',
          error,
          stackTrace,
        );
      }
    });
  }
}
