#!/bin/sh
# Forced command for synced machines' reading key on the always-on host. The client's command is only a label:
# "price-feed" prints the stored auction price feed, anything else (sync_from_github.ps1 sends "private-map")
# prints the private alias map as base64, as the earlier "/usr/bin/base64 -i forever.env" line did.
#
# authorized_keys line: restrict,command="/bin/sh <dir>/wowsync_read.sh <dir>" ssh-ed25519 AAAA... wowsync
set -eu
dir=${1:?usage: wowsync_read.sh <directory>}

case "${SSH_ORIGINAL_COMMAND:-}" in
    price-feed)
        [ -f "$dir/price-feed" ] || { echo 'no price feed is stored.' >&2; exit 3; }
        cat "$dir/price-feed"
        ;;
    *)
        [ -f "$dir/forever.env" ] || { echo 'no alias map is stored.' >&2; exit 3; }
        base64 < "$dir/forever.env"
        ;;
esac
