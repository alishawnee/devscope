import 'dart:io';

/// Whether [host] (a `--host` value) listens on this computer only.
bool devMockIsLoopbackHost(String host) {
  final bare = host.trim().toLowerCase();
  if (bare == 'localhost') return true;
  final address = InternetAddress.tryParse(
    bare.startsWith('[') && bare.endsWith(']')
        ? bare.substring(1, bare.length - 1)
        : bare,
  );
  return address != null && address.isLoopback;
}

/// The address a client on this computer or, for a host that listens on
/// every address, another device calls for the mocks on [host]:[port].
String devMockBaseUrl(String host, int port) {
  final bare = host.trim();
  if (bare == '0.0.0.0' || devMockIsAnyIpv6(bare)) {
    return 'http://<this-computer-ip>:$port';
  }
  return 'http://${_bracketed(bare)}:$port';
}

/// The address to call the mocks on [host]:[port] from this computer.
String devMockLocalUrl(String host, int port) {
  final bare = host.trim();
  return bare == '0.0.0.0' || devMockIsAnyIpv6(bare)
      ? 'http://127.0.0.1:$port'
      : 'http://${_bracketed(bare)}:$port';
}

/// Whether [host] is `::` (every address), in brackets or not.
bool devMockIsAnyIpv6(String host) => host == '::' || host == '[::]';

/// [host] for a URL: an IPv6 address needs brackets.
String _bracketed(String host) =>
    host.contains(':') && !host.startsWith('[') ? '[$host]' : host;

/// The address Docker publishes a port on for [host] (`server.host`): it
/// takes IP addresses only, so a name (`localhost`) is this computer.
String devMockDockerHost(String host) {
  final bare = host.trim();
  final address = bare.startsWith('[') && bare.endsWith(']')
      ? bare.substring(1, bare.length - 1)
      : bare;
  return InternetAddress.tryParse(address) == null ? '127.0.0.1' : address;
}
