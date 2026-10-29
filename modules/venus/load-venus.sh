#!/bin/sh
# Meizu X8 (m1852): load the Venus V4L2 decoder/encoder stack.
#
# The stock firmware is split (venus.mdt + venus.b00..b04) in the modem
# partition, mounted at /firmware by the initrd. The DTB asks for
# qcom/sdm710/m1852/venus.mbn; qcom_mdt_load() derives the segments from
# the basename, so venus.mbn -> venus.mdt + venus.bNN works.
#
# Usage: ./load-venus.sh [/path/to/unpacked/modules]
set -e
D="${1:-$(cd "$(dirname "$0")" && pwd)}"
FW=/lib/firmware/qcom/sdm710/m1852

[ -e /firmware/image/venus.mdt ] || {
	echo "no stock venus firmware at /firmware/image (is /firmware mounted?)" >&2
	exit 1
}
mkdir -p "$FW"
for f in venus.mdt venus.b00 venus.b01 venus.b02 venus.b03 venus.b04; do
	[ -e "$FW/$f" ] || ln -s "/firmware/image/$f" "$FW/$f"
done
[ -e "$FW/venus.mbn" ] || ln -s /firmware/image/venus.mdt "$FW/venus.mbn"

load() {
	lsmod | grep -q "^$2 " || insmod "$D/$1"
}
load mc.ko mc
load videodev.ko videodev
load videobuf2-common.ko videobuf2_common
load videobuf2-v4l2.ko videobuf2_v4l2
load videobuf2-memops.ko videobuf2_memops
load videobuf2-dma-contig.ko videobuf2_dma_contig
load v4l2-mem2mem.ko v4l2_mem2mem
load venus-core.ko venus_core
load venus-dec.ko venus_dec
load venus-enc.ko venus_enc

ls -l /dev/video0 /dev/video1 2>/dev/null || true
