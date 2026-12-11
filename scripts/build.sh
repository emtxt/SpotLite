#!/bin/sh
set -eu

repo_root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
cd "$repo_root"

swift_command=${SWIFT:-swift}
configuration=${SPOTLITE_BUILD_CONFIGURATION:-debug}
app=".build/bundles/$configuration/SpotLite.app"

"$swift_command" test --configuration "$configuration" --disable-xctest "$@"
# SwiftPM builds the executable during the test run. This only locates it.
bin_dir=$("$swift_command" build --configuration "$configuration" --show-bin-path "$@")

mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 755 "$bin_dir/SpotLite" "$app/Contents/MacOS/SpotLite"
install -m 644 Resources/Info.plist "$app/Contents/Info.plist"
install -m 644 Resources/SpotLite.icns "$app/Contents/Resources/SpotLite.icns"
install -m 644 Resources/Expression-LICENSE.txt "$app/Contents/Resources/Expression-LICENSE.txt"
codesign --force --sign - "$app"
