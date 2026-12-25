import 'dart:convert';

import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/network/capture/debug_request_extras.dart';
import 'package:devscope/src/network/chaos/debug_endpoint_rule.dart';
import 'package:devscope/src/network/chaos/debug_network_chaos.dart';
import 'package:devscope/src/network/chaos/debug_network_fault.dart';
import 'package:devscope/src/redaction/debug_credential_headers.dart';
import 'package:devscope/src/redaction/debug_http_redactor.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:dio/dio.dart';

/// Applies [DebugNetworkChaos] to a Dio client: delays requests, fails them
/// (offline, a lost connection, timeout, 401, 500) or answers them with a
/// mock, without the request leaving the device.
///
/// Added last, after the capture interceptor. With the chaos off, the kit
/// off or the Network chaos tool hidden, it passes every request straight
/// on.
class DebugNetworkChaosInterceptor extends Interceptor {
  DebugNetworkChaosInterceptor({DebugNetworkChaos? chaos})
    : _chaos = chaos ?? DebugNetworkChaos.instance;

  final DebugNetworkChaos _chaos;

  static const String sessionExpiryLabel = 'Session expiry';

  /// The label of a request that lost its connection
  /// ([DebugNetworkChaos.setDropRate]).
  static const String droppedLabel = 'Connection lost';

  /// The label of a request whose delay is longer than its
  /// `receiveTimeout`.
  static const String delayTimeoutLabel = 'Delay over the timeout';

