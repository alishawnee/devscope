/// The mocks core alone: read a mocks folder, validate it, and answer
/// requests from it. Pure Dart (no Flutter, no dio, no dart:io), so a
/// command-line tool or a server can use it with `dart run`.
///
/// ```dart
/// import 'package:devscope/dev_mocks.dart';
///
/// final set = DevMockSet.load({
///   'dev_mocks.yaml': 'version: 1',
///   'endpoints/health.yaml': '''
/// request: {method: GET, path: /health}
/// responses:
///   - name: ok
///     body: {status: up}
/// ''',
/// });
/// set.throwIfInvalid();
/// final engine = DevMockEngine(set);
/// final result = engine.handle(
///   DevMockRequest(method: 'GET', path: '/health'),
/// );
/// print(result?.body); // {"status":"up"}
/// ```
///
/// The parts:
///
/// - [DevMockSet] reads files into a [DevMockManifest] (dev_mocks.yaml),
///   [DevMockEndpoint]s with [DevMockResponse]s, and [DevMockScenario]s,
///   reporting every [DevMockIssue];
/// - [DevMockEngine] answers a [DevMockRequest] with a [DevMockResult];
/// - [DevMockPrivacyCheck] finds real-looking personal data;
/// - every model has `toJson()` and `toYaml()`, read back by
///   [DevMockParser] to the same model.
///
/// This library exports what a tool needs to load, check and serve mocks:
/// the models, the set, the engine, requests and results, issues, the
/// parser and the privacy check. The router, the template language's
/// syntax tree, the JSON path reader and the YAML writer stay internal:
/// they will change as the format grows. Enums ([DevMockFault],
/// [DevMockUnmatchedKind], [DevMockMatchOp]…) may gain values in a minor
/// release; give a `switch` over them a default case.
library;

export 'src/mock/core/dev_mock_duration.dart' show DevMockDelay;
export 'src/mock/core/dev_mock_endpoint.dart' hide DevMockPathSegment;
export 'src/mock/core/dev_mock_engine.dart';
export 'src/mock/core/dev_mock_issue.dart';
export 'src/mock/core/dev_mock_manifest.dart';
export 'src/mock/core/dev_mock_matcher.dart'
    hide DevMockWhenInput, devMockLooseEquals;
export 'src/mock/core/dev_mock_parser.dart';
export 'src/mock/core/dev_mock_privacy_check.dart';
export 'src/mock/core/dev_mock_request.dart' hide devMockSingleOrList;
export 'src/mock/core/dev_mock_response.dart' hide devMockStatusHasNoBody;
export 'src/mock/core/dev_mock_result.dart';
export 'src/mock/core/dev_mock_scenario.dart';
export 'src/mock/core/dev_mock_set.dart';
export 'src/mock/core/dev_mock_template.dart' show DevMockTemplateException;
