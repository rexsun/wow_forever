#!/bin/sh
# Stores the auction price feed that the main machine's feed task publishes, for synced machines to fetch.
# env_map_store.sh hands the publishing key's "store-price-feed" requests here, so the key needs no second
# authorized_keys line. Input: one header line "AHFEED 1 <snapshot> <house> <namespace>", then base64 of the
# gzipped Data.lua. The stored copy is replaced only by a newer snapshot; the previous one is kept as .bak.
set -eu
umask 077

dir=${1:?usage: feed_store.sh <directory>}
feed="$dir/price-feed"
max_bytes=33554432
mkdir -p "$dir"

work=$(mktemp -d "$dir/.incoming-feed.XXXXXX")
trap 'rm -rf "$work"' EXIT HUP INT TERM

reject() {
    printf 'rejected: %s\n' "$1" >&2
    exit 1
}

head -c "$max_bytes" > "$work/raw"
[ -s "$work/raw" ] || reject 'no feed was sent.'
header=$(head -n 1 "$work/raw" | tr -d '\r')
printf '%s\n' "$header" | grep -Eq '^AHFEED 1 [0-9]{1,12} [0-9]{1,9} [a-z0-9-]{1,64}$' || reject 'the feed has no valid header.'
tail -n +2 "$work/raw" | tr -d ' \t\r\n' > "$work/body.b64"
[ -s "$work/body.b64" ] || reject 'the feed has no data.'
grep -Eq '^[A-Za-z0-9+/]+={0,2}$' "$work/body.b64" || reject 'the feed data is not base64.'
base64 -d < "$work/body.b64" > "$work/body.gz" 2>/dev/null || reject 'the feed data is not base64.'
# A gzip stream starts with 1f 8b.
[ "$(head -c 2 "$work/body.gz" | od -An -tx1 | tr -d ' \n')" = '1f8b' ] || reject 'the feed data is not gzip.'

snapshot=$(printf '%s\n' "$header" | cut -d ' ' -f 3)
if [ -f "$feed" ]; then
    stored=$(head -n 1 "$feed" | cut -d ' ' -f 3)
    case "$stored" in
        ''|*[!0-9]*) stored=0 ;;
    esac
    if [ "$snapshot" -eq "$stored" ]; then
        echo 'unchanged'
        exit 0
    fi
    [ "$snapshot" -gt "$stored" ] || reject "snapshot $snapshot is older than the stored $stored."
    cp -p "$feed" "$feed.bak"
fi
{ printf '%s\n' "$header"; cat "$work/body.b64"; printf '\n'; } > "$work/feed"
mv -f "$work/feed" "$feed"
echo "stored snapshot $snapshot"
