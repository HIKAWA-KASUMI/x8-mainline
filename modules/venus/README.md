# Venus video decode/encode modules

Prebuilt modules for the X8 kernel (`7.1.3-sdm670`, sdm670-mainline v7.1.3 +
`kernel/patches/24,25,26`):

- `venus-core.ko`, `venus-dec.ko`, `venus-enc.ko`
- V4L2 dependencies: `mc.ko`, `videodev.ko`, `v4l2-mem2mem.ko`,
  `videobuf2-{common,v4l2,memops,dma-contig,dma-sg}.ko`

Usage: unpack `venus-modules.tar.gz` somewhere writable and run
`./load-venus.sh /path/to/unpacked`. The script links the stock split
firmware (`/firmware/image/venus.mdt` + `b00..b04`) into
`/lib/firmware/qcom/sdm710/m1852/` and insmods the stack in dependency
order. On the X8 image this is autoloaded by `/etc/local.d/16-x8-venus.start`
from `/home/user/venusmod/`.

Result: `/dev/video0` = decoder (H264/VP8/VP9/HEVC/MPEG2 -> NV12/Q08C),
`/dev/video1` = encoder (NV12 -> H264/VP8/HEVC). Concurrent encode+decode
sessions work (patch 26). MPEG2 decode needs the Q08C (UBWC) single-output
path (patch 24); standard NV12/GStreamer MPEG2 is not usable on this
firmware.
