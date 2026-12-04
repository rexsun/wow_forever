#!/bin/sh
# Forced command for the publishing key on the always-on host that serves the private alias map
# (Interface/.env) to synced machines. It reads the map as base64 on stdin and replaces the stored copy only when
# the new map keeps every alias the stored one has, because the main machine only ever adds aliases.
#
# authorized_keys line: restrict,command="/bin/sh <dir>/env_map_store.sh <dir>" ssh-ed25519 AAAA... wowsync-publish
# Readers get:          restrict,command="/bin/sh <dir>/wowsync_read.sh <dir>" ssh-ed25519 AAAA... wowsync
set -eu
umask 077
bom=$(printf '\357\273\277')

dir=${1:?usage: env_map_store.sh <directory>}
# The same publishing key also stores the auction price feed; the client's command picks which.
case "${SSH_ORIGINAL_COMMAND:-}" in
    store-price-feed) exec /bin/sh "$(dirname "$0")/feed_store.sh" "$dir" ;;
esac
map="$dir/forever.env"
max_bytes=16777216
mkdir -p "$dir"

work=$(mktemp -d "$dir/.incoming.XXXXXX")
trap 'rm -rf "$work"' EXIT HUP INT TERM

reject() {
    printf 'rejected: %s\n' "$1" >&2
    exit 1
}

head -c "$max_bytes" | tr -d ' \t\r\n' > "$work/map.b64"
[ -s "$work/map.b64" ] || reject 'no map was sent.'
grep -Eq '^[A-Za-z0-9+/]+={0,2}$' "$work/map.b64" || reject 'the input is not base64.'
base64 -d < "$work/map.b64" > "$work/map" 2>/dev/null || reject 'the input is not base64.'

# Line checks ignore CR and a UTF-8 BOM, so a map saved on Windows is judged by its content.
normalized() {
    tr -d '\r' < "$1" | sed "1s/^$bom//"
}

normalized "$work/map" > "$work/new"
if grep -Ev '^(#.*|[A-Za-z_][A-Za-z0-9_]*=.*|[[:space:]]*)$' "$work/new" > /dev/null; then
    reject 'the map has lines that are not assignments.'
fi
[ "$(grep -Ec '^WTF_MAP_VERSION="?1"?[[:space:]]*$' "$work/new")" = 1 ] || reject 'the map has no WTF_MAP_VERSION 1.'

alias_pattern='^WTF_(TEXT|NUMBER)_[0-9]{7}='
grep -E "$alias_pattern" "$work/new" | sed 's/[[:space:]]*$//' > "$work/new-aliases" || true
if [ -f "$map" ]; then
    if cmp -s "$work/map" "$map"; then
        echo 'unchanged'
        exit 0
    fi
    normalized "$map" | grep -E "$alias_pattern" | sed 's/[[:space:]]*$//' > "$work/old-aliases" || true
    if [ -s "$work/old-aliases" ] && grep -Fxv -f "$work/new-aliases" "$work/old-aliases" > "$work/dropped"; then
        reject "the map drops or changes $(wc -l < "$work/dropped" | tr -d ' ') stored alias(es)."
    fi
    cp -p "$map" "$map.bak"
fi
mv -f "$work/map" "$map"
echo "stored $(wc -l < "$work/new-aliases" | tr -d ' ') alias(es)"
