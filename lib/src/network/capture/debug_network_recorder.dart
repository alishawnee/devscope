import 'dart:convert';

import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/navigation/debug_current_route.dart';
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/redaction/debug_http_redactor.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:devscope/src/timeline/debug_timeline_event.dart';
import 'package:flutter/foundation.dart';

/// Records the calls of any HTTP client in the network inspector and the
/// timeline, masked as they are captured: for apps on `package:http`,
/// Chopper, GraphQL or their own client. The Dio capture interceptor
/// records through it too.
///
/// ```dart
/// final callId = DebugNetworkRecorder.instance.start(
///   method: 'GET', url: request.url, headers: request.headers,
/// );
/// final response = await inner.send(request);
/// DebugNetworkRecorder.instance.complete(
///   callId, statusCode: response.statusCode, headers: response.headers,
///   body: responseText,
/// );
/// ```
///
/// Every call is a no-op (and [start] returns `-1`) when the kit is off.
class DebugNetworkRecorder {
  /// A recorder over its own log, timeline, masking, clock or screen
  /// reader, for tests; apps use [instance].
  @visibleForTesting
  DebugNetworkRecorder.forTest({
    DebugNetworkLog? networkLog,
    DebugTimeline? timeline,
    DebugHttpRedactor httpRedactor = const DebugHttpRedactor(),
    DateTime Function() clock = DateTime.now,
    String? Function() currentScreen = DebugCurrentRoute.refreshForNewCall,
  }) : this._(
         networkLog: networkLog,
         timeline: timeline,
         httpRedactor: httpRedactor,
         clock: clock,
         currentScreen: currentScreen,
       );

  DebugNetworkRecorder._({
    DebugNetworkLog? networkLog,
    DebugTimeline? timeline,
    this._httpRedactor = const DebugHttpRedactor(),
    this._clock = DateTime.now,
    this._currentScreen = DebugCurrentRoute.refreshForNewCall,
  }) : _networkLog = networkLog ?? DebugNetworkLog.instance,
       _timeline = timeline ?? DebugTimeline.instance;

  static final DebugNetworkRecorder instance = DebugNetworkRecorder._();

  final DebugNetworkLog _networkLog;
  final DebugTimeline _timeline;
  final DebugHttpRedactor _httpRedactor;
  final DateTime Function() _clock;

  /// The app screen that made the call: read from the app while the panel
  /// is closed, and the screen below it while it is open.
  final String? Function() _currentScreen;

  /// Records a call going out; returns its id for [complete], or -1 when it
  /// could not be recorded (logged): recording never breaks the app's call.
  int start({
    required String method,
    required Uri url,
    Map<String, dynamic> headers = const {},
    Object? body,
  }) {
    if (!DebugKit.isEnabled) return -1;
    try {
      final callId = _networkLog.nextCallId();
      _networkLog.recordStarted(
        DebugNetworkCall(
          id: callId,
          method: method.toUpperCase(),
          url: _httpRedactor.redactUrl(url),
          requestHeaders: _httpRedactor.redactHeaders(headers),
          requestBody: _httpRedactor.redactBody(body),
          startedAt: _clock(),
          screenLocation: _currentScreen(),
        ),
      );
      return callId;
    } catch (error, stackTrace) {
      _reportFailure('a request', error, stackTrace);
      return -1;
    }
  }

  void _reportFailure(String what, Object error, StackTrace stackTrace) {
    DebugKitRuntime.talker.error(
      'Debug network recorder: could not record $what',
      _httpRedactor.redactor.truncateAndMask('$error'),
      stackTrace,
    );
  }

  /// Records how the call [callId] ended: its status, headers and body, or
  /// [error] when no answer came (no connection, a timeout).
  ///
  /// [requestHeaders] replaces the headers recorded by [start] (the client
  /// added more since); [sizeBytes] is the body's size when the response
  /// declares it, else it is measured from [body]; [injectedFault] names
  /// the fault chaos injected, and [mock] the mock that answered
  /// (`endpoint › response`).
  void complete(
    int callId, {
    int? statusCode,
    Map<String, dynamic> headers = const {},
    Object? body,
    Object? error,
    Map<String, dynamic>? requestHeaders,
    int? sizeBytes,
    String? injectedFault,
    String? mock,
  }) {
    if (!DebugKit.isEnabled || callId < 0) return;
    try {
      _complete(
        callId,
        statusCode: statusCode,
        headers: headers,
        body: body,
        error: error,
        requestHeaders: requestHeaders,
        sizeBytes: sizeBytes,
        injectedFault: injectedFault,
        mock: mock,
      );
    } catch (failure, stackTrace) {
      _reportFailure('a response', failure, stackTrace);
    }
  }

  void _complete(
    int callId, {
    required int? statusCode,
    required Map<String, dynamic> headers,
    required Object? body,
    required Object? error,
    required Map<String, dynamic>? requestHeaders,
    required int? sizeBytes,
    required String? injectedFault,
    required String? mock,
  }) {
    final startedCall = _networkLog.callById(callId);
    if (startedCall == null) return;
    final completedCall = startedCall.completedWith(
      requestHeaders: requestHeaders == null
          ? null
          : _httpRedactor.redactHeaders(requestHeaders),
      statusCode: statusCode,
      responseHeaders: _httpRedactor.redactHeaders(headers),
      responseBody: _httpRedactor.redactBody(body),
      duration: _clock().difference(startedCall.startedAt),
      responseSizeBytes: sizeBytes ?? _sizeOf(body),
      errorDescription: error == null
          ? null
          : _httpRedactor.redactor.truncateAndMask('$error'),
      injectedFault: injectedFault,
      mock: mock == null ? null : _httpRedactor.redactor.redactText(mock),
    );
    _networkLog.recordCompleted(completedCall);
    _timeline.record(
      DebugTimelineEventKind.network,
      '${completedCall.method} ${completedCall.path}',
      detail: [
        completedCall.statusCode?.toString() ??
            completedCall.errorDescription ??
            'failed',
        if (completedCall.duration case final duration?)
          '${duration.inMilliseconds} ms',
      ].join(', '),
    );
  }

  static int? _sizeOf(Object? body) => switch (body) {
    null => null,
    final String text => utf8.encode(text).length,
    final Uint8List bytes => bytes.length,
    _ => null,
  };
}
