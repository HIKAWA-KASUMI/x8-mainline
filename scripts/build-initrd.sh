#!/bin/sh
# Build initrd-wifi3.img from a stock postmarketOS initrd.
#
# Usage: ./build-initrd.sh /path/to/stock-initrd.img [outfile]
#
# The stock initrd ships in pmaports / pmbootstrap output. This script
# overwrites its /init with our patched copy (dynamic mmcblk discovery,
# firmware staging) and repacks with the same newc/gzip format.
set -e

BASE="${1:?usage: $0 /path/to/stock-initrd.img [outfile]}"
OUT="${2:-$PWD/initrd-wifi3.img}"
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "==> unpacking $BASE"
cd "$WORK"
if file "$BASE" | grep -q gzip; then
	gzip -dc "$BASE" | cpio -idm --quiet
else
	cpio -idm --quiet < "$BASE"
fi

echo "==> installing patched init"
install -m 755 "$HERE/../initrd/init" init
install -m 644 "$HERE/../initrd/init_functions.sh" init_functions.sh

echo "==> repacking"
find . -print0 | cpio --null -o --format=newc 2>/dev/null | gzip -9 > "$OUT"

echo "==> done: $OUT"
ls -l "$OUT"
