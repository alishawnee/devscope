#!/usr/bin/env bash
# Proves the lower bounds in pubspec.yaml: resolves every dependency to its
# lowest allowed version, analyzes and tests, then restores the lock file.
#
# Usage (from the package root): tool/check_lower_bounds.sh
#
# A transitive package's lowest version can predate the current SDK (for
# example platform 3.0.0, which no longer compiles); such packages are
# overridden here, as they are not the kit's own bounds.
set -euo pipefail

# pubspec.lock is not committed (a package's lock file is git-ignored), so
# a fresh checkout such as CI has none: back it up only when it exists.
backup="$(mktemp -d)"
cp pubspec.yaml "$backup/"
had_lock=false
if [ -f pubspec.lock ]; then
  cp pubspec.lock "$backup/"
  had_lock=true
fi
restore() {
  cp "$backup/pubspec.yaml" .
  if [ "$had_lock" = true ]; then
    cp "$backup/pubspec.lock" .
  else
    rm -f pubspec.lock
  fi
  flutter pub get >/dev/null
}
trap restore EXIT

printf '\ndependency_overrides:\n  platform: ^3.1.5\n' >> pubspec.yaml
flutter pub downgrade
flutter analyze
flutter test
