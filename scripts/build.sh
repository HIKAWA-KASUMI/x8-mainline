#!/bin/sh
# Build Image.gz + dtb + boot.img for Meizu X8.
# Usage: ./build.sh /path/to/linux [output-dir]
set -e

TREE="${1:?usage: $0 /path/to/linux [outdir]}"
OUT="${2:-$PWD/out}"
HERE="$(cd "$(dirname "$0")" && pwd)"
JOBS="$(nproc)"

mkdir -p "$OUT"

echo "==> building kernel"
make -C "$TREE" ARCH=arm64 LLVM=1 HOSTCC=gcc -j"$JOBS" Image
make -C "$TREE" ARCH=arm64 LLVM=1 HOSTCC=gcc qcom/sdm710-meizu-x8.dtb
gzip -kf -1 "$TREE/arch/arm64/boot/Image"

CMDLINE="console=tty0 clk_ignore_unused pd_ignore_unused panic=0 \
msm_rtb.filter=0x237 lpm_levels.sleep_disabled=1 swiotlb=1 cpuidle.off=1 \
arm_smmu.disable_bypass=0 \
pmos_root_uuid=9ad433f1-d3e8-40b0-9825-d8033ae9ff21 \
earlycon=ramcon,0x17df00000,64K console=ramcon0"

echo "==> packaging boot.img"
sh "$HERE/build-boot-fast.sh" \
	--img "$TREE/arch/arm64/boot/Image.gz" \
	--dts "$TREE/arch/arm64/boot/dts/qcom/sdm710-meizu-x8.dts" \
	--initrd "$HERE/../initrd/initrd-wifi3.img" \
	--cmdline "$CMDLINE" \
	--out "$OUT/boot.img"

echo "==> done: $OUT/boot.img"
sha256sum "$OUT/boot.img"
