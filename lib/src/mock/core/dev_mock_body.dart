import 'dart:convert';

/// [data], a request body as the app gave it to its client, as the JSON
/// value the client sends: a model becomes its `toJson()`, models inside
/// maps and lists too, so `when.body` reads their fields.
///
/// Null for what is not JSON (a stream, an object without `toJson()`); a
/// map or list that cannot be encoded is returned as it is.
Object? devMockJsonBody(Object? data) {
  if (_isJson(data)) return data;
  try {
    return jsonDecode(jsonEncode(data));
  } catch (_) {
    // Not encodable, or the app's own `toJson()` threw: the real client
    // reports that, the mocks only fail to match.
    return data is Map || data is List ? data : null;
  }
}

bool _isJson(Object? value) => switch (value) {
  null || String() || num() || bool() => true,
  final Map<Object?, Object?> map => map.values.every(_isJson),
  final List<Object?> list => list.every(_isJson),
  _ => false,
};
