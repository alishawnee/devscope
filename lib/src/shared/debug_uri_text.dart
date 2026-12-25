import 'dart:convert';

/// [component] of a URL percent-decoded: as UTF-8, else as Latin-1 (`%E9`,
/// how older servers write `é`), else as written. Never throws, which
/// `Uri.decodeComponent` does for anything but UTF-8. With [isQuery], `+`
/// is a space.
String debugDecodeUriText(String component, {bool isQuery = false}) {
  if (!component.contains('%') && !(isQuery && component.contains('+'))) {
    return component;
  }
  for (final encoding in const [utf8, latin1]) {
    try {
      return isQuery
          ? Uri.decodeQueryComponent(component, encoding: encoding)
          // `decodeComponent` reads UTF-8 only: a `+` is kept by escaping it.
          : Uri.decodeQueryComponent(
              component.replaceAll('+', '%2B'),
              encoding: encoding,
            );
    } on FormatException {
      continue;
    } on ArgumentError {
      continue;
    }
  }
  return component;
}

/// [uri]'s query parameters, every value of a repeated one, as
/// `Uri.queryParametersAll` gives them, but never throwing for a value
/// that is not UTF-8.
Map<String, List<String>> debugQueryParametersOf(Uri uri) {
  try {
    return uri.queryParametersAll;
  } on FormatException {
    // Read below.
  } on ArgumentError {
    // Read below.
  }
  return debugFormFieldsOf(uri.query);
}

/// The fields of a query or a form-urlencoded body ([text]), every value of
/// a repeated one. A field with a wrong escape is kept as written.
Map<String, List<String>> debugFormFieldsOf(String text) {
  final parameters = <String, List<String>>{};
  for (final part in text.split('&')) {
    if (part.isEmpty) continue;
    final equals = part.indexOf('=');
    final name = equals < 0 ? part : part.substring(0, equals);
    final value = equals < 0 ? '' : part.substring(equals + 1);
    parameters
        .putIfAbsent(debugDecodeUriText(name, isQuery: true), () => [])
        .add(debugDecodeUriText(value, isQuery: true));
  }
  return parameters;
}

/// [url] (or a path) with its escapes read, part by part, for matching what
/// a tester types: `/v1/%D9%85%D9%84%D9%81` is `/v1/ملف`.
String debugReadableUrl(String url) => url.contains('%')
    ? url.splitMapJoin(RegExp('[/?&=#]'), onNonMatch: debugDecodeUriText)
    : url;
