import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/network/capture/debug_network_recorder.dart';
import 'package:devscope/src/network/capture/debug_request_extras.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:dio/dio.dart';

/// Records every call of a Dio client into [DebugNetworkLog] for the debug
/// network inspector, masked as it is captured, through a
/// [DebugNetworkRecorder].
///
/// A no-op when the kit is off or the Network inspector is hidden
/// (`DevScopeConfig.hiddenModuleIds`). It does the cheap work only:
/// masking keeps the body's shape, and pretty-printing waits until the call
/// is opened.
class DebugNetworkCaptureInterceptor extends Interceptor {
  /// Records through [recorder]; [DebugNetworkRecorder.instance] when null.
  DebugNetworkCaptureInterceptor({DebugNetworkRecorder? recorder})
    : _recorder = recorder ?? DebugNetworkRecorder.instance;

  final DebugNetworkRecorder _recorder;

  static bool get _isRecording =>
      DebugKit.isEnabled &&
      DebugKitRuntime.isEnabled &&
      !DebugKitRuntime.isHidden(DebugBuiltInModuleIds.networkInspector);

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (_isRecording) {
      _safely('record a request', () {
        DebugRequestExtras.setCallId(options, null);
        final callId = _recorder.start(
          method: options.method,
          url: options.uri,
          headers: options.headers,
          body: options.data,
        );
        DebugRequestExtras.setCallId(options, callId);
      });
    }
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    _complete(response.requestOptions, response);
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _complete(
      err.requestOptions,
      err.response,
      error: err.response == null ? _describeError(err) : null,
    );
    handler.next(err);
  }

  void _complete(
    RequestOptions options,
    Response<dynamic>? response, {
    String? error,
  }) {
    if (!_isRecording) return;
    final callId = DebugRequestExtras.callIdOf(options);
    if (callId == null) return;
    _safely('record a response', () {
      _recorder.complete(
        callId,
        // This interceptor runs first, before the app's own ones add their
        // headers (`x-request-id`); by now the options hold all of them.
        requestHeaders: options.headers,
        statusCode: response?.statusCode,
        headers: response?.headers.map ?? const {},
        body: response?.data,
        sizeBytes: _declaredSizeOf(response),
        error: error,
        injectedFault: DebugRequestExtras.injectedFaultOf(options),
        mock: DebugRequestExtras.mockOf(options),
      );
    });
  }

  /// Recording is debug-only and must never break the app's real request
  /// or response: a failure is logged, and the call goes on.
  static void _safely(String what, void Function() record) {
    try {
      record();
    } catch (error, stackTrace) {
      DebugKitRuntime.talker.error(
        'Debug network capture: could not $what',
        SensitiveDataRedactor.standard.truncateAndMask('$error'),
        stackTrace,
      );
    }
  }

  /// The size the response declares (`Content-Length`), or null.
  static int? _declaredSizeOf(Response<dynamic>? response) {
    // `headers.value` throws when the header is sent twice: read the first.
    final contentLengths = response?.headers.map[Headers.contentLengthHeader];
    if (contentLengths == null || contentLengths.isEmpty) return null;
    return int.tryParse(contentLengths.first);
  }

  static String _describeError(DioException error) => switch (error.type) {
    DioExceptionType.connectionTimeout => 'Connection timeout',
    DioExceptionType.sendTimeout => 'Send timeout',
    DioExceptionType.receiveTimeout => 'Receive timeout',
    DioExceptionType.cancel => 'Cancelled',
    DioExceptionType.connectionError => 'No connection',
    DioExceptionType.badCertificate => 'Bad certificate',
    DioExceptionType.badResponse => 'Bad response',
    DioExceptionType.unknown => 'Unknown error',
    // Newer Dio versions add types (such as a transform timeout); older
    // ones have none left, so this case is unreachable there.
    // ignore: unreachable_switch_case
    _ => error.type.name,
  };
}
