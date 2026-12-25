#!/usr/bin/env bash
# Fails when a release build (APK, app bundle or iOS archive) still carries
# devscope.
#
# The kit is gated by the compile-time DebugKit.isEnabled, so a release
# build must tree-shake every class of it out of the Dart snapshot. Two
# kinds of markers are looked for in the snapshot:
#
# - string literals only the kit's code holds (the VM service extension
#   names, the crash file name, the chaos log text): they survive
#   `--obfuscate`, so they are always checked;
# - class names: readable only in builds that are not obfuscated, so they
#   are checked when <always-kept-class> (a class every build of the app
#   keeps, such as its splash screen) is found, which proves the names are
#   readable. In an obfuscated build only the literals are checked.
#
# Snapshots looked at:
#   .apk  lib/<abi>/libapp.so
#   .aab  base/lib/<abi>/libapp.so
#   .ipa  Payload/<App>.app/Frameworks/App.framework/App
#
# Usage:
#   check_release_excludes_debug_kit.sh [--expect-qa] <app.apk|app.aab|app.ipa> <always-kept-class> [extra-marker...]
#
# Pass the app's own debug classes (its extra modules) as extra markers;
# they are checked like class names.
#
# QA builds (--dart-define=DEVSCOPE_QA_BUILD=true) carry the kit on
# purpose, and the text "devscope QA build" (DebugKit.qaBuildMarker)
# with it:
#
# - without --expect-qa (every store build): the marker fails the check,
#   with its own message, on top of the kit's other markers;
# - with --expect-qa (the QA pipeline only): the check fails when the
#   marker is MISSING (the define was dropped, so the panel is not there
#   for testers) and when the VM service extensions are still in (a QA
#   build must not have them). The kit's other markers are expected.
#
# CI rule: the store pipeline runs this check WITHOUT --expect-qa on the
# exact artifact it uploads, and never passes DEVSCOPE_QA_BUILD.
set -euo pipefail

usage="usage: $0 [--expect-qa] <app.apk|app.aab|app.ipa> <always-kept-class> [extra-marker...]"
expect_qa=0
if [ "${1:-}" = "--expect-qa" ]; then
  expect_qa=1
  shift
fi
artifact_path="${1:?$usage}"
always_present_marker="${2:?$usage}"
shift 2

# One class per kit area: the home, the module registry, the network
# capture and chaos (they sit in every request's path), the mocks (their
# interceptor and engine), and the logger's Logs tool line (DevLogger itself
# may stay in release; its panel path may not).
class_markers=(
  DebugHomeScreen
  DebugModuleRegistry
  DebugNetworkCaptureInterceptor
  DebugNetworkChaosInterceptor
  DevMockInterceptor
  DevMockEngine
  _DevPanelTalkerLog
  "$@"
)

# Text only the kit's own code holds. Not `(redacted)`: an app may keep
# SensitiveDataRedactor in release to mask its own logs.
literal_markers=(
  ext.devscope.
  devscope_crashes.json
  'Debug network chaos'
  dev_mock_unmatched
  'Dev mocks'
  # The first entry `mock export dart` writes in dev_mocks.g.dart: the
  # generated mock data itself shipped (DevMockSource.generated referenced
  # outside a DebugKit.isEnabled check).
  'devscope mock data'
)

work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT

case "$artifact_path" in
  *.apk) snapshot_pattern='lib/*/libapp.so' ;;
  *.aab) snapshot_pattern='base/lib/*/libapp.so' ;;
  *.ipa) snapshot_pattern='Payload/*.app/Frameworks/App.framework/App' ;;
  *)
    echo "::error::$artifact_path is not an .apk, .aab or .ipa"
    exit 1
    ;;
esac

if ! unzip -q -o "$artifact_path" "$snapshot_pattern" -d "$work_dir"; then
  echo "::error::$artifact_path holds no $snapshot_pattern: is it a release build?"
  exit 1
fi

snapshots=()
while IFS= read -r -d '' snapshot; do
  snapshots+=("$snapshot")
done < <(find "$work_dir" -type f \( -name libapp.so -o -name App \) -print0)
if [ "${#snapshots[@]}" -eq 0 ]; then
  echo "::error::$artifact_path holds no Dart snapshot"
  exit 1
fi

# Compiled in only when DebugKit.isQaBuild is true.
qa_marker='devscope QA build'
# The VM service extensions' prefix: a QA build drops them.
service_extension_marker='ext.devscope.'

if [ "$expect_qa" -eq 1 ]; then
  is_qa_ok=1
  for snapshot in "${snapshots[@]}"; do
    name="${snapshot#"$work_dir"/}"
    if ! LC_ALL=C grep -a -q -F "$qa_marker" "$snapshot"; then
      echo "::error::$name is not a QA build: '$qa_marker' is missing (was --dart-define=DEVSCOPE_QA_BUILD=true passed, without DEBUG_KIT=false?)"
      is_qa_ok=0
    fi
    if LC_ALL=C grep -a -q -F "$service_extension_marker" "$snapshot"; then
      echo "::error::$name still contains the VM service extensions ('$service_extension_marker'), which a QA build drops"
      is_qa_ok=0
    fi
  done
  if [ "$is_qa_ok" -eq 1 ]; then
    echo "QA build: $artifact_path carries the debug kit as a QA build. Never upload it to a store."
    exit 0
  fi
  exit 1
fi

has_debug_kit=0
for snapshot in "${snapshots[@]}"; do
  name="${snapshot#"$work_dir"/}"
  if LC_ALL=C grep -a -q -F "$qa_marker" "$snapshot"; then
    echo "::error::$name is a devscope QA build ('$qa_marker'): it must never reach a store. Rebuild without DEVSCOPE_QA_BUILD."
    has_debug_kit=1
  fi
  for marker in "${literal_markers[@]}"; do
    if LC_ALL=C grep -a -q -F "$marker" "$snapshot"; then
      echo "::error::$name still contains the kit's text '$marker'"
      has_debug_kit=1
    fi
  done
  if ! LC_ALL=C grep -a -q -F "$always_present_marker" "$snapshot"; then
    echo "::warning::$name has no readable class names (an obfuscated build?): only the kit's text was checked"
    continue
  fi
  for marker in "${class_markers[@]}"; do
    if LC_ALL=C grep -a -q -F "$marker" "$snapshot"; then
      echo "::error::$name still contains $marker"
      has_debug_kit=1
    fi
  done
done

if [ "$has_debug_kit" -eq 0 ]; then
  echo "No debug kit code in $artifact_path"
fi
exit "$has_debug_kit"
