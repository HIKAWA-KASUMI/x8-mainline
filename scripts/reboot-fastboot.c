/*
 * reboot-fastboot.c -- reboot an SDM670/SDM710 Meizu X8 mainline system into
 * the LK fastboot UI, without the volume-down + power button combo.
 *
 * Why this exists:
 *   - busybox `reboot` has no restart-mode argument, and
 *   - the generic qcom_scm reset path cannot tell "bootloader" from a normal
 *     reboot. The board DTS adds reboot-pshold@c264000 (qcom,pshold) and
 *     kernel patch 13 (drivers/power/reset/msm-poweroff.c) writes 0x77665500
 *     to the IMEM restart-reason word, mirroring stock msm_restart_prepare();
 *     the LK then enters fastboot.
 *
 * Build (on the device, gcc + musl-dev):
 *   gcc -O2 -o reboot-fastboot reboot-fastboot.c
 * Install:
 *   sudo install -m 755 reboot-fastboot /usr/local/bin/
 * Use:
 *   sudo reboot-fastboot
 * Then on the PC:
 *   python3 scripts/fbflash.py boot <boot.img>
 *
 * The syscall does not return on success.
 */
#define _GNU_SOURCE
#include <errno.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <sys/syscall.h>
#include <linux/reboot.h>

int main(void)
{
	if (syscall(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2,
		    LINUX_REBOOT_CMD_RESTART2, "bootloader") < 0) {
		fprintf(stderr, "reboot fastboot: %s\n", strerror(errno));
		return 1;
	}
	return 0;
}
