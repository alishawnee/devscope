import 'dart:convert';

import 'package:flutter/foundation.dart';

/// A push notification made up in the panel, for the app to handle as a
/// real one (`DevScopeConfig.onTestNotification`).
@immutable
class DebugTestNotification {
  const DebugTestNotification({
    this.id = '',
    this.title,
    this.body,
    this.data = const {},
    this.isTapped = false,
  });

  /// Another one each time it is sent, as a push library's message id; set
  /// by the tool.
  final String id;
  final String? title;
  final String? body;

  /// The payload. Texts only, as Firebase delivers it: a map or a list in it
  /// is JSON text.
  final Map<String, String> data;

  /// Whether the user opened the app with it; false for one that comes while
  /// the app is open.
  final bool isTapped;
}

/// The payload typed as a JSON object, its values as texts; empty for an
/// empty [text]. Any other text throws a [FormatException] that says what to
/// enter instead.
Map<String, String> parseDebugNotificationData(String text) {
  if (text.trim().isEmpty) return const {};
  // An iPhone's keyboard types curly quotes, which JSON does not know; they
  // are kept in a text that is right with them.
  final decoded =
      _tryDecode(text) ?? _tryDecode(text.replaceAll(RegExp('[“”]'), '"'));
  if (decoded is! Map<String, Object?>) {
    throw const FormatException(
      'Enter a JSON object: {"link": "myapp://orders/5"}',
    );
  }
  return {
    for (final MapEntry(:key, :value) in decoded.entries)
      key: value is String ? value : jsonEncode(value),
  };
}

Object? _tryDecode(String text) {
  try {
    return jsonDecode(text);
  } on FormatException {
    return null;
  }
}
