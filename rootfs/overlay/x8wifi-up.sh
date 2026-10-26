#!/bin/sh
# Meizu X8 WCN3990 WiFi bringup. Idempotent; safe to run at boot or by hand.
LOG=/var/log/x8wifi.log
exec >>"$LOG" 2>&1
echo "=== x8wifi-up $(cut -d' ' -f1 /proc/uptime)s ==="

KM=/lib/modules/$(uname -r)/kernel

# 1) Firmware partition: /lib/firmware/qcom/sdm710/m1852/* are symlinks into it.
mountpoint -q /firmware || {
	mkdir -p /firmware
	for p in $(blkid -t LABEL=modem -o device 2>/dev/null) /dev/mmcblk1p21 /dev/mmcblk0p21; do
		[ -b "$p" ] || continue
		mount -o ro "$p" /firmware 2>/dev/null && break
	done
}
if [ ! -d /firmware/image ]; then
	echo "[fatal] /firmware/image missing; cannot load WCN3990 firmware"
	exit 1
fi
echo "firmware: $(ls -1 /firmware/image 2>/dev/null | wc -l) blobs"

# Some images lack modem.mbn while the driver asks for it (split blob set).
FW=/lib/firmware/qcom/sdm710/m1852
if [ -d "$FW" ] && [ ! -e "$FW/modem.mbn" ] && [ -e "$FW/modem.mdt" ]; then
	ln -sfn modem.mdt "$FW/modem.mbn" 2>/dev/null
	echo "linked modem.mbn -> modem.mdt"
fi

# 2) rmtfs must be alive before MSS start (MSS fatals after ~40s without it).
grep -q QIPCRTR /proc/net/protocols 2>/dev/null || {
	i=0
	while [ $i -lt 30 ]; do
		grep -q QIPCRTR /proc/net/protocols 2>/dev/null && break
		sleep 1; i=$((i+1))
	done
}
if ! pgrep -f '/usr/sbin/rmtfs' >/dev/null 2>&1; then
	echo "starting rmtfs"
	/usr/sbin/rmtfs -o /var/lib/rmtfs &
	sleep 2
fi

# 3) MSS chain: built in on staged2+, modules on staged1.
if [ ! -e /sys/class/remoteproc/remoteproc0/state ]; then
	for m in mdt_loader qcom_pil_info qcom_q6v5 qcom_q6v5_mss; do
		f=$(find "$KM" -name "$m.ko" 2>/dev/null | head -1)
		[ -n "$f" ] && insmod "$f" 2>/dev/null
	done
	i=0
	while [ ! -e /sys/class/remoteproc/remoteproc0/state ] && [ $i -lt 30 ]; do
		sleep 1; i=$((i+1))
	done
fi

st=$(cat /sys/class/remoteproc/remoteproc0/state 2>/dev/null)
echo "remoteproc0 state=$st"
case "$st" in
	running) ;;
	offline)
		echo start > /sys/class/remoteproc/remoteproc0/state
		i=0
		while [ $i -lt 30 ]; do
			[ "$(cat /sys/class/remoteproc/remoteproc0/state 2>/dev/null)" = running ] && break
			sleep 1; i=$((i+1))
		done
		echo "remoteproc0 -> $(cat /sys/class/remoteproc/remoteproc0/state 2>/dev/null)"
		;;
	*) echo "remoteproc0 missing (driver not probed)" ;;
esac

# 4) ath10k: built in and deferred on PDR, or a module that needs loading now.
if [ ! -e /sys/class/net/wlan0 ]; then
	f=$(find "$KM/drivers/net/wireless/ath/ath10k" -name 'ath10k_snoc.ko' 2>/dev/null | head -1)
	[ -n "$f" ] && insmod "$f" 2>/dev/null
	i=0
	while [ $i -lt 60 ]; do
		[ -e /sys/class/net/wlan0 ] && break
		sleep 1; i=$((i+1))
	done
fi

echo "wlan0: $([ -e /sys/class/net/wlan0 ] && echo present || echo MISSING)"
echo "=== done ==="
