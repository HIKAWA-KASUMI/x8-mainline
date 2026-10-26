#!/bin/bash
# build-boot-fast.sh -- fast-path assembly of a mainline boot.img for Meizu X8,
# skipping the apk entirely: takes a raw Image.gz straight out of an objtree.
# PC-side only: never touches the device, never runs fastboot.
#
# Same section layout as build-mainline-boot.sh (raw headerless DT tail, msm-id
# 0x168 exact + stock SDM710 dtb fallback via tools/mk-qcdt.py) but the kernel
# input is --img instead of an apk, and the DTB is compiled on the fly from the
# WORKING-TREE dts (cpp+dtc, same recipe as --dtb-from-tree).
#
# D11 header note: hand-assembled D10 (boot.mainline-001D10) had two bugs that
# this script fixes and self-checks:
#   1) its cmdline landed at offset 0x3c (4B short): "cons" was eaten by the
#      name[16] field and the kernel saw "ole=ttyMSM0,...". Correct v0 layout
#      puts cmdline[512] at offset 64 (magic8+8I32+2I8+name16).
#   2) its kernel section carried NO dtb tail at all (no d00dfeed anywhere),
#      so LK had nothing to select. Fast path = Image.gz + 64KB zero pad +
#      raw dt tail (zero pad keeps the gzip end off the dtb start; LK's
#      headerless scan only looks for d00dfeed, padding is inert).
#
# Usage:
#   scripts/build-boot-fast.sh --img /tmp/kobj-r11/arch/arm64/boot/Image.gz \
#       --out artifacts/boot.mainline-001D11 [--cmdline "..."] \
#       [--initrd PATH] [--dts PATH]
#   D14 (objtree gone): scripts/build-boot-fast.sh \
#       --kern-bin artifacts/d13-extract/kern.bin --initrd artifacts/initrd-d14.img \
#       --ref-bootimg artifacts/boot.mainline-001D13 --cmdline "$(cat ...)" \
#       --out artifacts/boot.mainline-001D14
#   --kern-bin: use a ready kernel section (gz+pad+dt tail) extracted from a
#     previous boot.img verbatim; skips dtc/tail rebuild. --ref-bootimg then
#     self-checks kernel-section and cmdline byte equality against it.
# Defaults: initrd=artifacts/initrd-wdt.img,
#   dts=sources/sdm670-mainline-linux/arch/arm64/boot/dts/qcom/sdm710-meizu-x8.dts,
#   cmdline = D9's 214B string with the earlycon size token re-clamped to 64K
#   (ramcon ring default/clamp is SZ_64K now; fixmap btmap slots are finite).

set -euo pipefail

ROOT=/home/kasumi/meizu-x8-linux
TOOLS=$ROOT/tools
ART=$ROOT/artifacts
KERNEL_TREE=$ROOT/sources/sdm670-mainline-linux
STOCK_VMLINUZ=$ART/bootimg/vmlinuz.stock-kernel
STOCK_SDM710_DTB=/tmp/opencode/x8-dtb/dtb6.dtb

IMG=""; OUT=""; INITRD=$ART/initrd-wdt.img
KERN_BIN=""; REF=""
DTS=$KERNEL_TREE/arch/arm64/boot/dts/qcom/sdm710-meizu-x8.dts
CMDLINE='console=ttyMSM0,115200n8 msm_rtb.filter=0x237 ehci-hcd.park=3 lpm_levels.sleep_disabled=1 swiotlb=1 loop.max_part=7 earlycon=ramcon,0x17df00000,64K console=ramcon0 pmos_root_uuid=9ad433f1-d3e8-40b0-9825-d8033ae9ff21'

while [ $# -gt 0 ]; do
  case "$1" in
    --img) IMG=$2; shift 2;;
    --out) OUT=$2; shift 2;;
    --initrd) INITRD=$2; shift 2;;
    --dts) DTS=$2; shift 2;;
    --cmdline) CMDLINE=$2; shift 2;;
    --kern-bin) KERN_BIN=$2; shift 2;;
    --ref-bootimg) REF=$2; shift 2;;
    *) echo "unknown arg: $1" >&2; exit 2;;
  esac
