/// The request headers that carry the user's sign-in, lower case.
///
/// One list for every place that must treat them apart: the redactor masks
/// them, a resend leaves them to the app's client (which adds the current
/// sign-in), and the session-expiry chaos fails only a request carrying
/// [authorization].
abstract final class DebugCredentialHeaders {
  static const String authorization = 'authorization';
  static const String cookie = 'cookie';

  /// Every sign-in header: [authorization] and [cookie].
  static const Set<String> all = {authorization, cookie};

  /// Headers some APIs send a sign-in token in, whose names are ordinary
  /// words elsewhere (a body's `authentication: biometric`), so they are no
  /// secret names of the redactor.
  static const Set<String> tokenHeaders = {
    'authentication', 'x-authentication', 'x-auth', 'x-forwarded-auth', //
  };

  /// Whether [headers] has a header named [name], in any case.
  static bool hasHeader(Map<String, dynamic> headers, String name) =>
      headers.keys.any((key) => key.toLowerCase() == name);
}
