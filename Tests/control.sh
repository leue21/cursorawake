#!/bin/sh
set -eu
tmp=$(mktemp -d)
export CURSORAWAKE_CONFIG="$tmp/config.toml"
printf 'awake_only = 1\nremember_duration = 0\n' > "$CURSORAWAKE_CONFIG"
./CursorAwake.app/Contents/MacOS/CursorAwake --background > "$tmp/log" 2>&1 &
pid=$!
cleanup() {
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    cat "$tmp/log"
    rm -rf "$tmp"
}
trap cleanup EXIT
for i in $(seq 1 50); do
    if ./cursorawake status --json | grep -q '"mode":"awake"'; then break; fi
    sleep 0.1
done
./cursorawake status --json | grep -q '"mode":"awake"'
./cursorawake start 30m
./cursorawake status --json > "$tmp/status.json"
test "$(plutil -extract running raw "$tmp/status.json")" = true
test "$(plutil -extract remainingSeconds raw "$tmp/status.json")" -gt 1790
id=$(plutil -extract sessionID raw "$tmp/status.json")
./cursorawake duration forever | grep -q 'Until stopped'
./cursorawake duration 2h
./cursorawake status --json > "$tmp/changed.json"
test "$(plutil -extract sessionID raw "$tmp/changed.json")" = "$id"
test "$(plutil -extract remainingSeconds raw "$tmp/changed.json")" -gt 7190
./cursorawake duration 1m
if ./cursorawake start 2h; then exit 1; fi
./cursorawake stop
if ./cursorawake duration 2m; then exit 1; fi
./cursorawake toggle
./cursorawake toggle
./cursorawake start forever
./cursorawake status | grep -q 'Until stopped'
./cursorawake stop
./cursorawake status | grep -q 'Stopped'
echo 'PASS: background app and shared CLI session'
./cursorawake 5m &
foreground=$!
sleep 0.5
./cursorawake status | grep -q 'Active'
kill -INT "$foreground"
wait "$foreground"
./cursorawake status | grep -q 'Stopped'
echo 'PASS: foreground interrupt releases shared session'
