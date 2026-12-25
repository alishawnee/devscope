import 'package:devscope/src/mock/core/dev_mock_duration.dart';
import 'package:devscope/src/mock/core/dev_mock_yaml.dart';

/// What happens to a request no endpoint answers.
///
/// New values may come in a minor release: give a `switch` over it a
/// default case.
enum DevMockUnmatchedKind {
  /// In the app: the request goes to the real network. The engine returns
  /// null.
  passthrough,

  /// A 404 JSON error saying no mock matched.
  error,

  /// The mock server forwards it to [DevMockUnmatched.proxyUrl]; the engine
  /// returns null, and in the app it is [passthrough].
  proxy,
}

/// The `unmatched:` policy: `passthrough`, `error`, or `{proxy: <url>}`.
final class DevMockUnmatched {
  /// Let unmatched requests reach the real network.
  const DevMockUnmatched.passthrough()
    : kind = DevMockUnmatchedKind.passthrough,
      proxyUrl = null;

  /// Answer unmatched requests with a 404 JSON error.
  const DevMockUnmatched.error()
    : kind = DevMockUnmatchedKind.error,
      proxyUrl = null;

  /// Forward unmatched requests to [proxyUrl] (mock server only).
  const DevMockUnmatched.proxy(String this.proxyUrl)
    : kind = DevMockUnmatchedKind.proxy;

  /// The policy.
  final DevMockUnmatchedKind kind;

  /// The real API's base URL, for [DevMockUnmatchedKind.proxy].
  final String? proxyUrl;

  /// The policy as written in dev_mocks.yaml.
  Object toJson() =>
      kind == DevMockUnmatchedKind.proxy ? {'proxy': proxyUrl} : kind.name;

  @override
  bool operator ==(Object other) =>
      other is DevMockUnmatched &&
      other.kind == kind &&
      other.proxyUrl == proxyUrl;

  @override
  int get hashCode => Object.hash(kind, proxyUrl);

  @override
  String toString() => 'DevMockUnmatched(${toJson()})';
}

/// How strictly mocks are checked for real-looking personal data.
enum DevMockRedactionMode {
  /// Real-looking data is an error: validate and import fail (default).
  strict,

  /// Real-looking data is a warning.
  warn,

  /// Not checked.
  off;

  /// The mode named [name], or null.
  static DevMockRedactionMode? byName(String name) =>
      values.where((mode) => mode.name == name).firstOrNull;
}

/// `defaults:` of dev_mocks.yaml: what a response that leaves them out gets.
final class DevMockDefaults {
  /// Defaults of [status], [delay] and [headers].
  DevMockDefaults({
    this.status = 200,
    this.delay,
    Map<String, String> headers = const {},
  }) : headers = Map.unmodifiable(headers);

  /// The status of a response without one.
  final int status;

  /// The delay of a response without one; null for none.
  final DevMockDelay? delay;

  /// Headers every response gets (its own headers win).
  final Map<String, String> headers;

  /// The defaults as written in dev_mocks.yaml.
  Map<String, Object?> toJson() => {
    if (delay != null) 'delay': delay!.toJson(),
    if (status != 200) 'status': status,
    if (headers.isNotEmpty) 'headers': headers,
  };
}

/// `server:` of dev_mocks.yaml: the local mock server.
final class DevMockServerSettings {
  /// Server settings.
  const DevMockServerSettings({
    this.port = 8080,
    this.host = '127.0.0.1',
    this.cors = true,
  });

  /// The port to listen on.
  final int port;

  /// The address to bind; `0.0.0.0` lets phones on the network connect.
  final String host;

  /// Whether to answer CORS preflights and add CORS headers.
  final bool cors;

  /// The settings as written in dev_mocks.yaml.
  Map<String, Object?> toJson() => {'port': port, 'host': host, 'cors': cors};
}

/// dev_mocks.yaml: the settings of a mock set.
final class DevMockManifest {
  /// The current format version.
  static const int currentVersion = 1;

  /// Settings with these values.
  DevMockManifest({
    this.version = currentVersion,
    this.name,
    DevMockDefaults? defaults,
    this.server = const DevMockServerSettings(),
    this.unmatched = const DevMockUnmatched.passthrough(),
    this.redaction = DevMockRedactionMode.strict,
    Map<String, String> fake = const {},
    List<String> allow = const [],
    this.basePath = '',
  }) : defaults = defaults ?? DevMockDefaults(),
       fake = Map.unmodifiable(fake),
       allow = List.unmodifiable(allow);

  /// The format version; only [currentVersion] is read.
  final int version;

  /// A name for people (`Shop API`).
  final String? name;

  /// What responses get when they leave a value out.
  final DevMockDefaults defaults;

  /// The local mock server's settings.
  final DevMockServerSettings server;

  /// What happens to requests no endpoint answers.
  final DevMockUnmatched unmatched;

  /// How strictly real-looking data is reported.
  final DevMockRedactionMode redaction;

  /// Fake values, used as `{{fake.<key>}}` and never reported as real data.
  final Map<String, String> fake;

  /// More values never reported as real data (test cards, sandbox phones).
  final List<String> allow;

  /// A prefix of every request path (`/api`), stripped before matching;
  /// empty for none.
  final String basePath;

  /// The settings as written in dev_mocks.yaml.
  Map<String, Object?> toJson() {
    final defaultsJson = defaults.toJson();
    final serverJson = server.toJson();
    return {
      'version': version,
      if (name != null) 'name': name,
      if (defaultsJson.isNotEmpty) 'defaults': defaultsJson,
      'server': serverJson,
      'unmatched': unmatched.toJson(),
      'redaction': redaction.name,
      if (fake.isNotEmpty) 'fake': fake,
      if (allow.isNotEmpty) 'allow': allow,
      if (basePath.isNotEmpty) 'basePath': basePath,
    };
  }

  /// dev_mocks.yaml.
  String toYaml() => DevMockYaml.encode(toJson());
}
