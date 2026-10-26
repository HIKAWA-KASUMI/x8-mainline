#!/bin/sh
# Apply the kernel patch series to a clean sdm670-mainline tree.
# Usage: ./apply-patches.sh /path/to/linux [base-tag]
set -e

TREE="${1:?usage: $0 /path/to/linux [base-tag]}"
BASE="${2:-sdm670-v7.1.3}"
HERE="$(cd "$(dirname "$0")" && pwd)"

if [ ! -d "$TREE/.git" ]; then
	echo "error: $TREE is not a git tree" >&2
	exit 1
fi

cd "$TREE"

if [ -n "$(git status --porcelain)" ]; then
	echo "error: $TREE has uncommitted changes" >&2
	exit 1
fi

echo "==> checking out $BASE"
git fetch --tags --quiet 2>/dev/null || true
git checkout -q "$BASE"
git checkout -q -B x8

echo "==> applying patches from $HERE/../kernel/patches"
n=0
for p in "$HERE"/../kernel/patches/*.patch; do
	git apply --verbose "$p" 2>/dev/null || patch -p1 -s < "$p"
	n=$((n + 1))
done
echo "==> applied $n patches"

echo "==> installing config"
cp "$HERE"/../kernel/config/x8-full.config .config
make ARCH=arm64 LLVM=1 olddefconfig

echo "==> key config check"
missing=$(grep -cE '^CONFIG_(QCOM_Q6V5_MSS|RPMSG_QCOM_GLINK_SMEM|QRTR|QRTR_SMD|QCOM_SYSMON|QCOM_COMMON|RESET_QCOM_PDC|RESET_QCOM_AOSS|CFG80211|MAC80211|RFKILL|ATH10K|ATH10K_SNOC)=y$' .config)
echo "    $missing/13 required options are =y (expect 13)"
[ "$missing" -eq 13 ] || echo "    WARNING: some options regressed, WiFi will not work"
