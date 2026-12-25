import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/mock/app/dev_mocks.dart';
import 'package:devscope/src/mock/core/dev_mock_body.dart';
import 'package:devscope/src/mock/core/dev_mock_manifest.dart';
import 'package:devscope/src/mock/core/dev_mock_request.dart';
import 'package:devscope/src/mock/core/dev_mock_response.dart';
import 'package:devscope/src/mock/core/dev_mock_result.dart';
import 'package:devscope/src/network/capture/debug_request_extras.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:dio/dio.dart';
import 'package:meta/meta.dart' show internal;

/// Answers a Dio client's requests from [DevMocks], without the request
/// leaving the device; a request no mock answers goes on to the network
/// (`unmatched: passthrough`) or fails with a 404 (`unmatched: error`).
///
/// ## Where it goes
///
/// Last: `DevScope.dioInterceptors()` gives capture, chaos, then mocks,
/// and an app puts capture before its own interceptors and the rest after
/// them:
///
/// ```dart
/// final debug = DevScope.dioInterceptors();
/// dio.interceptors
///   ..insert(0, debug.first)
///   ..addAll(debug.skip(1));
/// ```
///
/// - After capture, so every mocked call is in the Network inspector,
///   with a `MOCK endpoint › response` badge: a mock answer runs every
///   interceptor's `onResponse` (and a mock failure every `onError`), the
///   capture's included, as a real answer does.
/// - After chaos, so chaos still wins: a tester who turns on "offline" or
///   a 500 for an endpoint gets it, mocks on or off, and chaos's delay adds
///   to the mock's.
/// - After the app's own interceptors, so the mocks see the request as the
///   server would (signed, with its headers, its body encrypted: decode it
///   with `DevMockConfig.transform`), and the app's interceptors read the
///   mock answer as they read the server's.
///
/// ## What it answers
///
/// It waits the mock's delay (failing as the client would when the
/// request is cancelled meanwhile, or when the delay is longer than its
/// `receiveTimeout`), then:
///
/// - a fault fails like the real failure does: `timeout` as a connection
///   timeout (as Network chaos does), `offline` and `connectionReset` as a
///   connection error, `emptyResponse` as an answer with no body;
/// - an answer the request's `validateStatus` refuses (by default anything
///   outside 2xx) fails as a bad response, as the real client would;
/// - any other answer is the response, its body typed for the request's
///   `responseType` (decoded JSON for `json`, text for `plain`, bytes for
///   `bytes`, a stream for `stream`).
///
/// A no-op when the kit is off, the mocks are off or not configured, or
/// the Mocks tool is hidden (`DevScopeConfig.hiddenModuleIds`).
class DevMockInterceptor extends Interceptor {
  /// Serves [mocks]; [DevMocks.instance] when null.
  DevMockInterceptor({this._mocks});

  final DevMocks? _mocks;

  DevMocks get _served => _mocks ?? DevMocks.instance;

