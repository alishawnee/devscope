import 'dart:async';

import 'package:devscope/src/mock/core/dev_mock_request.dart';
import 'package:devscope/src/mock/core/dev_mock_result.dart';

/// The app's own encoding around the mocks: for an API whose bodies are
/// encrypted or signed (an envelope), which the package cannot know.
///
/// The mock interceptor sees each request as it leaves the app, after the
/// app's interceptors (an encrypting one included):
///
/// 1. [decodeRequest] turns it into what the mocks match on (decrypts the
///    envelope: `request.withBody(decrypted)`);
/// 2. the mocks pick the answer, from the decoded request;
/// 3. [encodeResponse] turns the answer into what the server would send
///    (encrypts it: `result.copyWith(body: encrypted)`), which the app's
///    interceptors then decrypt as they do the real server's.
///
/// Faults (timeouts, offline) skip [encodeResponse]. Keep the keys and
/// the crypto in the app's own repository, in debug-only code.
///
/// ```dart
/// class EnvelopeTransform extends DevMockTransform {
///   const EnvelopeTransform(this.crypto);
///   final DebugEnvelopeCrypto crypto;
///
///   @override
///   Future<DevMockRequest> decodeRequest(DevMockRequest request) async =>
///       request.withBody(await crypto.open(request.bodyText));
///
///   @override
///   Future<DevMockResult> encodeResponse(
///     DevMockRequest request,
///     DevMockResult result,
///   ) async => result.copyWith(body: await crypto.seal(result.body ?? ''));
/// }
/// ```
///
/// Or with two functions: [DevMockTransform.functions].
abstract class DevMockTransform {
  const DevMockTransform();

  /// A transform of [decodeRequest] and [encodeResponse]; each one left
  /// out keeps the request or the answer as it is.
  const factory DevMockTransform.functions({
    FutureOr<DevMockRequest> Function(DevMockRequest request)? decodeRequest,
    FutureOr<DevMockResult> Function(
      DevMockRequest request,
      DevMockResult result,
    )?
    encodeResponse,
  }) = _DevMockFunctionTransform;

  /// The request the mocks match on; [request] itself by default. Throw
  /// to let the request go on to the network untouched; with
  /// `unmatched: error` it is answered with a 500 JSON error instead
  /// (`dev_mock_transform_failed`, the message masked), so nothing reaches
  /// the real API.
  FutureOr<DevMockRequest> decodeRequest(DevMockRequest request) => request;

  /// The answer the app receives for [request] (as [decodeRequest] gave
  /// it); [result] itself by default.
  FutureOr<DevMockResult> encodeResponse(
    DevMockRequest request,
    DevMockResult result,
  ) => result;
}

class _DevMockFunctionTransform extends DevMockTransform {
  const _DevMockFunctionTransform({this._decodeRequest, this._encodeResponse});

  final FutureOr<DevMockRequest> Function(DevMockRequest request)?
  _decodeRequest;
  final FutureOr<DevMockResult> Function(
    DevMockRequest request,
    DevMockResult result,
  )?
  _encodeResponse;

  @override
  FutureOr<DevMockRequest> decodeRequest(DevMockRequest request) =>
      _decodeRequest?.call(request) ?? request;

  @override
  FutureOr<DevMockResult> encodeResponse(
    DevMockRequest request,
    DevMockResult result,
  ) => _encodeResponse?.call(request, result) ?? result;
}
