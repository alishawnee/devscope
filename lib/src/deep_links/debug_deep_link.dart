import 'dart:convert';

import 'package:devscope/src/redaction/debug_http_redactor.dart';

/// The link [text] holds: one with a scheme (`myapp://orders/5`,
/// `https://example.com/orders/5`) or an in-app path (`/orders/5`); null
/// when it holds none.
Uri? parseDebugDeepLink(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty || trimmed.contains(RegExp(r'\s'))) return null;
  final link = Uri.tryParse(trimmed);
  if (link == null) return null;
  if (!link.hasScheme) {
    return trimmed.startsWith('/') && !link.hasAuthority ? link : null;
  }
  final leadsSomewhere =
      link.host.isNotEmpty || link.path.isNotEmpty || link.hasQuery;
  return leadsSomewhere ? link : null;
}

/// [link] as the panel shows it, its secrets masked.
String maskedDebugDeepLink(Uri link) =>
    const DebugHttpRedactor().redactUrl(link);

/// The link in the [data] of a notification, by the names backends give it
/// (`link`, `deep_link`, `action_url`, `route`…): in [data] itself first,
/// then in the maps and JSON texts inside it. Null when there is none.
Uri? debugDeepLinkIn(Map<Object?, Object?> data) => _linkIn(data, 0);

Uri? _linkIn(Map<Object?, Object?> data, int depth) {
  final values = {
    for (final MapEntry(:key, :value) in data.entries)
      if (key is String)
        key.toLowerCase().replaceAll(RegExp('[^a-z]'), ''): value,
  };
  for (final name in _linkNames) {
    final link = switch (values[name]) {
      final Uri link => link,
      final String text => parseDebugDeepLink(text),
      _ => null,
    };
    if (link != null) return link;
  }
  if (depth == _maxNesting) return null;
  for (final value in data.values) {
    final nested = value is String ? _jsonIn(value) : value;
    if (nested is! Map) continue;
    final link = _linkIn(nested, depth + 1);
    if (link != null) return link;
  }
  return null;
}

/// [value] (a payload) with the links in it masked as [maskedDebugDeepLink]
/// does: masking a payload as plain data leaves the password of
/// `myapp://user:password@…` and a token in a path readable. A text with
/// nothing to mask is kept as it was sent.
Object? maskDebugLinksIn(Object? value) => _maskLinksIn(value, 0);

Object? _maskLinksIn(Object? value, int depth) => switch (value) {
  // Deeper than any payload: a map that holds itself.
  _ when depth > 32 => value,
  final Map<Object?, Object?> map => {
    for (final MapEntry(:key, value: item) in map.entries)
      key: _maskLinksIn(item, depth + 1),
  },
  final List<Object?> list => [
    for (final item in list) _maskLinksIn(item, depth + 1),
  ],
  final Uri link => maskedDebugDeepLink(link),
  final String text => _maskLinksInText(text, depth),
  _ => value,
};

String _maskLinksInText(String text, int depth) {
  final link = parseDebugDeepLink(text);
  if (link != null) {
    final masked = maskedDebugDeepLink(link);
    return masked == '$link' ? text : masked;
  }
  final json = _jsonIn(text);
  if (json == null) return text;
  final written = jsonEncode(json);
  final masked = jsonEncode(_maskLinksIn(json, depth + 1));
  return masked == written ? text : masked;
}

/// The JSON object or list [text] holds; null when it holds none.
Object? _jsonIn(String text) {
  final trimmed = text.trimLeft();
  if (!trimmed.startsWith('{') && !trimmed.startsWith('[')) return null;
  try {
    return jsonDecode(trimmed);
  } on FormatException {
    return null;
  }
}

/// How deep in a payload a link is looked for.
const int _maxNesting = 4;

const List<String> _linkNames = [
  'deeplink',
  'deeplinkurl',
  'applink',
  'link',
  'linkurl',
  'actionurl',
  'actionlink',
  'clickaction',
  'targeturl',
  'launchurl',
  'target',
  'route',
  'path',
  'url',
  'uri',
];
