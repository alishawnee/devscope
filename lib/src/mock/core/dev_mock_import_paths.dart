/// Turns URLs, names and recorded paths into mock paths, ids and names.
abstract final class DevMockImportPaths {
  static final RegExp _variable = RegExp(r'\{\{\s*([^{}\s]+)\s*\}\}');
  static final RegExp _scheme = RegExp(r'^[A-Za-z][A-Za-z0-9+.\-]*://[^/]*');
  static final RegExp _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
    r'[0-9a-fA-F]{12}$',
  );
  static final RegExp _number = RegExp(r'^\d+$');
  static final RegExp _longHex = RegExp(r'^[0-9a-fA-F]{16,}$');

  /// The path of [url] for a mock: `{{baseUrl}}/v1/users/:id?x=1` is
  /// `/v1/users/{id}`.
  ///
  /// A leading `{{var}}` is the base URL: replaced by [variables]' value
  /// (whose path is kept) or dropped. Other `{{var}}`s are replaced by
  /// their value, or become `{var}` path parameters; `:name` segments
  /// become `{name}`. Scheme, host, query and fragment are dropped.
  static String pathOf(String url, {Map<String, String> variables = const {}}) {
    var text = url.trim();
    final leading = RegExp(r'^\{\{\s*([^{}\s]+)\s*\}\}').firstMatch(text);
    if (leading != null) {
      final value = variables[leading.group(1)];
      text = (value ?? '') + text.substring(leading.end);
    }
    text = text.replaceAllMapped(
      _variable,
      (match) => variables[match.group(1)] ?? '{${match.group(1)}}',
    );
    text = text.replaceFirst(_scheme, '');
    final cut = text.indexOf(RegExp('[?#]'));
    if (cut >= 0) text = text.substring(0, cut);
    final segments = <String>[];
    for (final segment in text.split('/')) {
      if (segment.isEmpty) continue;
      if (segment.startsWith(':') && segment.length > 1) {
        segments.add('{${paramName(segment.substring(1))}}');
      } else if (RegExp(r'^\{[^{}]*\}$').hasMatch(segment)) {
        segments.add(
          '{${paramName(segment.substring(1, segment.length - 1))}}',
        );
      } else {
        segments.add(segment);
      }
    }
    return '/${segments.join('/')}';
  }

  /// [path] with ids (numbers, UUIDs, long hex) turned into `{id}`
  /// parameters: `/v1/orders/42/items/7` is `/v1/orders/{id}/items/{id2}`.
  static String generalize(String path) {
    var count = 0;
    final segments = [
      for (final segment in path.split('/'))
        if (_isId(segment)) '{id${++count == 1 ? '' : count}}' else segment,
    ];
    return segments.join('/');
  }

  static bool _isId(String segment) =>
      _number.hasMatch(segment) ||
      _uuid.hasMatch(segment) ||
      _longHex.hasMatch(segment);

  /// [name] as a path parameter or state name: letters, digits and `_`,
  /// not starting with a digit.
  static String paramName(String name) {
    var cleaned = name.replaceAll(RegExp('[^A-Za-z0-9_]'), '_');
    if (cleaned.isEmpty) return 'param';
    if (RegExp('^[0-9]').hasMatch(cleaned)) cleaned = 'p$cleaned';
    return cleaned;
  }

  /// [text] as an id part: lower case words joined by `_`
  /// (`Login OTP` is `login_otp`, `getUserById` is `get_user_by_id`).
  static String slug(String text) {
    final words = text
        .replaceAllMapped(
          RegExp('([a-z0-9])([A-Z])'),
          (match) => '${match.group(1)}_${match.group(2)}',
        )
        .toLowerCase()
        .replaceAll(RegExp('[^a-z0-9]+'), '_')
        .replaceAll(RegExp('^_+|_+\$'), '');
    return words;
  }

  /// An endpoint id from [parts] (folders then name): each part slugged,
  /// joined by `.`; [fallback] when nothing is left.
  static String id(Iterable<String> parts, {required String fallback}) {
    final slugs = [
      for (final part in parts)
        if (slug(part).isNotEmpty) slug(part),
    ];
    if (slugs.isEmpty) {
      final cleaned = slug(fallback);
      return cleaned.isEmpty ? 'endpoint' : cleaned;
    }
    return slugs.join('.');
  }

  /// An id for [method] [path] when the source names nothing:
  /// `GET /v1/orders/{id}` is `v1.orders.id.get`.
  static String idForRoute(String method, String path) => id([
    for (final segment in path.split('/'))
      if (segment.isNotEmpty) segment,
    method,
  ], fallback: 'root_${method.toLowerCase()}');

  /// A response name from [status] when the source names none.
  static String statusName(int status) => switch (status) {
    200 => 'ok',
    201 => 'created',
    202 => 'accepted',
    204 => 'no_content',
    301 || 302 || 303 || 307 || 308 => 'redirect',
    304 => 'not_modified',
    400 => 'bad_request',
    401 => 'unauthorized',
    403 => 'forbidden',
    404 => 'not_found',
    409 => 'conflict',
    422 => 'unprocessable',
    423 => 'locked',
    429 => 'too_many_requests',
    500 => 'server_error',
    502 => 'bad_gateway',
    503 => 'unavailable',
    504 => 'gateway_timeout',
    _ => 'status_$status',
  };
}