  /// Dio does not wait for this method, so nothing may escape it: a
  /// failure (a transform, a template) is logged and the request goes on
  /// untouched, never left without an answer. With `unmatched: error`,
  /// which keeps every request on the device, it fails with a 500 instead.
  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    // A retry reuses the options of the call it retries.
    DebugRequestExtras.setMock(options, null);
    // The constant first: a release build drops everything below. The
    // url source's own read of the mocks never waits for those mocks.
    if (!DebugKit.isEnabled ||
        DebugRequestExtras.skipsMocks(options) ||
        !_served.isConfigured) {
      handler.next(options);
      return;
    }
    try {
      await _serve(options, handler);
    } catch (error, stackTrace) {
      final staysOnDevice = _served.keepsRequestsOnDevice;
      DebugRequestExtras.setMock(
        options,
        staysOnDevice ? mockFailureLabel : null,
      );
      _reportFailure(error, stackTrace, isSentOn: !staysOnDevice);
      try {
        if (staysOnDevice) {
          _answer(options, handler, _mockFailure(error));
        } else {
          handler.next(options);
        }
      } catch (_) {
        // The handler was already called before the failure.
      }
    }
  }

  Future<void> _serve(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final mocks = _served;
    await _waitWhileReading(mocks);
    if (!mocks.isActive) {
      if (mocks.keepsRequestsOnDevice) {
        // The files could not be read, or are not read yet.
        DebugRequestExtras.setMock(options, notReadLabel);
        _answer(options, handler, _notRead(mocks));
        return;
      }
      handler.next(options);
      return;
    }
    final transform = mocks.config?.transform;
    var request = _requestOf(options);
    if (transform != null) {
      try {
        request = await transform.decodeRequest(request);
      } catch (error, stackTrace) {
        _reportFailure(error, stackTrace);
        if (mocks.engine?.unmatched.kind != DevMockUnmatchedKind.error) {
          handler.next(options);
          return;
        }
        // With `unmatched: error` nothing may reach the real API.
        final failure = _transformFailure(error);
        DebugRequestExtras.setMock(options, transformFailureLabel);
        _answer(options, handler, failure);
        return;
      }
    }
    var result = mocks.handle(request);
    if (result == null) {
      handler.next(options);
      return;
    }
    if (result.delay > Duration.zero) {
      final waited = await _wait(result.delay, options);
      if (waited != null) {
        DebugRequestExtras.setMock(options, _labelOf(result));
        handler.reject(waited, true);
        return;
      }
    }
    DebugRequestExtras.setMock(options, _labelOf(result));
    switch (result.fault) {
      case DevMockFault.timeout:
        handler.reject(
          DioException.connectionTimeout(
            requestOptions: options,
            timeout: options.connectTimeout ?? Duration.zero,
          ),
          true,
        );
      case DevMockFault.offline:
        handler.reject(
          DioException.connectionError(
            requestOptions: options,
            reason: 'Dev mocks: offline',
          ),
          true,
        );
      case DevMockFault.connectionReset:
        // The plain constructor: `connectionError(error:)` is newer than
        // the oldest Dio supported (5.2).
        handler.reject(
          DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
            message: 'Dev mocks: connection reset',
            error: 'Connection reset by peer',
          ),
          true,
        );
      case DevMockFault.emptyResponse || null:
        if (transform != null) {
          try {
            result = await transform.encodeResponse(request, result);
          } catch (error, stackTrace) {
            _reportFailure(error, stackTrace);
            if (mocks.engine?.unmatched.kind != DevMockUnmatchedKind.error) {
              DebugRequestExtras.setMock(options, null);
              handler.next(options);
              return;
            }
            // With `unmatched: error` nothing may reach the real API.
            DebugRequestExtras.setMock(options, transformFailureLabel);
            _answer(
              options,
              handler,
              _transformFailure(error, hook: 'encodeResponse'),
            );
            return;
          }
        }
        _answer(options, handler, result);
    }
  }

  /// While the mocks are read (at start-up), whether they are on is not
  /// known yet: a kept choice (`persistSelection`) may switch them on. A
  /// request waits for the read, at most `DevMockConfig.readyTimeout`, so
  /// the first calls (a splash, a sign-in) are not sent to the real API
  /// and the later ones mocked; past that it goes on as the switch is.
  static Future<void> _waitWhileReading(DevMocks mocks) async {
    if (mocks.loadState != DevMocksLoadState.loading) return;
    final config = mocks.config;
    if (config == null) return;
    if (!mocks.isEnabled && !config.persistSelection) return;
    await mocks.ready.timeout(config.readyTimeout, onTimeout: () {});
  }

  /// Waits [delay] as a server that slow would: fails as the client would
  /// when the request is cancelled meanwhile, or when [delay] is longer
  /// than its `receiveTimeout`. Null when the answer may go on.
  static Future<DioException?> _wait(
    Duration delay,
    RequestOptions options,
  ) async {
    final receiveTimeout = options.receiveTimeout;
    final timesOut =
        receiveTimeout != null &&
        receiveTimeout > Duration.zero &&
        delay > receiveTimeout;
    final waited = Future<void>.delayed(timesOut ? receiveTimeout : delay);
    final cancelToken = options.cancelToken;
    if (cancelToken == null) {
      await waited;
    } else {
      await Future.any<void>([waited, cancelToken.whenCancel]);
      if (cancelToken.isCancelled) {
        return DioException(
          requestOptions: options,
          type: DioExceptionType.cancel,
          error: cancelToken.cancelError?.error,
          message: 'Dev mocks: the request was cancelled',
        );
      }
    }
    if (timesOut) {
      return DioException(
        requestOptions: options,
        type: DioExceptionType.receiveTimeout,
        message:
            'Dev mocks: the mock delay ($delay) is longer than the '
            'receiveTimeout ($receiveTimeout)',
      );
    }
    return null;
  }

  /// The answer when a `DevMockTransform` hook ([hook]: `decodeRequest` or
  /// `encodeResponse`) throws with `unmatched: error`: a 500 JSON error,
  /// its message masked.
  static DevMockResult _transformFailure(
    Object error, {
    String hook = 'decodeRequest',
  }) {
    return _failure(
      'dev_mock_transform_failed',
      'DevMockTransform.$hook failed: $error',
    );
  }

  /// The answer when serving a mock itself fails with `unmatched: error`.
  static DevMockResult _mockFailure(Object error) =>
      _failure('dev_mock_failed', 'The mock could not be served: $error');

  /// The answer with `unmatched: error` while there are no mocks to serve.
  static DevMockResult _notRead(DevMocks mocks) => _failure(
    'dev_mock_not_read',
    mocks.loadState == DevMocksLoadState.failed
        ? 'The mocks could not be read: ${mocks.loadError}'
        : 'The mocks are not read yet.',
  );

  static DevMockResult _failure(String code, String message) {
    final json = {
      'error': code,
      'message': SensitiveDataRedactor.standard.redactText(message),
    };
    return DevMockResult(
      status: 500,
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode(json),
      json: json,
      delay: Duration.zero,
    );
  }

  /// The inspector's badge for [_transformFailure].
  @internal
  static const String transformFailureLabel = 'transform failed (500)';

  /// The inspector's badge for [_notRead].
  @internal
  static const String notReadLabel = 'mocks not read (500)';

  /// The inspector's badge for [_mockFailure].
  @internal
  static const String mockFailureLabel = 'mock failed (500)';

  void _answer(
    RequestOptions options,
    RequestInterceptorHandler handler,
    DevMockResult result,
  ) {
    final response = Response<dynamic>(
      requestOptions: options,
      statusCode: result.status,
      headers: Headers.fromMap({
        for (final MapEntry(:key, :value) in result.headers.entries)
          key.toLowerCase(): [value],
      }),
      data: _dataFor(options.responseType, result),
    );
    // Answered as the real client would answer it: by default Dio fails
    // anything outside 2xx.
    if (!options.validateStatus(result.status)) {
      handler.reject(
        DioException.badResponse(
          statusCode: result.status,
          requestOptions: options,
          response: response,
        ),
        true,
      );
      return;
    }
    handler.resolve(response, true);
  }

  /// [result]'s body as Dio gives a body of [responseType]. For `json`,
  /// a JSON body decoded: [DevMockResult.json], or [DevMockResult.body]
  /// decoded when its content type is JSON (a transform's new body) and
  /// it parses; the text otherwise, as Dio gives a body that is not JSON.
  ///
  /// Bodies are text: binary data (an image, an encrypted envelope) is
  /// written as text, for example base64 that a transform decodes.
  static Object? _dataFor(ResponseType responseType, DevMockResult result) {
    final body = result.body;
    return switch (responseType) {
      ResponseType.json => result.json ?? _decodedJson(result),
      ResponseType.plain => body ?? '',
      ResponseType.bytes => Uint8List.fromList(result.bodyBytes),
      ResponseType.stream => ResponseBody.fromBytes(
        result.bodyBytes,
        result.status,
        headers: {
          for (final MapEntry(:key, :value) in result.headers.entries)
            key.toLowerCase(): [value],
        },
      ),
      // Newer Dio versions may add types: the body as text.
      // ignore: unreachable_switch_case
      _ => body,
    };
  }

  static Object? _decodedJson(DevMockResult result) {
    final body = result.body;
    if (body == null || body.trim().isEmpty) return body;
    final contentType = result.headers.entries
        .where((entry) => entry.key.toLowerCase() == 'content-type')
        .map((entry) => entry.value.toLowerCase())
        .firstOrNull;
    final isJson =
        contentType != null &&
        (contentType.contains('/json') || contentType.contains('+json'));
    if (!isJson) return body;
    try {
      return jsonDecode(body);
    } on FormatException {
      return body;
    }
  }

  /// The inspector's badge for [result]: `endpoint › response`.
  static String _labelOf(DevMockResult result) => result.isUnmatched
      ? 'unmatched (${result.status})'
      : '${result.endpointId} › ${result.responseName}';

  /// [options] as the mocks see it: method, path and query, headers (as
  /// text) and the body.
  static DevMockRequest _requestOf(RequestOptions options) {
    final data = options.data;
    final headers = <String, String>{
      for (final MapEntry(:key, :value) in options.headers.entries)
        if (value != null) key: value is Iterable ? value.join(', ') : '$value',
    };
    if (options.contentType case final contentType?) {
      headers.putIfAbsent(Headers.contentTypeHeader, () => contentType);
    }
    return DevMockRequest.fromUri(
      options.method,
      options.uri,
      headers: headers,
      body: switch (data) {
        final Uint8List _ => null,
        final FormData form => _fieldsOf(form),
        _ => devMockJsonBody(data),
      },
      bodyBytes: data is Uint8List ? data : null,
    );
  }

  static Map<String, Object?> _fieldsOf(FormData form) {
    final fields = <String, List<String>>{};
    for (final field in form.fields) {
      fields.putIfAbsent(field.key, () => []).add(field.value);
    }
    return devMockSingleOrList(fields);
  }

  static void _reportFailure(
    Object error,
    StackTrace stackTrace, {
    bool isSentOn = true,
  }) {
    try {
      DebugKitRuntime.talker.warning(
        isSentOn
            ? 'Dev mocks failed; the request goes on untouched'
            : 'Dev mocks failed; the request is answered with a 500 '
                  '(unmatched: error)',
        SensitiveDataRedactor.standard.redactText('$error'),
        stackTrace,
      );
    } catch (_) {
      // The log sink failed too: the request must still go on.
    }
  }
}
