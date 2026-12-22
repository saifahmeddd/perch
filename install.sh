#!/bin/sh
# Puts Perch in your Applications folder and opens it. Needs no password.
set -eu

from="${PERCH_FROM:-https://github.com/saifahmeddd/perch/releases/latest/download}"
to="${PERCH_TO:-/Applications}"
file="Perch.zip"

[ "$(uname -s)" = "Darwin" ] || { echo "Perch only runs on a Mac." >&2; exit 1; }
[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || { echo "Perch needs macOS 14 or later." >&2; exit 1; }
[ -w "$to" ] || { to="$HOME/Applications"; mkdir -p "$to"; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work"

curl -fsSL "$from/$file" -o "$file"
curl -fsSL "$from/$file.sha256" -o "$file.sha256"
shasum -a 256 -c "$file.sha256" >/dev/null || { echo "The download is damaged. Nothing was installed." >&2; exit 1; }

ditto -x -k "$file" .
codesign --verify --strict Perch.app || { echo "The download is damaged. Nothing was installed." >&2; exit 1; }
pkill -f "$to/Perch.app/Contents/MacOS/Perch\$" || true
rm -rf "$to/Perch.app"
ditto Perch.app "$to/Perch.app"
echo "Installed $to/Perch.app"
echo "This is an early version. If something goes wrong, please say so: https://github.com/saifahmeddd/perch/issues/new?template=problem.yml"
[ -n "${PERCH_QUIET:-}" ] || open "$to/Perch.app"
