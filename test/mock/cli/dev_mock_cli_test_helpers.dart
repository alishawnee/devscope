import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:devscope/src/mock/cli/dev_mock_cli.dart';
import 'package:devscope/src/mock/cli/dev_mock_cli_context.dart';

/// The fixtures of the mocks CLI tests.
const String cliFixtures = 'test/mock/cli/fixtures';

/// The fixed time of the CLI tests.
final DateTime cliTestNow = DateTime.utc(2026, 3, 4, 5, 6, 7);

/// What one `mock` run printed and returned.
typedef MockRun = ({int code, String out, String err});

/// Runs `mock` with [arguments] in [root].
Future<MockRun> runMock(
  List<String> arguments, {
  required Directory root,
  DevMockProcessRunner? runProcess,
  Future<void> Function()? waitForStop,
  void Function(Uri address)? onServing,
}) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final code = await runDevMockCli(
    arguments,
    root: root,
    out: out,
    err: err,
    runProcess: runProcess,
    clock: () => cliTestNow,
    waitForStop: waitForStop,
    onServing: onServing,
  );
  return (code: code, out: out.toString(), err: err.toString());
}

/// A new temporary folder.
Directory tempFolder(String name) =>
    Directory.systemTemp.createTempSync('dev_mock_cli_$name');

/// Copies the folder [from] into [to] (created).
void copyFolder(String from, String to) {
  final source = Directory(from);
  for (final entity in source.listSync(recursive: true)) {
    if (entity is! File) continue;
    final relative = devMockRelativePath(source.path, entity.path);
    final target = File('$to/$relative');
    target.parent.createSync(recursive: true);
    entity.copySync(target.path);
  }
}

/// Every file under [folder] by relative path, dot files included.
Map<String, String> filesIn(Directory folder) => {
  for (final entity in folder.listSync(recursive: true))
    if (entity is File)
      devMockRelativePath(folder.path, entity.path): entity.readAsStringSync(),
};

/// The answer of one HTTP call.
typedef HttpReply = ({int status, String body, HttpHeaders headers});

/// Calls [method] [url] with an optional JSON [body] and [headers].
///
/// Uses a real [HttpClient] even when a Flutter test binding is set up:
/// `TestWidgetsFlutterBinding` installs global [HttpOverrides] whose
/// clients answer every call with 400 and never reach the network, so a
/// call to a local `mock serve` would fail.
Future<HttpReply> httpCall(
  String method,
  Uri url, {
  Object? body,
  Map<String, String> headers = const {},
}) async {
  final client = HttpOverrides.runWithHttpOverrides(
    HttpClient.new,
    _RealHttpOverrides(),
  );
  try {
    final request = await client.openUrl(method, url);
    headers.forEach(request.headers.set);
    if (body != null) {
      final bytes = utf8.encode(jsonEncode(body));
      request.headers.contentType = ContentType.json;
      request.contentLength = bytes.length;
      request.add(bytes);
    }
    final response = await request.close().timeout(const Duration(seconds: 10));
    final text = await utf8.decoder.bind(response).join();
    return (status: response.statusCode, body: text, headers: response.headers);
  } finally {
    client.close(force: true);
  }
}

/// Overrides that keep the real [HttpClient] (the base implementation).
class _RealHttpOverrides extends HttpOverrides {}

/// [text] decoded as a JSON object.
Map<String, Object?> jsonObject(String text) =>
    (jsonDecode(text) as Map).cast<String, Object?>();
