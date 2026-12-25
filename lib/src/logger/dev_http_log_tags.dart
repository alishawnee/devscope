/// The tags that mark a record as HTTP traffic. The Logs tool and the
/// console color them as Talker colors HTTP: requests pink, responses green,
/// failures red.
///
/// ```dart
/// const DevLogger(DevHttpLogTags.request).info('POST /v1/orders');
/// ```
abstract final class DevHttpLogTags {
  /// An outgoing request.
  static const String request = 'http.request';

  /// A successful response.
  static const String response = 'http.response';

  /// A failed call: an error status or no response.
  static const String error = 'http.error';
}
