import 'dart:convert';

import 'package:devscope/src/redaction/sensitive_data_redactor.dart';

/// The [user] the app gave, one row a field, masked by its name and content
/// like a request body. A field that holds a map or a list is shown as JSON.
Map<String, String> debugCurrentUserRows(Map<String, Object?> user) {
  final masked = SensitiveDataRedactor.standard.redactValue(user);
  if (masked is! Map) return const {};
  return {
    for (final MapEntry(:key, :value) in masked.entries)
      '$key': switch (value) {
        null || '' => '(none)',
        final String text => text,
        _ => jsonEncode(value, toEncodable: (item) => '$item'),
      },
  };
}
