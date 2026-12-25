import 'dart:typed_data';

import 'package:devscope/src/platform/debug_platform.dart';
import 'package:dio/dio.dart';

/// A small fake shop for the in-app mocks tests: every value is made up.
const Map<String, String> testShopMocks = {
  'dev_mocks.yaml': '''
version: 1
name: Test shop
unmatched: passthrough
''',
  'endpoints/products/list.yaml': '''
request: {method: GET, path: /v1/products}
responses:
  - name: empty
    when:
      query: {category: none}
    body: {items: []}
  - name: ok
    body:
      items:
        - {id: 1}
  - name: server_error
    status: 500
    body: {error: boom}
''',
  'endpoints/orders/create.yaml': '''
request: {method: POST, path: /v1/orders}
responses:
  - name: created
    status: 201
    body: {id: 7}
  - name: timeout
    fault: timeout
  - name: offline
    fault: offline
  - name: reset
    fault: connectionReset
  - name: empty
    fault: emptyResponse
''',
  'endpoints/slow.yaml': '''
request: {method: GET, path: /v1/slow}
responses:
  - name: ok
    delay: 2s
    body: {done: true}
''',
  'endpoints/secure.yaml': '''
request: {method: POST, path: /v1/secure}
responses:
  - name: ok
    when:
      body: {pin: "1234"}
    body: {ok: true}
  - name: wrong
    status: 401
    body: {ok: false}
''',
  'scenarios/server_down.yaml': '''
name: Server down
description: Every product list fails.
force:
  "GET /v1/products": server_error
''',
};

/// Answers every request that reaches the network with [body], and counts
/// them.
class FakeNetworkAdapter implements HttpClientAdapter {
  FakeNetworkAdapter({this.body = '{"real": true}'});

  String body;
  int requestCount = 0;

  /// The headers of the last request.
  Map<String, dynamic> lastHeaders = const {};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requestCount++;
    lastHeaders = Map.of(options.headers);
    return ResponseBody.fromString(
      body,
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// A kept file in memory.
class MemoryTextFile implements DebugTextFile {
  String? text;

  @override
  String get fileName => 'memory.json';

  @override
  Future<String?> read() async => text;

  @override
  Future<void> write(String text) async => this.text = text;

  @override
  Future<void> delete() async => text = null;
}
