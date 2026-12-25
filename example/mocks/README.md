# Example mocks: a fake shop API

Every value here is made up. Copy this folder into your app as `mocks/`
to start, then replace it with your own API. The format is described in
[doc/mocks_format.md](../../doc/mocks_format.md).

| Endpoint | Shows |
| --- | --- |
| `POST /v1/auth/otp/request` | A body check (`notMatches`) for a bad phone, templates, `setState: reset`. |
| `POST /v1/auth/otp/verify` | State: code `000000` signs in; after three wrong codes it answers 429. |
| `POST /v1/auth/pin/confirm` | A lockout: two wrong PINs answer 401, then 423 until state is reset. PIN `1234`. |
| `GET, HEAD /v1/products` | A query condition (`?category=none` is empty), a `bodyFile`. |
| `GET /v1/products/{id}` | A path parameter; ids `0` and `999` answer 404. |
| `POST /v1/orders` | A body path (`items[0].sku` of `SKU-0` is out of stock), the call counter, a `timeout` fault (forced by `slow_network`). |
| `GET /v1/orders/{orderId}/status` | `response_order: sequence`: pending, pending, then shipped. |
| `GET /v1/reports/sales` | A 3 second delay. |
| `GET /static/<name>.txt` | A `pathPattern` with a named group, a text body. |

Scenarios: `happy_path`, `pin_locked` (the next PIN is locked) and
`slow_network` (every call takes 2 s, creating an order times out).

Only `dev_mocks.yaml`, `endpoints/`, `scenarios/` and `bodies/` are mocks:
this README is not read, served or exported, and every `bodyFile` points
under `bodies/`.

## Try it

From `example/`, after `flutter pub get`:

- **Check:** `dart run devscope:mock validate`
- **Local server (Dart):** `dart run devscope:mock serve`, then
  `curl http://127.0.0.1:8080/v1/products/42`. Switch scenarios with
  `dart run devscope:mock scenario pin_locked` (or `off`).
- **From a phone:** `dart run devscope:mock serve --host 0.0.0.0`
  prints the computer's addresses and an admin token. Read the mocks in
  the app with `DevMockSource.url('http://<address>:8080/__dev/mocks',
  headers: {'X-Dev-Admin-Token': '<token>'})`, and pass the token to
  `mock scenario --admin-token <token>`. Use a trusted network only.
- **WireMock (Docker):** stop `serve`, then
  `dart run devscope:mock start`; `dart run devscope:mock stop`
  when done.
- **In the app:** run the example app, open the panel, turn on **Mocks**
  and tap **List products (mockable)**. The app reads
  `lib/debug/dev_mocks.g.dart`: after editing these files, run
  `dart run devscope:mock export dart` to write it again.
