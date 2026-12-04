#!/bin/sh
# Tests env_map_store.sh with the platform's own sh, sed, grep and base64 (Git Bash on Windows, BSD tools on macOS).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
store="$here/env_map_store.sh"
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
dir="$root/map dir"
checks=0

fail() {
    printf 'FAIL: %s\n' "$1" >&2
    exit 1
}

send() {
    printf '%s' "$1" | base64 | tr -d '\n' | sh "$store" "$dir" 2> "$root/stderr"
}

expect_reject() {
    if out=$(send "$1"); then fail "$2 (got: $out)"; fi
    grep -q '^rejected: ' "$root/stderr" || fail "$2 must explain the rejection"
    checks=$((checks + 1))
}

v1=$(printf '# private\nWTF_MAP_VERSION="1"\nWTF_TEXT_0000001="Alpha"\n')
v2=$(printf '%s\nWTF_NUMBER_0000002="7"\n' "$v1")

[ "$(send "$v1")" = 'stored 1 alias(es)' ] || fail 'a first map must be stored'
printf '%s' "$v1" | cmp -s "$dir/forever.env" - || fail 'the stored map must keep the exact bytes'
[ "$(send "$v1")" = 'unchanged' ] || fail 'the same map must be reported unchanged'
[ "$(send "$v2")" = 'stored 2 alias(es)' ] || fail 'a map that adds aliases must replace the stored one'
[ -f "$dir/forever.env.bak" ] || fail 'the replaced map must be kept as forever.env.bak'
checks=$((checks + 4))

expect_reject "$v1" 'a map that drops an alias must be refused'
expect_reject "$(printf '%s\n' "$v2" | sed 's/Alpha/Beta/')" 'a map that changes an alias must be refused'
expect_reject 'WTF_TEXT_0000001="Alpha"' 'a map without WTF_MAP_VERSION must be refused'
expect_reject "$(printf '%s\nnot an assignment\n' "$v2")" 'a map with foreign lines must be refused'
if out=$(printf 'not base64!' | sh "$store" "$dir" 2> /dev/null); then fail 'input that is not base64 must be refused'; fi
if out=$(printf '' | sh "$store" "$dir" 2> /dev/null); then fail 'empty input must be refused'; fi
grep -q 'WTF_NUMBER_0000002' "$dir/forever.env" || fail 'a refused map must leave the stored one in place'
checks=$((checks + 3))

windows=$(printf '\357\273\277%s\r\nWTF_TEXT_0000003="Gamma"\r\n' "$(printf '%s' "$v2" | sed 's/$/\r/')")
[ "$(send "$windows")" = 'stored 3 alias(es)' ] || fail 'a map with a BOM and CRLF line endings must be judged by its content'
[ -z "$(find "$dir" -name '.incoming.*')" ] || fail 'no temporary folder may be left behind'
checks=$((checks + 2))

echo "$checks env map store checks passed."
