import 'dart:async';
import 'dart:convert';

import 'package:devscope/src/network/capture/debug_request_extras.dart';
import 'package:devscope/src/qa/debug_qa_build.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

/// Where `DevMocks` reads a mocks folder from: its files, by path relative
/// to the folder (or with the folder's name in front, `mocks/…`: the
/// folder holding `dev_mocks.yaml` is found either way).
///
/// - [DevMockSource.generated]: the RECOMMENDED source. A const map written
///   by `dart run devscope:mock export dart`; referenced only behind
///   `DebugKit.isEnabled`, a release build drops it.
/// - [DevMockSource.map]: files the app builds or holds itself (tests).
/// - [DevMockSource.assets]: the folder bundled as Flutter assets. Assets
///   ship in EVERY build, release included, unless the app bundles them
///   for a debug flavor only: prefer [DevMockSource.generated].
/// - [DevMockSource.url]: fetched from a running mock server
///   (`dart run devscope:mock serve`), so edits on the Mac reach the
///   phone with a reload, without a rebuild.
abstract class DevMockSource {
  const DevMockSource();

  /// The files of [files], as given.
  const factory DevMockSource.map(Map<String, String> files) = _DevMapSource;

  /// The const map `dart run devscope:mock export dart` writes
  /// (`devGeneratedMocks`).
  const factory DevMockSource.generated(Map<String, String> files) =
      _DevGeneratedSource;

  /// Every asset under [folder] (`mocks/`), listed with Flutter's
  /// `AssetManifest`; read from [bundle], `rootBundle` when null.
  ///
  /// Add the folder's sub-folders to the app's pubspec `assets:` (Flutter
  /// does not list nested folders by itself).
  factory DevMockSource.assets(String folder, {AssetBundle? bundle}) =
      _DevAssetsSource;

  /// The files a running dev mock server gives at [url] (for example
  /// `http://192.168.1.20:8080/__dev/mocks`): a JSON object of path to
  /// content, or `{"files": {path: content}}`. Read with [dio], a plain
  /// `Dio` when null; give one with the app's proxy or certificate setup
  /// when needed. The app's Dio may carry the kit's interceptors: the
  /// mock interceptor passes this read straight on (it is marked in
  /// `RequestOptions.extra`), so it never waits for the mocks it reads.
  ///
  /// The read fails after [timeout] (5 seconds by default; the plain
  /// `Dio`'s connect and receive timeouts too), so an unreachable server
  /// shows as a load error in the Mocks tool, and the app's requests go
  /// on instead of waiting for it.
  ///
  /// [headers] are sent with the read. A server started on a LAN address
  /// (`mock serve --host 0.0.0.0`) needs its admin token on every `/__dev/`
  /// call, `/__dev/mocks` included:
  ///
  /// ```dart
  /// DevMockSource.url(
  ///   'http://192.168.1.20:8080/__dev/mocks',
  ///   headers: {'X-Dev-Admin-Token': '<token serve printed>'},
  /// )
  /// ```
  ///
  /// Keep the token out of source control (`--dart-define`, for example).
  ///
  /// `http://` on a LAN can be read and changed by anyone on that network:
  /// fine for debug builds on a trusted network; prefer `https://`. Android
  /// 9+ and iOS (ATS) block cleartext unless a debug-only network setting
  /// allows it. A QA build (`DebugKit.isQaBuild`) refuses `http://`: the
  /// read fails, and the Mocks tool shows why.
  factory DevMockSource.url(
    String url, {
    Dio? dio,
    Duration timeout,
    Map<String, String> headers,
  }) = _DevUrlSource;

  /// Where the files come from, as the Mocks tool shows it.
  String get description;

  /// The files, by path. Throws when they cannot be read; `DevMocks` shows
  /// the error in the Mocks tool.
  Future<Map<String, String>> read();
}

class _DevMapSource extends DevMockSource {
  const _DevMapSource(this.files);

  final Map<String, String> files;

  @override
  String get description => 'Files given by the app (${files.length})';

  @override
  Future<Map<String, String>> read() async => Map.of(files);
}

class _DevGeneratedSource extends DevMockSource {
  const _DevGeneratedSource(this.files);

  final Map<String, String> files;

  @override
  String get description => 'Generated Dart (${files.length} files)';

  @override
  Future<Map<String, String>> read() async => Map.of(files);
}

class _DevAssetsSource extends DevMockSource {
  _DevAssetsSource(String folder, {this._bundle})
    : folder = folder.endsWith('/') ? folder : '$folder/';

  final String folder;
  final AssetBundle? _bundle;

  @override
  String get description => 'Assets in $folder';

  @override
  Future<Map<String, String>> read() async {
    final bundle = _bundle ?? rootBundle;
    // Once read, the bundle gives its manifest at once (a synchronous
    // future), and an error thrown before the caller listens is reported as
    // uncaught too. `Future.value` makes it a normal future.
    final manifest = await Future.value(
      AssetManifest.loadFromAssetBundle(bundle),
    );
    final paths =
        manifest.listAssets().where((path) => path.startsWith(folder)).toList()
          ..sort();
    if (paths.isEmpty) {
      throw StateError(
        'No asset under $folder. Add the folder and each of its sub-folders '
        '(endpoints/, scenarios/, bodies/) to the pubspec "assets:" list.',
      );
    }
    return {
      for (final path in paths)
        path: await bundle.loadString(path, cache: false),
    };
  }
}

class _DevUrlSource extends DevMockSource {
  _DevUrlSource(
    this.url, {
    this._dio,
    this.timeout = const Duration(seconds: 5),
    this.headers = const {},
  });

  final String url;
  final Dio? _dio;
  final Duration timeout;
  final Map<String, String> headers;

  @override
  String get description => 'Mock server at $url';

  @override
  Future<Map<String, String>> read() async {
    if (DebugQaBuild.isQaBuild &&
        Uri.tryParse(url.trim())?.scheme.toLowerCase() != 'https') {
      throw StateError(
        'A QA build reads mocks over https:// only, not from $url: anyone '
        'on the network could read or change them.',
      );
    }
    final dio =
        _dio ??
        Dio(BaseOptions(connectTimeout: timeout, receiveTimeout: timeout));
    try {
      final response = await dio
          .get<String>(
            url,
            options: Options(
              responseType: ResponseType.plain,
              headers: headers.isEmpty ? null : Map.of(headers),
              extra: {DebugRequestExtras.skipMocksKey: true},
            ),
          )
          .timeout(
            timeout,
            onTimeout: () => throw TimeoutException(
              'The mock server at $url did not answer within '
              '${timeout.inMilliseconds} ms. Is it running '
              '(dart run devscope:mock serve), and is the phone '
              'on the same network?',
              timeout,
            ),
          );
      return decodeFiles(response.data);
    } finally {
      if (_dio == null) dio.close(force: true);
    }
  }

  /// [data] as files: a JSON object of path to content, or one with a
  /// `files` object.
  static Map<String, String> decodeFiles(Object? data) {
    final decoded = data is String ? jsonDecode(data) : data;
    final files = switch (decoded) {
      {'files': final Map<Object?, Object?> files} => files,
      final Map<Object?, Object?> files => files,
      _ => throw const FormatException(
        'The mock server answered no files: expected a JSON object of '
        'path to content, or {"files": {...}}.',
      ),
    };
    return {
      for (final MapEntry(:key, :value) in files.entries)
        if (key is String && value is String) key: value,
    };
  }
}
