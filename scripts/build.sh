#!/bin/sh
set -eu

repo_root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
cd "$repo_root"

swift_command=${SWIFT:-swift}
configuration=${SPOTLITE_BUILD_CONFIGURATION:-debug}
app=".build/bundles/$configuration/SpotLite.app"

if [ "${SPOTLITE_SKIP_TESTS:-0}" = 1 ]; then
    "$swift_command" build --configuration "$configuration" --product SpotLite "$@"
else
    # SwiftPM also builds the executable during the test run.
    "$swift_command" test --configuration "$configuration" --disable-xctest "$@"
fi
bin_dir=$("$swift_command" build --configuration "$configuration" --show-bin-path "$@")

mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 755 "$bin_dir/SpotLite" "$app/Contents/MacOS/SpotLite"
install -m 644 Resources/Info.plist "$app/Contents/Info.plist"
install -m 644 Resources/SpotLite.icns "$app/Contents/Resources/SpotLite.icns"
install -m 644 LICENSE.txt "$app/Contents/Resources/LICENSE.txt"

set --
if [ "$configuration" = release ]; then
    set -- --options runtime
fi
if [ "${SPOTLITE_APP_SANDBOX:-1}" = 1 ]; then
    set -- "$@" --entitlements Resources/Sandbox.entitlements
fi
codesign --force --sign - "$@" "$app"