done
[ -n "$OUT" ] || { echo "FATAL: --out required" >&2; exit 1; }
[ -f "$INITRD" ] || { echo "FATAL: initrd not found ($INITRD)" >&2; exit 1; }
if [ -n "$KERN_BIN" ]; then
  # D14 path: feed a ready-made kernel section (gz + pad + dt tail) straight
  # out of a previous boot.img; no Image.gz, no dtc, no tail rebuild ->
  # kernel bytes stay bit-identical to the reference image by construction.
  [ -f "$KERN_BIN" ] || { echo "FATAL: --kern-bin not found ($KERN_BIN)" >&2; exit 1; }
  [ -z "$IMG" ] || { echo "FATAL: --img and --kern-bin are exclusive" >&2; exit 2; }
else
  [ -n "$IMG" ] && [ -f "$IMG" ] || { echo "FATAL: --img missing ($IMG)" >&2; exit 1; }
  [ -f "$DTS" ] || { echo "FATAL: dts not found ($DTS)" >&2; exit 1; }
fi
[ -z "$REF" ] || { [ -f "$REF" ] || { echo "FATAL: --ref-bootimg not found ($REF)" >&2; exit 1; }; }

WORK=$(mktemp -d /tmp/boot-fast.XXXXXX)
trap 'rm -rf "$WORK"' EXIT

# --------------------------------------------------- stock SDM710 fallback dtb
if [ -z "$KERN_BIN" ] && [ ! -f "$STOCK_SDM710_DTB" ]; then
  mkdir -p /tmp/opencode/x8-dtb
  python3 - "$STOCK_VMLINUZ" "$STOCK_SDM710_DTB" <<'PYEOF'
import sys, zlib, struct
data = open(sys.argv[1],'rb').read()
d = zlib.decompressobj(31); d.decompress(data)
rest = d.unused_data; off = 0
last = None
while off + 8 <= len(rest) and rest[off:off+4] == b'\xd0\x0d\xfe\xed':
    sz, = struct.unpack('>I', rest[off+4:off+8])
    last = rest[off:off+sz]; off += sz
open(sys.argv[2],'wb').write(last)
PYEOF
fi

if [ -n "$KERN_BIN" ]; then
  echo "kernel: reusing byte-identical section $KERN_BIN"
  cp "$KERN_BIN" "$WORK/kern.bin"
  python3 - "$WORK/kern.bin" <<'PYEOF'
import sys, zlib
k = open(sys.argv[1],'rb').read()
assert k[:2] == b'\x1f\x8b', f"kernel section does not start with gzip: {k[:4].hex()}"
d = zlib.decompressobj(31); d.decompress(k)
assert d.unused_data, "kernel section carries no dt tail (no bytes after gzip)"
print(f"kernel section: gz={len(k)-len(d.unused_data)} + tail={len(d.unused_data)} B")
PYEOF
else
# ------------------------------------------- compile the working-tree dts
echo "dtb: cpp+dtc $DTS"
cpp -nostdinc -I "$KERNEL_TREE/include" -I "$KERNEL_TREE/arch" \
    -I "$KERNEL_TREE/arch/arm64/boot/dts" -undef -x assembler-with-cpp \
    "$DTS" "$WORK/tree.dts.i"
# -Wno set = the kernel's own DTC_FLAGS (scripts/Makefile.dtbs quiet mode)
# plus -Wno-interrupt_provider/-Wno-reg_format/-Wno-avoid_default_addr_size
# for the pre-existing smp2p/pinctrl/slim-wcd9341-gpio noise in the inherited
# tree: goal = zero errors, zero warnings on this fast path.
# No -@: the dts carries a hand-written /__symbols__ (all 130 stock-dtbo fixup
# names -> /dtbo-dummy, see research/DTBO_ANALYSIS.md); -@ would duplicate the
# 10 labels shared with the generated set and trip the warnings-are-fatal check.
dtc -I dts -O dtb -o "$WORK/mainline.dtb" \
    -Wno-unit_address_vs_reg -Wno-avoid_unnecessary_addr_size -Wno-alias_paths \
    -Wno-simple_bus_reg -Wno-unique_unit_address -Wno-interrupt_provider \
    -Wno-reg_format -Wno-avoid_default_addr_size \
    "$WORK/tree.dts.i" 2>"$WORK/dtc.log" || {
  cat "$WORK/dtc.log" >&2; exit 1; }
