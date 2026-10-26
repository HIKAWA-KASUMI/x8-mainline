#!/bin/sh
# Meizu X8 (m1852): switch the bootloader splash framebuffer from fbdev
# simplefb to DRM simpledrm, without ever loading msm or arm_smmu.
#
# Why this route exists: the msm display stack (MDSS/DPU/DSI) probes
# successfully but hard-resets the SoC ~1s later with no oops. Until that
# is understood, simpledrm over the LK splash region is the only way to
# get DRM/KMS (and therefore weston) on this device.
#
# Usage: unpack simplefb-modules.tar.gz somewhere writable, then
#   ./load-simpledrm.sh /path/to/unpacked/dir
#
# Preconditions, all enforced by the DTB (see kernel/patches/01):
#   - /memory must not cover 0x9c000000..0x9e400000 (else ioremap fails -12)
#   - a no-map fb_mem reservation at 0x9c000000/0x2400000 must exist
#   - simpledrm's platform driver name must differ from fbdev's simplefb
#     (patch 19; otherwise registration aborts)
set -e

D="${1:?usage: $0 <dir with the unpacked modules>}"

# Load order matters: every dependency must be in before its consumer.
for m in cec drm_panel_orientation_quirks drm drm_kms_helper drm_exec \
         drm_gpuvm gpu-sched drm_display_helper drm_dp_aux_bus \
         drm_client_lib drm_shmem_helper drm_sysfb_helper; do
	insmod "$D/$m.ko" || {
		echo "failed to load $m.ko" >&2
		exit 1
	}
done

# simplefb and simpledrm bind the same platform device. Release it from
# the fbdev driver first, then let simpledrm claim it.
echo 9c000000.framebuffer > /sys/bus/platform/drivers/simple-framebuffer/unbind
insmod "$D/simpledrm.ko" || {
	echo "failed to load simpledrm.ko" >&2
	exit 1
}

ls /sys/class/drm/

# Touch: the panel and touch controller share the i2c-gpio bus defined in
# the DTS (SCL=GPIO7, SDA=GPIO6, chip answers at 7-bit 0x01).
if [ -f "$D/novatek-nvt-ts.ko" ]; then
	insmod "$D/novatek-nvt-ts.ko" || \
		echo "novatek-nvt-ts: load failed (check DTS reset polarity and SCL/SDA)" >&2
fi
