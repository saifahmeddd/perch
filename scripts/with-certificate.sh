#!/bin/sh
# Runs a command that can sign as "Perch", using a keychain that exists only for that moment.
# usage: with-certificate.sh <perch.p12> <file with its password> <command...>
set -eu
p12="$1" secret="$2"; shift 2
work="$(mktemp -d)"
keychain="$work/perch.keychain-db"
trap 'security delete-keychain "$keychain" 2>/dev/null; rm -rf "$work"' EXIT

security create-keychain -p perch "$keychain"
security set-keychain-settings "$keychain"
security unlock-keychain -p perch "$keychain"
security import "$p12" -k "$keychain" -P "$(cat "$secret")" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k perch "$keychain" >/dev/null
PERCH_SIGN="$(security find-identity -p codesigning "$keychain" | awk '/Perch/ {print $2; exit}')"
export PERCH_SIGN PERCH_KEYCHAIN="$keychain"
"$@"