grep -v '^$' "$WORK/dtc.log" >&2 && { echo "FATAL: dtc emitted warnings" >&2; exit 1; }
echo "dtb: $WORK/mainline.dtb ($(stat -c%s "$WORK/mainline.dtb") B)"

# raw dt tail: entry1 = mainline dtb msm-id 0x168/variant 0 (exact), then
# stock SDM710 dtb as same-id second entry (fallback), identical to
# build-mainline-boot.sh --strategy exact --format raw
python3 "$TOOLS/mk-qcdt.py" build -o "$WORK/dt.tail" --format raw \
    --entry "$WORK/mainline.dtb:0x168:0" --stock-fallback "$STOCK_SDM710_DTB"

# kernel section = Image.gz + dt tail, NO padding between them.
# LK's headerless dtb scan only accepts a d00dfeed that starts immediately
# after the gzip stream ends; a zero pad in between makes the scan fail and
# the device falls back to fastboot (verified: the known-good backup image,
# boot.ml-smmufix2.img, has pad=0; every new build with the old 64K pad
# failed to boot, with or without arm-smmu changes).
python3 - "$IMG" "$WORK/dt.tail" "$WORK/kern.bin" <<'PYEOF'
import sys, zlib
img, tail, out = sys.argv[1:4]
data = open(img,'rb').read()
assert data[:2] == b'\x1f\x8b', f"unexpected kernel magic {data[:4].hex()} (EFI zboot? cannot boot on LK)"
d = zlib.decompressobj(31); d.decompress(data)
assert not d.unused_data, f"Image.gz carries {len(d.unused_data)} B appended blob; strip it first"
tail_bytes = open(tail,'rb').read()
kern = data + tail_bytes
open(out,'wb').write(kern)
print(f"kernel section: gz={len(data)} + pad=0 + tail={len(tail_bytes)} = {len(kern)} B")
PYEOF
fi

# ------------------------------------------------------------------ boot.img
mkdir -p "$(dirname "$OUT")"
python3 - "$WORK/kern.bin" "$INITRD" "$CMDLINE" "$OUT" <<'PYEOF'
import struct, sys
kern, initrd, cmdline, out = sys.argv[1:5]
k = open(kern,'rb').read(); r = open(initrd,'rb').read()
ps = 0x1000
def pad(b): return b + b'\x00' * ((-len(b)) % ps)
hdr  = b'ANDROID!'
hdr += struct.pack('<8I', len(k), 0x8000, len(r), 0x1000000, 0, 0, 0x100, ps)
hdr += struct.pack('<2I', 0, 0)                      # header_ver, os_version
hdr += b'\x00' * 16                                  # name
cb = cmdline.encode(); assert len(cb) <= 511, f"cmdline {len(cb)} B > 511"
hdr += cb + b'\x00' * (512 - len(cb))
hdr += b'\x00' * (ps - len(hdr))                     # rest of header page
assert len(hdr) == ps
img = hdr + pad(k) + pad(r)
open(out,'wb').write(img)
print(f"boot.img -> {out}: kernel+tail={len(k)} initrd={len(r)} total={len(img)}")
PYEOF

# ------------------------------------------------------------------- selftest
python3 - "$OUT" <<'PYEOF'
import re, struct, sys
d = open(sys.argv[1],'rb').read()
errs = []
def ck(cond, msg):
    print(("  OK  " if cond else "  FAIL") + " " + msg)
    if not cond: errs.append(msg)

ck(d[:8] == b'ANDROID!', f"magic ANDROID! (got {d[:8]!r})")
ksz, kaddr, rsz, raddr, ssz, saddr, tags, ps = struct.unpack('<8I', d[8:40])
ck(ps == 4096, f"pagesize={ps}")
ck(kaddr == 0x8000 and raddr == 0x1000000 and tags == 0x100,
   f"addrs k={kaddr:#x} r={raddr:#x} tags={tags:#x}")
