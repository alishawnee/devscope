import 'dart:async';

import 'package:flutter/foundation.dart';

/// One place the app keeps data on the device, shown in the Storage tool:
/// SharedPreferences, secure storage, a Hive box, a database table.
///
/// The kit depends on no storage library: the app gives it the functions
/// that read and change the data.
///
/// ```dart
/// DebugStorage(
///   name: 'Settings',
///   read: () => settings.readAll(),
///   write: (key, value) => settings.save(key, value),
///   remove: (key) => settings.delete(key),
/// )
/// ```
///
/// Keys are texts here. For a store with other keys (a Hive box filled with
/// `add` has numbers), turn them back in [write] and [remove].
@immutable
class DebugStorage {
  const DebugStorage({
    required this.name,
    required this.read,
    this.write,
    this.remove,
    this.hidesValues = false,
  });

  /// Shown in the tool; each storage needs its own.
  final String name;

  /// Every entry, by key; a value is shown masked. Called when the tool
  /// opens and on Reload. For a database table, one entry a row (its id as
  /// the key, the row's map as the value), and a limit on the rows.
  final FutureOr<Map<String, Object?>> Function() read;

  /// Saves a value a tester changed; null makes the storage read-only.
  ///
  /// The value has the type of the one it replaces: a `bool`, `int`,
  /// `double`, `String` or `List<String>`. Values of other types cannot be
  /// changed in the tool.
  final FutureOr<void> Function(String key, Object? value)? write;

  /// Deletes one entry; null leaves the tool without its Delete button.
  final FutureOr<void> Function(String key)? remove;

  /// Whether the tool shows only the keys, as for secure storage, where
  /// every value is a secret whatever its key is named.
  final bool hidesValues;
}
