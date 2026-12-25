import 'package:devscope/src/network/chaos/debug_network_fault.dart';
import 'package:devscope/src/shared/debug_uri_text.dart';

/// A fault or mock answer for the requests whose path contains
/// [pathContains], or is exactly it when [isExactPath] (a rule made from a
/// captured call, which must not answer the paths below it too).
class DebugEndpointRule {
  /// A rule as `DebugNetworkChaos.addRule` and `addMockRule` build it: [id]
  /// is unique within its chaos; [mockStatusCode] and [mockBody] are read
  /// only for a [DebugNetworkFault.mockResponse].
  const DebugEndpointRule({
    required this.id,
    required this.pathContains,
    required this.fault,
    this.mockStatusCode = 200,
    this.mockBody = '',
    this.isExactPath = false,
  });

  final int id;
  final String pathContains;
  final DebugNetworkFault fault;

  /// The status of a [DebugNetworkFault.mockResponse].
  final int mockStatusCode;

  /// The JSON (or text) body of a [DebugNetworkFault.mockResponse].
  final String mockBody;

  /// Whether the path must equal [pathContains] rather than contain it.
  final bool isExactPath;

  bool matches(Uri uri) {
    if (pathContains.isEmpty) return false;
    // Read as typed or escaped: a tester types `/ملف`, a request holds
    // `/%D9%85%D9%84%D9%81`.
    final path = debugReadableUrl(uri.path);
    final wanted = debugReadableUrl(pathContains);
    return isExactPath
        ? path == wanted
        : path.contains(wanted) || uri.path.contains(pathContains);
  }

  /// How the rule picks its requests, for the rule list.
  String get pathDescription =>
      isExactPath ? 'Path is $pathContains' : 'Path contains $pathContains';

  String get summary => fault == DebugNetworkFault.mockResponse
      ? 'Mock $mockStatusCode'
      : fault.label;
}
