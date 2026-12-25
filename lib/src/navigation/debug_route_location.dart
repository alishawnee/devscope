/// An error for [location] typed in the debug Navigation screen, or null
/// when it is an in-app location (a path from `/`, with an optional query).
String? validateDebugRouteLocation(String location) {
  final trimmed = location.trim();
  if (!trimmed.startsWith('/')) return 'Start with /, such as /home';
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.hasScheme || uri.hasAuthority) {
    return 'Enter an in-app path, not a full URL';
  }
  return null;
}
