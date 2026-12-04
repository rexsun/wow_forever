#!/bin/sh
# Tests feed_store.sh, its dispatch from env_map_store.sh and wowsync_read.sh with the platform's own sh, grep,
# gzip and base64 (Git Bash on Windows, BSD tools on macOS).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
dir="$root/store dir"
checks=0

fail() {
    printf 'FAIL: %s\n' "$1" >&2
    exit 1
}

payload() {
    printf 'AHFEED 1 %s 114 dynamic-forever-us\n' "$1"
    printf -- '-- AHFEED 1 %s 114 dynamic-forever-us\nAuctionPriceFeedData = {}\n' "$1" | gzip -c | base64
}

publish() {
    SSH_ORIGINAL_COMMAND=store-price-feed sh "$here/env_map_store.sh" "$dir" 2> "$root/stderr"
}

expect_reject() {
    if out=$(printf '%s' "$1" | publish); then fail "$2 (got: $out)"; fi
    grep -q '^rejected: ' "$root/stderr" || fail "$2 must explain the rejection"
    checks=$((checks + 1))
}

[ "$(payload 100 | publish)" = 'stored snapshot 100' ] || fail 'a first feed must be stored'
[ "$(head -n 1 "$dir/price-feed")" = 'AHFEED 1 100 114 dynamic-forever-us' ] || fail 'the stored feed must keep its header'
[ "$(payload 100 | publish)" = 'unchanged' ] || fail 'the same snapshot must be reported unchanged'
[ "$(payload 200 | publish)" = 'stored snapshot 200' ] || fail 'a newer snapshot must replace the stored one'
[ "$(head -n 1 "$dir/price-feed.bak" | cut -d ' ' -f 3)" = '100' ] || fail 'the replaced feed must be kept as price-feed.bak'
[ ! -f "$dir/forever.env" ] || fail 'storing a feed must not create an alias map'
checks=$((checks + 6))

expect_reject "$(payload 150)" 'an older snapshot must be refused'
expect_reject "$(printf 'AHFEED 2 300 114 x\nAAAA\n')" 'an unknown format version must be refused'
expect_reject "$(printf 'AHFEED 1 300 114 dynamic-forever-us\nnot base64!\n')" 'data that is not base64 must be refused'
expect_reject "$(printf 'AHFEED 1 300 114 dynamic-forever-us\n%s\n' "$(printf 'plain' | base64)")" 'data that is not gzip must be refused'
expect_reject "$(printf 'AHFEED 1 300 114 dynamic-forever-us\n')" 'a feed without data must be refused'
if printf '' | publish > /dev/null; then fail 'empty input must be refused'; fi
[ "$(head -n 1 "$dir/price-feed" | cut -d ' ' -f 3)" = '200' ] || fail 'a refused feed must leave the stored one in place'
[ -z "$(find "$dir" -name '.incoming*')" ] || fail 'no temporary folder may be left behind'
checks=$((checks + 3))

printf 'WTF_MAP_VERSION="1"\n' > "$dir/forever.env"
[ "$(SSH_ORIGINAL_COMMAND=price-feed sh "$here/wowsync_read.sh" "$dir")" = "$(cat "$dir/price-feed")" ] || fail 'readers asking for price-feed must get the stored feed'
[ "$(SSH_ORIGINAL_COMMAND=private-map sh "$here/wowsync_read.sh" "$dir" | base64 -d)" = 'WTF_MAP_VERSION="1"' ] || fail 'readers asking for private-map must still get the map as base64'
[ "$(sh "$here/wowsync_read.sh" "$dir" | base64 -d)" = 'WTF_MAP_VERSION="1"' ] || fail 'a reader without a command must get the map'
rm "$dir/price-feed"
if SSH_ORIGINAL_COMMAND=price-feed sh "$here/wowsync_read.sh" "$dir" > /dev/null 2>&1; then fail 'a missing feed must fail'; fi
checks=$((checks + 4))

echo "$checks price feed store checks passed."
