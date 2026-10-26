#!/usr/bin/env python3
"""Measure touch-to-report latency using kernel timestamps + jitter analysis."""
import struct, sys, time, select, os

SZ = struct.calcsize("llHHi")
SLOT, PX, PY, TID = 0x2f, 0x35, 0x36, 0x39
EV_ABS, EV_SYN, EV_KEY = 3, 0, 1
SYN_REPORT = 0

def main(dev, dur):
    fd = os.open(dev, os.O_RDONLY)
    t0 = time.monotonic()
    cur = 0
    live = {}
    downs, ups = [], []
    frame_ts = []
    pend = b""
    first_down_mono = None
    print(f"capturing {dur}s ...", flush=True)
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
            ts = sec + usec / 1e6
            if typ == EV_ABS:
                if code == SLOT:
                    cur = val
                elif code == TID:
                    if val == -1:
                        ups.append(ts); live.pop(cur, None)
                    else:
                        downs.append(ts); live.setdefault(cur, {})["tid"] = val
            elif typ == EV_SYN and code == SYN_REPORT:
                frame_ts.append((ts, len(live)))
    os.close(fd)
    print(f"\n=== RESULT ===")
    print(f"touch-down events = {len(downs)}, touch-up = {len(ups)}")
    if len(frame_ts) > 2:
        d = sorted((frame_ts[i+1][0]-frame_ts[i][0])*1000 for i in range(len(frame_ts)-1))
        n = len(d)
        print(f"frame interval ms: p50={d[n//2]:.2f} p95={d[int(n*.95)]:.2f} "
              f"p99={d[int(n*.99)]:.2f}")
        # frames below 20ms = active scanning
        active = [x for x in d if x < 20]
        if active:
            print(f"active-mode frames  = {len(active)}, "
                  f"mean interval = {sum(active)/len(active):.2f} ms "
                  f"({1000/(sum(active)/len(active)):.0f} Hz)")
        # gap until first report after a touch-down
        lat = []
        for ds in downs:
            for ts, n_ in frame_ts:
                if ts >= ds:
                    lat.append((ts-ds)*1000); break
        if lat:
            lat.sort()
            m = len(lat)
            print(f"down->first-report ms: p50={lat[m//2]:.2f} "
                  f"p95={lat[int(m*.95)]:.2f} max={lat[-1]:.2f}")

if __name__ == "__main__":
    main(sys.argv[1], float(sys.argv[2]) if len(sys.argv) > 2 else 10)
