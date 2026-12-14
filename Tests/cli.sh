#!/bin/sh
set -eu
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export CURSORAWAKE_CONFIG="$tmp/config.toml"
cli=${1:-./cursorawake}
"$cli" --help | grep -q 'Usage:'
"$cli" --config > "$tmp/defaults"
test ! -e "$CURSORAWAKE_CONFIG"
"$cli" --init > "$tmp/initialized"
cmp "$tmp/defaults" "$tmp/initialized"
printf 'idle_seconds = 72 # custom\n' > "$CURSORAWAKE_CONFIG"
cp "$CURSORAWAKE_CONFIG" "$tmp/original"
"$cli" --init | grep -q '^idle_seconds = 72$'
cmp "$CURSORAWAKE_CONFIG" "$tmp/original"
reject() {
    if "$cli" "$@" > "$tmp/out" 2> "$tmp/err"; then
        echo "unexpected success: $*" >&2
        exit 1
    fi
    test -s "$tmp/err"
}
reject 0
reject -1
reject xyz
reject 2 3
reject --help extra
reject --config extra
printf 'distance_points = 0\n' > "$CURSORAWAKE_CONFIG"
reject --config
grep -q distance_points "$tmp/err"
reject --init
grep -q '^distance_points = 0$' "$CURSORAWAKE_CONFIG"
echo 'PASS: CLI parsing, initialization and configuration errors'
reject start 0
reject start 25h
reject start 2d
reject stop now
reject status --foo
reject toggle extra
EDITOR=/usr/bin/true "$cli" config edit 2>"$tmp/error" && exit 1
grep -q distance_points "$tmp/error"
