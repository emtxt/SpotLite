#!/bin/sh
set -eu

repo_root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
SPOTLITE_BUILD_CONFIGURATION=release SPOTLITE_SKIP_TESTS=1 "$repo_root/scripts/build.sh" "$@"

applications_dir="$HOME/Applications"
destination="$applications_dir/SpotLite.app"
built_app="$repo_root/.build/bundles/release/SpotLite.app"
mkdir -p "$applications_dir"

rm -rf -- "$destination"
ditto "$built_app" "$destination"
printf 'Installed %s\n' "$destination"

if killall -q SpotLite; then
    while pgrep -x SpotLite >/dev/null; do
        sleep 0.1
    done
    open "$destination"
fi
