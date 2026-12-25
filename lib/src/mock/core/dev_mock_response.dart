import 'package:devscope/src/mock/core/dev_mock_duration.dart';
import 'package:devscope/src/mock/core/dev_mock_matcher.dart';
import 'package:devscope/src/mock/core/dev_mock_yaml.dart';
import 'package:meta/meta.dart';

/// A network failure a mock answers with instead of a response.
///
/// New values may come in a minor release: give a `switch` over it a
/// default case.
enum DevMockFault {
  /// The request never gets an answer: the client's timeout fires.
  timeout,

  /// The connection is dropped mid-request.
  connectionReset,

  /// The device has no network.
  offline,

  /// A response with the status and headers but no body at all.
  emptyResponse;

  /// The fault named [name] in a mock file, or null.
  static DevMockFault? byName(String name) =>
      values.where((fault) => fault.name == name).firstOrNull;
}

/// Whether an answer of [status] never has a body: 1xx, 204 and 304. Bytes
/// sent after one would be read as the start of the next answer.
@internal
bool devMockStatusHasNoBody(int status) =>
    status < 200 || status == 204 || status == 304;

/// How `setState` changes one state key.
enum DevMockStateOp {
  /// Adds 1 (a missing or non-number value counts as 0).
  increment,

  /// Subtracts 1.
  decrement,

  /// Back to the key's initial value.
  reset,

  /// Sets the value ([DevMockStateUpdate.value]).
  set,

  /// Adds [DevMockStateUpdate.value], a number.
  add,
}

/// One `setState` change: `increment`, `decrement`, `reset`, a value,
/// `{add: 2}` or `{set: reset}` (to store the text "reset" itself).
final class DevMockStateUpdate {
  /// A change of [op] with [value] for [DevMockStateOp.set] and
  /// [DevMockStateOp.add].
  const DevMockStateUpdate(this.op, [this.value]);

  /// The change.
  final DevMockStateOp op;

  /// The value set or added.
  final Object? value;

  /// The value after this change, from [current]; [initial] for reset.
  Object? apply(Object? current, Object? initial) {
    num asNumber(Object? value) => switch (value) {
      final num number => number,
      final String text => num.tryParse(text) ?? 0,
      _ => 0,
    };
    return switch (op) {
      DevMockStateOp.increment => asNumber(current) + 1,
      DevMockStateOp.decrement => asNumber(current) - 1,
      DevMockStateOp.reset => initial,
      DevMockStateOp.set => value,
      DevMockStateOp.add => asNumber(current) + asNumber(value),
    };
  }

  /// The change as written in YAML.
  Object? toJson() => switch (op) {
    DevMockStateOp.increment ||
    DevMockStateOp.decrement ||
    DevMockStateOp.reset => op.name,
    DevMockStateOp.add => {'add': value},
    DevMockStateOp.set =>
      value is String &&
              DevMockStateOp.values.any((other) => other.name == value)
          ? {'set': value}
          : value,
  };

  @override
  bool operator ==(Object other) =>
      other is DevMockStateUpdate && other.op == op && other.value == value;

  @override
  int get hashCode => Object.hash(op, value);

  @override
  String toString() => 'DevMockStateUpdate(${toJson()})';
}

/// One possible answer of an endpoint.
///
/// A response answers when its [when] holds (the first that holds wins), or
/// when it is forced by name. Leave [status], [delay] and headers out to use
/// the `defaults:` of dev_mocks.yaml.
final class DevMockResponse {
  /// A response named [name].
  DevMockResponse({
    required this.name,
    this.description,
    this.status,
    DevMockWhen? when,
    Map<String, String> headers = const {},
    this.body,
    this.bodyFile,
    this.template,
    this.delay,
    Map<String, DevMockStateUpdate> setState = const {},
    this.fault,
  }) : when = when ?? DevMockWhen.always,
       headers = Map.unmodifiable(headers),
       setState = Map.unmodifiable(setState);

  /// Unique within its endpoint; how scenarios and the panel force it.
  final String name;

  /// A note for people reading the mocks.
  final String? description;

  /// The HTTP status; null for `defaults.status`.
  final int? status;

  /// When this response answers.
  final DevMockWhen when;

  /// Response headers; values are templates. Added over `defaults.headers`.
  final Map<String, String> headers;

  /// The body as written: a JSON value, or text. Null for none (or
  /// [bodyFile]).
  final Object? body;

  /// A file of the mocks, relative to their root (`bodies/order.json`),
  /// whose content is the body.
  final String? bodyFile;

  /// Whether `{{…}}` in the body is a template; null means yes.
  final bool? template;

  /// How long to wait; null for `defaults.delay`.
  final DevMockDelay? delay;

  /// State changes applied when this response answers, by state key.
  final Map<String, DevMockStateUpdate> setState;

  /// A failure instead of a response.
  final DevMockFault? fault;

  /// Whether `{{…}}` in the body and headers is a template.
  bool get isTemplated => template ?? true;

  /// The response as written in a mock file.
  Map<String, Object?> toJson() => {
    'name': name,
    if (description != null) 'description': description,
    if (status != null) 'status': status,
    if (!when.isEmpty) 'when': when.toJson(),
    if (headers.isNotEmpty) 'headers': headers,
    if (body != null) 'body': body,
    if (bodyFile != null) 'bodyFile': bodyFile,
    if (template != null) 'template': template,
    if (delay != null) 'delay': delay!.toJson(),
    if (setState.isNotEmpty)
      'setState': {
        for (final entry in setState.entries) entry.key: entry.value.toJson(),
      },
    if (fault != null) 'fault': fault!.name,
  };

  /// The response as YAML.
  String toYaml() => DevMockYaml.encode(toJson());

  @override
  String toString() => 'DevMockResponse($name)';
}
