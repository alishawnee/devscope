# Networking and network chaos

How calls reach the Network inspector, and how to break them on purpose.

- [Networking](#networking)
- [Slowest endpoints](#slowest-endpoints)
- [Network chaos](#network-chaos)

## Networking

**Dio.** Add the kit's interceptors to every `Dio`: capture first, so it
sees every call, and the others after your own interceptors, in order:
chaos, then mocks. The list always holds all three when the kit is on:
the mock interceptor passes every call on until [mocks](mocks.md#mocks) are
configured and switched on, so you may configure them before or after
this call.

```dart
final dio = Dio()..interceptors.add(AuthInterceptor()); // yours first
DevScope.addDioInterceptors(dio); // does nothing when the kit is off
```

Calling it again on the same `Dio` adds nothing. The setup CLI's
`addDevScopeInterceptors(dio)` calls it. To place them yourself,
`DevScope.dioInterceptors()` gives the three in order (put the first
before your interceptors and every other one after them, not only the
last), and `DebugNetworkCaptureInterceptor`,
`DebugNetworkChaosInterceptor` and `DevMockInterceptor` are exported;
create them only when `DebugKit.isEnabled` is true.

**Upgrading glue from an earlier setup.** Wiring written for an older
generator, such as `..add(debugInterceptors.last)`, now adds the MOCK
interceptor and drops chaos (the last of the list is mocks, not chaos).
Replace it with `DevScope.addDioInterceptors(dio)`, or run
`dart run devscope:setup --force` to write the wiring again.

**Other clients** (`package:http`, Chopper, GraphQL, your own) record each
call with `DebugNetworkRecorder`. The inspector works the same way.
Network chaos is Dio only.

```dart
// package:http
final callId = DebugNetworkRecorder.instance.start(
  method: 'GET',
  url: uri,
  headers: headers,
);
try {
  final response = await client.get(uri, headers: headers);
  DebugNetworkRecorder.instance.complete(
    callId,
    statusCode: response.statusCode,
    headers: response.headers,
    body: response.body,
  );
} catch (error) {
  DebugNetworkRecorder.instance.complete(callId, error: error);
  rethrow;
}
```

Put this in a `BaseClient` wrapper, a Chopper interceptor or a GraphQL link
so every call is recorded.

`start` returns `-1` and `complete` does nothing when the kit is off.
`complete` also takes `requestHeaders` (headers added after `start`),
`sizeBytes` and `injectedFault`.

The inspector keeps the last 500 calls in memory. A text body over 256K
characters is not masked whole: the inspector keeps a masked prefix of 4K
characters followed by `… (truncated, N bytes)`. A decoded JSON body keeps
about 256K characters of text in all: a longer value keeps only its masked
start, and the items past that are left out (`… (truncated, N more
items)`). Such a call cannot be resent, and its cURL command has no body.

**Edit and resend** needs `requestSender`, so the resent call goes through
your own client with the current sign-in and interceptors:

```dart
requestSender: ({required method, required url, required headers, body}) async {
  final response = await dio.request<Object?>(
    url,
    data: body,
    options: Options(method: method, headers: headers),
  );
  return response.data;
},
```

Resend refuses a request that still holds a masked value or only a
description of its body (form data, binary, truncated), asks for
confirmation before anything but a GET, and is turned off when
`environment().isProduction` is true. It never sends to a production server
of `environments` or `productionHosts` either, whichever the app uses now.

## Slowest endpoints

The hourglass in the Network inspector lists each endpoint with its average
and longest wait, how many calls it had and how many failed, the slowest
first. **Copy the endpoints** gives the list as text for the backend team, and
a tap opens the slowest call of one, with its `x-request-id`.

- An endpoint is a method, a host and a path, its ids as `{id}`:
  `/v1/orders/41` and `/v1/orders/ORD-20451` are one. A part of a path with
  four digits or more is an id.
- Total orders them by the whole time spent waiting: a fast endpoint called
  fifty times can cost more than a slow one called once.
- The times are what the phone waited: the server, the connection, and your
  own Dio interceptors that run after the kit's. Compare them on the same
  network.
- Calls answered by a mock, delayed or failed by the network chaos, and
  cancelled by the app are left out. One that never reached the server (no
  connection) counts as failed, without its time.
- A call the chaos only delayed says so in the inspector
  (`injected: Delay 2000 ms`).

## Network chaos

Testers control chaos from the Network chaos tool. You can also script it,
for example from a quick action:

```dart
final chaos = DebugNetworkChaos.instance;

chaos.applyPreset(DebugNetworkPreset.unstable); // normal, slow, unstable, noNetwork
chaos.setLatency(const Duration(seconds: 2)); // before every request
chaos.setDropRate(0.3); // about 3 in 10 requests lose their connection
chaos.setGlobalFault(DebugNetworkFault.offline); // offline, timeout, unauthorized, serverError, none
chaos.addRule(path: '/orders', fault: DebugNetworkFault.serverError);
chaos.addMockRule(path: '/profile', statusCode: 200, body: '{"name":"Test"}');
chaos.armSessionExpiry(); // next request with the sign-in token gets a 401, once
chaos.reset(); // all off
```

- The presets are the tool's **Network** row: `slow` waits 2 seconds before
  every request, `unstable` waits half a second and loses about 3 requests
  in 10, `noNetwork` fails every request, `normal` turns those off. A preset
  replaces the delay, the global fault and the drop rate, and keeps the
  rules.
- A delay longer than the request's `receiveTimeout` fails with
  `DioExceptionType.receiveTimeout` once it passes, as a server that slow
  would.
- A lost request fails with `DioExceptionType.connectionError`, before it is
  sent. Which ones are lost is random: a retry may go through.
- A rule matches requests whose path contains `path`, or equals it with
  `isExactPath: true`. A rule wins over the global fault
  and the drop rate.
- `addRule` rejects `mockResponse` and `none`; use `addMockRule` for mocks.
- `removeRule(id)` removes one rule; `chaos.settings.rules` lists them.
- Chaos lives in memory only, so a restart always turns it off.
- Chaos applies only to Dio clients with the kit's chaos interceptor. If
  something fails inside the interceptor, it is logged and the request
  goes on untouched.