koff = ps
r0 = koff + ((ksz + ps - 1)//ps)*ps
ck(len(d) == r0 + ((rsz + ps - 1)//ps)*ps,
   f"sections laid out to EOF: kern@{koff:#x} ksz={ksz} rd@{r0:#x} rsz={rsz} total={len(d)}")
ck(d[r0:r0+2] == b'\x1f\x8b', "initrd starts with gzip magic")
hdr_rest = d[48:64]
cb = d[64:576].split(b'\x00')[0]
ck(hdr_rest == b'\x00'*16, f"name[16] zero (no cmdline off-by-4 like D10)")
ck(cb.startswith(b'console='), f"cmdline@64 starts clean: {cb[:30].decode()}")
ck(b'earlycon=ramcon,0x17df00000,64K' in cb, "earlycon 64K token present")
ck(len(cb) <= 511, f"cmdline len {len(cb)} <= 511")

# tail dtb reverse read via tools/mk-qcdt.py's battle-tested FDT parser:
# first d00dfeed must be the mainline dtb with msm-id 360 (0x168), the second
# the stock SDM710 fallback (also 360/0).
import importlib.util
spec = importlib.util.spec_from_file_location("mkqcdt", "/home/kasumi/meizu-x8-linux/tools/mk-qcdt.py")
mkq = importlib.util.module_from_spec(spec); spec.loader.exec_module(mkq)

mags = [mm.start() for mm in re.finditer(re.escape(b'\xd0\x0d\xfe\xed'), d[koff:koff+ksz])]
ck(len(mags) >= 2, f"{len(mags)} dtb(s) inside kernel section (mainline + stock fallback)")
dtbs = list(mkq.iter_dtbs(d[koff+mags[0]:koff+ksz])) if mags else []
ck(len(dtbs) == 2, f"iter_dtbs walks exactly 2 entries: {[mkq.fdt_model(b) for _, b in dtbs]}")
if len(dtbs) >= 1:
    mid, var = mkq.fdt_msmid(dtbs[0][1]) or (None, None)
    ck(mid == 360 and var == 0, f"dtb0 (mainline) qcom,msm-id = {mid}/{var} (need 360/0x168 exact)")
if len(dtbs) >= 2:
    mid1, var1 = mkq.fdt_msmid(dtbs[1][1]) or (None, None)
    ck(mid1 == 360 and var1 == 0, f"dtb1 (stock fallback) qcom,msm-id = {mid1}/{var1}")

# gzip integrity of the kernel stream
import zlib
z = zlib.decompressobj(31); z.decompress(d[koff:koff+ksz])
gzend = ksz - len(z.unused_data)
ck(d[koff+gzend:koff+gzend+4] == b'\xd0\x0d\xfe\xed',
   f"dtb tail starts immediately after gzip end (+{gzend}, no pad)")
sys.exit(1 if errs else 0)
PYEOF

# ---------------------------------------------------- reference-image equality
if [ -n "$REF" ]; then
  python3 - "$OUT" "$REF" <<'PYEOF'
import struct, sys
out, ref = sys.argv[1], sys.argv[2]
d = open(out,'rb').read(); r = open(ref,'rb').read()
errs = []
def ck(cond, msg):
    print(("  OK  " if cond else "  FAIL") + " " + msg)
    if not cond: errs.append(msg)
def ksec(b):
    ksz = struct.unpack('<I', b[8:12])[0]
    return b[4096:4096+ksz]
def cstr(b):
    return b[64:576].split(b'\x00')[0]
import zlib
rk = ksec(r)
z = zlib.decompressobj(31); z.decompress(rk)
rgzend = len(rk) - len(z.unused_data)
if ksec(d) == rk:
    ck(True, f"kernel section byte-identical to ref ({len(ksec(d))} B)")
else:
    ck(ksec(d)[:rgzend] == rk[:rgzend],
       f"kernel gzip byte-identical to ref (+{rgzend} B; only DT tail replaced)")
ck(cstr(d) == cstr(r), f"cmdline byte-identical to ref ({len(cstr(d))} B)")
sys.exit(1 if errs else 0)
PYEOF
fi


sha256sum "$OUT" | tee -a "$ART/SHA256SUMS.artifacts"
echo "OK out=$OUT"
