#!/bin/sh
set -eu

reset_settings=false
for argument do
    shift
    case "$argument" in
        --reset-settings) reset_settings=true ;;
        *) set -- "$@" "$argument" ;;
    esac
done

repo_root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
SPOTLITE_BUILD_CONFIGURATION=release SPOTLITE_SKIP_TESTS=1 "$repo_root/scripts/build.sh" "$@"

applications_dir="$HOME/Applications"
destination="$applications_dir/SpotLite.app"
built_app="$repo_root/.build/bundles/release/SpotLite.app"
mkdir -p "$applications_dir"

rm -rf -- "$destination"
ditto "$built_app" "$destination"
printf 'Installed %s\n' "$destination"

was_running=false
if killall -q SpotLite; then
    was_running=true
    while pgrep -x SpotLite >/dev/null; do
        sleep 0.1
    done
fi

if [ "$reset_settings" = true ]; then
    bundle_id=$(plutil -extract CFBundleIdentifier raw "$destination/Contents/Info.plist")
    if defaults read "$bundle_id" >/dev/null 2>&1; then
        defaults delete "$bundle_id"
    fi
    printf 'Cleared saved SpotLite settings\n'
fi

if [ "$was_running" = true ]; then
    open "$destination"
fi
