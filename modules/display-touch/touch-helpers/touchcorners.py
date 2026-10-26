#!/usr/bin/env python3
"""Record every touch point ever seen, report bounding box + corner hit test."""
import struct, sys, time, select, os

SZ = struct.calcsize("llHHi")
SLOT, PX, PY, TID = 0x2f, 0x35, 0x36, 0x39
EV_ABS, EV_SYN = 3, 0

def main(dev, dur):
    fd = os.open(dev, os.O_RDONLY)
    t0 = time.monotonic()
    cur = 0
    live = {}
    all_pts = []
    pend = b""
    print(f"capturing {dur}s - touch each corner then center ...", flush=True)
    while True:
        now = time.monotonic()
        if now - t0 >= dur:
            break
        r, _, _ = select.select([fd], [], [], 0.2)
        if not r:
            continue
        pend += os.read(fd, SZ * 512)
        while len(pend) >= SZ:
            sec, usec, typ, code, val = struct.unpack("llHHi", pend[:SZ])
            pend = pend[SZ:]
            if typ != EV_ABS:
                continue
            if code == SLOT:
                cur = val
            elif code == TID:
                if val == -1:
                    live.pop(cur, None)
                else:
                    live.setdefault(cur, {})["tid"] = val
            elif code == PX:
                live.setdefault(cur, {})["x"] = val
            elif code == PY:
                live.setdefault(cur, {})["y"] = val
                d = live.get(cur)
                if d and "x" in d:
                    all_pts.append((d["x"], d["y"]))
    os.close(fd)
    if not all_pts:
        print("NO POINTS CAPTURED"); return
    xs = [p[0] for p in all_pts]; ys = [p[1] for p in all_pts]
    print(f"\n=== RANGE over {len(all_pts)} samples ===")
    print(f"X: min={min(xs)} max={max(xs)}   (panel 0..1079)")
    print(f"Y: min={min(ys)} max={max(ys)}   (panel 0..2219)")
    print(f"\ncorner reach test (touch exactly at the physical corners):")
    print(f"  top-left     expected ~(0,0)       got {'HIT' if min(xs)<60 and min(ys)<60 else 'miss'}")
    print(f"  top-right    expected ~(1079,0)    got {'HIT' if max(xs)>1019 and min(ys)<60 else 'miss'}")
    print(f"  bottom-left  expected ~(0,2219)    got {'HIT' if min(xs)<60 and max(ys)>2159 else 'miss'}")
    print(f"  bottom-right expected ~(1079,2219) got {'HIT' if max(xs)>1019 and max(ys)>2159 else 'miss'}")

if __name__ == "__main__":
    main(sys.argv[1], float(sys.argv[2]) if len(sys.argv) > 2 else 15)
