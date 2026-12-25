import 'package:dio/dio.dart';

/// What the kit's Dio interceptors keep in `RequestOptions.extra`.
///
/// The capture interceptor owns the call id; the chaos interceptor owns the
/// injected fault and the mock interceptor the mock that answered, which
/// each clears on every request (a retry carries the extras of the call it
/// retries).
abstract final class DebugRequestExtras {
  static const String callIdKey = 'debugNetworkCallId';
  static const String injectedFaultKey = 'debugNetworkInjectedFault';
  static const String mockKey = 'debugNetworkMock';

  /// Set (to true) on a request the chaos and mock interceptors must pass
  /// straight on: `DevMockSource.url`'s own read of the mocks, which would
  /// otherwise wait for the very mocks it reads when the app's Dio carries the
  /// kit's interceptors.
  static const String skipMocksKey = 'devMockSkip';

  /// Whether the chaos and mock interceptors pass [options] straight on
  /// ([skipMocksKey]).
  static bool skipsMocks(RequestOptions options) =>
      options.extra[skipMocksKey] == true;

  /// The id of the captured call, or null when it was not captured.
  static int? callIdOf(RequestOptions options) =>
      switch (options.extra[callIdKey]) {
        final int callId => callId,
        _ => null,
      };

  static void setCallId(RequestOptions options, int? callId) {
    if (callId == null) {
      options.extra.remove(callIdKey);
    } else {
      options.extra[callIdKey] = callId;
    }
  }

  /// The label of the fault chaos injected into the call, or null.
  static String? injectedFaultOf(RequestOptions options) =>
      switch (options.extra[injectedFaultKey]) {
        final String label => label,
        _ => null,
      };

  static void setInjectedFault(RequestOptions options, String? label) {
    if (label == null) {
      options.extra.remove(injectedFaultKey);
    } else {
      options.extra[injectedFaultKey] = label;
    }
  }

  /// The mock that answered the call (`endpoint › response`), or null.
  static String? mockOf(RequestOptions options) =>
      switch (options.extra[mockKey]) {
        final String label => label,
        _ => null,
      };

  static void setMock(RequestOptions options, String? label) {
    if (label == null) {
      options.extra.remove(mockKey);
    } else {
      options.extra[mockKey] = label;
    }
  }
}