  /// Dio does not wait for this method, so nothing may escape it: a failure
  /// (a rule, a log sink) is logged and the request goes on untouched, never
  /// left without an answer.
  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    try {
      await _applyChaos(options, handler);
    } catch (error, stackTrace) {
      _reportFailure(error, stackTrace);
      try {
        handler.next(options);
      } catch (_) {
        // The handler was already called before the failure.
      }
    }
  }

  static void _reportFailure(Object error, StackTrace stackTrace) {
    try {
      DebugKitRuntime.talker.warning(
        'Debug network chaos failed; the request goes on untouched',
        SensitiveDataRedactor.standard.redactText('$error'),
        stackTrace,
      );
    } catch (_) {
      // The log sink failed too: the request must still go on.
    }
  }

  Future<void> _applyChaos(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    // A retry reuses the options of the call it retries: it is injected
    // again only if chaos decides so now.
    DebugRequestExtras.setInjectedFault(options, null);
    final settings = _chaos.settings;
    if (!DebugKit.isEnabled ||
        !DebugKitRuntime.isEnabled ||
        DebugKitRuntime.isHidden(DebugBuiltInModuleIds.networkChaos) ||
        // The kit's own read of the mocks (`DevMockSource.url`).
        DebugRequestExtras.skipsMocks(options) ||
        !settings.isActive) {
      handler.next(options);
      return;
    }
    if (settings.latency > Duration.zero) {
      final receiveTimeout = options.receiveTimeout;
      final hasTimeout =
          receiveTimeout != null && receiveTimeout > Duration.zero;
      await Future<void>.delayed(
        hasTimeout && settings.latency > receiveTimeout
            ? receiveTimeout
            : settings.latency,
      );
      // On the call even when nothing else is injected: its time is not the
      // server's.
      DebugRequestExtras.setInjectedFault(
        options,
        'Delay ${settings.latency.inMilliseconds} ms',
      );
      // Nobody waits for it: it must not use up the armed session expiry.
      if (options.cancelToken?.isCancelled ?? false) {
        handler.next(options);
        return;
      }
      // Chaos may have been turned off or changed during the delay: the
      // fault is decided by the settings as they are now.
      if (!_chaos.settings.isActive) {
        handler.next(options);
        return;
      }
      if (hasTimeout &&
          settings.latency > receiveTimeout &&
          _chaos.settings.latency > receiveTimeout) {
        // As a server that slow would fail.
        _announce(options, delayTimeoutLabel);
        handler.reject(
          DioException.receiveTimeout(
            timeout: receiveTimeout,
            requestOptions: options,
          ),
          true,
        );
        return;
      }
    }
    if (DebugCredentialHeaders.hasHeader(
          options.headers,
          DebugCredentialHeaders.authorization,
        ) &&
        _chaos.takeArmedSessionExpiry()) {
      DebugRequestExtras.setInjectedFault(options, sessionExpiryLabel);
      DebugKitRuntime.talker.warning(
        'Debug network chaos: session expiry (401) for ${options.method} '
        '${_maskedPath(options.uri)}',
      );
      _rejectWithStatus(handler, options, 401);
      return;
    }
    final rule = _chaos.settings.ruleFor(options.uri);
    final fault = rule?.fault ?? _chaos.settings.globalFault;
    if (rule == null &&
        fault == DebugNetworkFault.none &&
        _chaos.dropsRequest()) {
      _announce(options, droppedLabel);
      handler.reject(
        DioException.connectionError(
          requestOptions: options,
          reason: 'Debug network chaos: connection lost',
        ),
        true,
      );
      return;
    }
    switch ((fault, rule)) {
      case (DebugNetworkFault.none, _):
      // A mock answer needs its rule (the body and status); a global one is
      // refused by setGlobalFault, so the request goes on untouched.
      case (DebugNetworkFault.mockResponse, null):
        handler.next(options);
      case (DebugNetworkFault.mockResponse, final DebugEndpointRule rule):
        _announce(options, rule.summary);
        _answerWithMock(handler, options, rule);
      case (DebugNetworkFault.offline, _):
        _announce(options, rule?.summary ?? fault.label);
        handler.reject(
          DioException.connectionError(
            requestOptions: options,
            reason: 'Debug network chaos: offline',
          ),
          true,
        );
      case (DebugNetworkFault.timeout, _):
        _announce(options, rule?.summary ?? fault.label);
        handler.reject(
          DioException.connectionTimeout(
            requestOptions: options,
            timeout: options.connectTimeout ?? Duration.zero,
          ),
          true,
        );
      case (DebugNetworkFault.unauthorized, _):
        _announce(options, rule?.summary ?? fault.label);
        _rejectWithStatus(handler, options, 401);
      case (DebugNetworkFault.serverError, _):
        _announce(options, rule?.summary ?? fault.label);
        _rejectWithStatus(handler, options, 500);
    }
  }

  /// Tags the call with the injected [faultLabel] and says so in the logs.
  void _announce(RequestOptions options, String faultLabel) {
    DebugRequestExtras.setInjectedFault(options, faultLabel);
    DebugKitRuntime.talker.warning(
      'Debug network chaos: $faultLabel for ${options.method} '
      '${_maskedPath(options.uri)}',
    );
  }

  void _rejectWithStatus(
    RequestInterceptorHandler handler,
    RequestOptions options,
    int statusCode, {
    String? body,
  }) {
    final response = Response<dynamic>(
      requestOptions: options,
      statusCode: statusCode,
      data: _dataFor(
        options.responseType,
        body ?? jsonEncode({'message': 'Debug network chaos: $statusCode'}),
        statusCode,
      ),
    );
    handler.reject(
      DioException.badResponse(
        statusCode: statusCode,
        requestOptions: options,
        response: response,
      ),
      true,
    );
  }

  void _answerWithMock(
    RequestInterceptorHandler handler,
    RequestOptions options,
    DebugEndpointRule rule,
  ) {
    final statusCode = rule.mockStatusCode;
    // Answered as the real client would answer it: by default Dio fails
    // anything outside 2xx, a 304 or 302 included.
    if (!options.validateStatus(statusCode)) {
      _rejectWithStatus(handler, options, statusCode, body: rule.mockBody);
      return;
    }
    handler.resolve(
      Response<dynamic>(
        requestOptions: options,
        statusCode: statusCode,
        data: _dataFor(options.responseType, rule.mockBody, statusCode),
      ),
      true,
    );
  }

  /// The text [body] as Dio gives a body of [responseType]: a client that
  /// asked for text or bytes must not get decoded JSON.
  static Object? _dataFor(
    ResponseType responseType,
    String body,
    int statusCode,
  ) => switch (responseType) {
    ResponseType.json => DebugHttpRedactor.decodeJsonOrText(body),
    ResponseType.plain => body,
    ResponseType.bytes => utf8.encode(body),
    ResponseType.stream => ResponseBody.fromBytes(
      utf8.encode(body),
      statusCode,
      headers: {
        Headers.contentTypeHeader: [
          DebugHttpRedactor.decodeJsonOrText(body) is String
              ? 'text/plain'
              : Headers.jsonContentType,
        ],
      },
    ),
    // Newer Dio versions may add types: the body as text.
    // ignore: unreachable_switch_case
    _ => body,
  };

  /// [uri]'s path, masked like a captured call's, for a log line: a card
  /// or phone number in the path must not reach the logs.
  static String _maskedPath(Uri uri) =>
      const DebugHttpRedactor().redactUrl(Uri(path: uri.path));
}
