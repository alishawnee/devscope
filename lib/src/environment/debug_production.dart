import 'dart:math';

import 'package:devscope/src/config/devscope_config.dart';

/// Whether [environment] is production: by its flag, or by its host
/// (`DevScopeQaAccess.productionHosts`).
bool debugIsProductionEnvironment(
  DebugKitEnvironmentInfo environment,
  DevScopeConfig config,
) =>
    environment.isProduction ||
    debugIsProductionHost(_uriOf(environment.baseUrl)?.host ?? '', config);

/// Whether [host] is one of `DevScopeQaAccess.productionHosts`, or a
/// subdomain of one.
bool debugIsProductionHost(String host, DevScopeConfig config) {
  final name = host.toLowerCase();
  if (name.isEmpty) return false;
  for (final productionHost
      in config.qaAccess?.productionHosts ?? const <String>{}) {
    final candidate = productionHost.trim().toLowerCase();
    if (candidate.isEmpty) continue;
    if (name == candidate || name.endsWith('.$candidate')) return true;
  }
  return false;
}

/// Whether a request to [url] goes to production, whatever server the app
/// uses now: a call kept from before the app switched does.
///
/// Servers of `DevScopeConfig.environments` that share a host are told
/// apart by the port, then the path, of their `baseUrl`. A port or a path of
/// none of them (`http://` in place of `https://`) counts as production when
/// one of them is.
bool debugIsProductionUrl(String url, DevScopeConfig config) {
  final uri = _uriOf(url);
  if (uri == null) return false;
  if (debugIsProductionHost(uri.host, config)) return true;
  final onHost = [
    for (final environment in config.environments)
      if (_uriOf(environment.baseUrl) case final base?
          when base.host == uri.host)
        (base: base, isProduction: environment.isProduction),
  ];
  final path = _folderOf(uri);
  final matching = [
    for (final server in onHost)
      if (server.base.port == uri.port &&
          path.startsWith(_folderOf(server.base)))
        server,
  ];
  if (matching.isEmpty) return onHost.any((server) => server.isProduction);
  final closest = matching
      .map((server) => _folderOf(server.base).length)
      .reduce(max);
  return matching.any(
    (server) => server.isProduction && _folderOf(server.base).length == closest,
  );
}

Uri? _uriOf(String url) {
  final uri = Uri.tryParse(url.trim());
  return uri == null || uri.host.isEmpty ? null : uri;
}

/// The path of [uri] ending in `/`, so `/dev` is no part of `/device`.
String _folderOf(Uri uri) => uri.path.endsWith('/') ? uri.path : '${uri.path}/';
