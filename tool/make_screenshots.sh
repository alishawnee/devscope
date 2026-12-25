#!/usr/bin/env bash
# Makes the pub.dev screenshots: draws the real panel screens with made-up
# data (test/screenshots/screenshots_test.dart) and writes them to
# doc/screenshots/. Fails when an image listed under `screenshots:` in
# pubspec.yaml is missing or over pub.dev's 4 MB limit.
#
# Usage (from anywhere): tool/make_screenshots.sh
set -euo pipefail

cd "$(dirname "$0")/.."

readonly out_dir="doc/screenshots"
readonly max_bytes=$((4 * 1024 * 1024))
readonly images=(
  home
  network_inspector
  network_call
  network_chaos
  mocks
  bug_report
  ui_accessibility
)

mkdir -p "$out_dir"
for image in "${images[@]}"; do
  rm -f "$out_dir/$image.png"
done

# The tag is skipped by default (dart_test.yaml); --run-skipped runs it.
flutter test --tags screenshots --run-skipped test/screenshots

file_size() {
  # GNU stat first, then BSD/macOS stat.
  stat -c %s "$1" 2>/dev/null || stat -f %z "$1"
}

failed=0
total=0
echo
echo "Screenshots in $out_dir:"
for image in "${images[@]}"; do
  path="$out_dir/$image.png"
  if [[ ! -f "$path" ]]; then
    echo "  MISSING  $path"
    failed=1
    continue
  fi
  size=$(file_size "$path")
  total=$((total + size))
  if ((size > max_bytes)); then
    printf '  TOO BIG  %-36s %6d KB (max 4096 KB)\n' "$path" $((size / 1024))
    failed=1
  else
    printf '  ok       %-36s %6d KB\n' "$path" $((size / 1024))
  fi
done

# Every path under `screenshots:` in pubspec.yaml must exist.
while IFS= read -r listed; do
  if [[ ! -f "$listed" ]]; then
    echo "  pubspec.yaml lists $listed, which does not exist"
    failed=1
  fi
done < <(sed -n '/^screenshots:/,/^[^ #-]/s/^ *path: *//p' pubspec.yaml)

echo "  total    $((total / 1024)) KB (every download of the package"
echo "           includes these files)"

if ((failed)); then
  echo "Screenshots: FAILED" >&2
  exit 1
fi
echo "Screenshots: OK"
