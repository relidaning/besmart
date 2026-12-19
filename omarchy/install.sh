#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
plugins="$HOME/.config/omarchy/plugins"
dashboard="$plugins/lidaning.dashboard"
bundle=$(mktemp)
trap 'rm -- "$bundle"' EXIT
../node_modules/.bin/esbuild lidaning.besmart/markdown.mjs --bundle --platform=node --format=esm --outfile="$bundle"
omarchy plugin validate "$PWD/lidaning.besmart"
if ! patch --dry-run --silent --reverse --force --fuzz=0 -d "$dashboard" -p1 < dashboard.patch >/dev/null; then
    patch --dry-run --forward --fuzz=0 -d "$dashboard" -p1 < dashboard.patch
    patch --forward --fuzz=0 -d "$dashboard" -p1 < dashboard.patch
fi
spotlight="$plugins/lidaning.spotlight"
if [[ -d "$spotlight" ]]; then
    if ! patch --dry-run --silent --reverse --force --fuzz=0 -d "$spotlight" -p1 < spotlight.patch >/dev/null; then
        patch --forward --fuzz=0 -d "$spotlight" -p1 < spotlight.patch
    fi
    cp ../public/icons/icon.svg "$spotlight/besmart.svg"
fi
cp -R lidaning.besmart "$plugins/"
install -m 644 "$bundle" "$plugins/lidaning.besmart/markdown.mjs"
# The shell may be reloading while the files change.
for attempt in {1..5}; do
    if omarchy-shell shell rescanPlugins; then break; fi
    sleep 1
done
omarchy plugin enable lidaning.besmart
