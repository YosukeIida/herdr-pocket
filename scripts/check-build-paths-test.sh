#!/bin/sh
set -eu
cd "$(dirname "$0")"
root="$(mktemp -d)"
trap 'rm -rf "$root"' EXIT
app="$root/Herdr.app"
mkdir "$app"
mkdir "$app/Mods"
printf '\000safe\000' > "$app/Herdr"
python3 check-build-paths.py "$app"

reject() {
  if output="$(python3 check-build-paths.py "$app" 2>&1)"; then
    echo "expected rejection of $1" >&2
    exit 1
  fi
  case "$output" in
    *"/Users/"*|*"$app"*|*"$(id -un)"*) exit 1 ;;
    *"$1"*) ;;
    *) exit 1 ;;
  esac
}

profile=embedded.mobileprovision
id -un > "$app/$profile"
id -un > "$app/Herdr"
python3 check-build-paths.py "$app"
printf '/Users/example/source' >> "$app/$profile"
reject "$profile"
: > "$app/$profile"
id -un > "$app/Mods/$profile"
reject "$profile"
: > "$app/Mods/$profile"
id -un > "$app/Mods/Herdr"
reject 'Herdr'
rm "$app/Mods/Herdr"

printf '\000/Users/example/source\000/Users/example/other\000' > "$app/Herdr"
reject 'Herdr'
echo "$output" | grep -q '2 matches'
printf '\000safe\000' > "$app/Herdr"
id -un > "$app/Mods/local.js"
reject 'local.js'
printf '/Users/example' | iconv -f UTF-8 -t UTF-16BE > "$app/Mods/local.js"
reject 'local.js'
: > "$app/Mods/local.js"
chmod 000 "$app/Mods"
reject 'Mods'
chmod 700 "$app/Mods"
chmod 000 "$app/Mods/local.js"
reject 'local.js'
chmod 600 "$app/Mods/local.js"
ln -s missing "$app/broken"
reject 'broken'
