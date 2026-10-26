#!/bin/sh
exec >>/var/log/rmtfs-start.log 2>&1
echo "[start] up=$(cut -d' ' -f1 /proc/uptime) args=$*"

mountpoint -q /firmware || {
	mkdir -p /firmware
	mnt=""
	for p in $(blkid -t LABEL=modem -o device 2>/dev/null) /dev/mmcblk1p21 /dev/mmcblk0p21; do
		[ -b "$p" ] || continue
		mount -o ro "$p" /firmware 2>/dev/null && { mnt="$p"; break; }
	done
	echo "[start] firmware mounted from ${mnt:-none}"
}

i=0
while [ $i -lt 60 ]; do
	grep -q QIPCRTR /proc/net/protocols 2>/dev/null && break
	sleep 1; i=$((i+1))
done
grep -q QIPCRTR /proc/net/protocols 2>/dev/null || { echo "[fatal] qrtr not loaded"; exit 1; }

echo "[start] exec rmtfs"
exec /usr/sbin/rmtfs -o /var/lib/rmtfs
