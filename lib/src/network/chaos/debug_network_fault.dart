/// What the debug network chaos does to a request.
///
/// New values may come in a minor release: give a `switch` over it a
/// default case.
enum DebugNetworkFault {
  none,
  offline,
  timeout,
  unauthorized,
  serverError,
  mockResponse;

  String get label => switch (this) {
    none => 'Off',
    offline => 'Offline',
    timeout => 'Timeout',
    unauthorized => '401',
    serverError => '500',
    mockResponse => 'Mock response',
  };

  /// The faults that apply to every request; a mock response is set per
  /// endpoint.
  static const List<DebugNetworkFault> globalFaults = [
    none,
    offline,
    timeout,
    unauthorized,
    serverError,
  ];
}
