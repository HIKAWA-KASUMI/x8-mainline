#!/usr/bin/env python3
"""Capture /dev/input/eventN raw events; report multitouch + timing."""
import struct, sys, time, select, os

EV_SYN, EV_KEY, EV_ABS = 0, 1, 3
SYN_REPORT = 0
ABS_MT_SLOT = 0x2f
ABS_MT_POSITION_X = 0x35
ABS_MT_POSITION_Y = 0x36
ABS_MT_TRACKING_ID = 0x39
ABS_MT_TOUCH_MAJOR = 0x30
ABS_MT_PRESSURE = 0x3a

FMT = "llHHi"
SZ = struct.calcsize(FMT)

def main(dev, dur):
    # BLOCKING open: guarantees the driver's ->open() (nvt_ts_start) runs
    fd = os.open(dev, os.O_RDONLY)
    t0 = time.monotonic()
    slots, cur_slot = {}, 0
    frames, max_slots, seen_slots, tids = 0, 0, set(), set()
    syn_times, first_evt = [], None
    total_evts = 0
    pending = b""
    print(f"capturing {dev} for {dur}s (BLOCKING fd) ...", flush=True)
    while True:
        now = time.monotonic()
        if now - t0 >= dur:
            break
        r, _, _ = select.select([fd], [], [], min(0.25, max(0.01, dur - (now - t0))))
        if not r:
            continue
        data = os.read(fd, SZ * 512)
        if not data:
            continue
        pending += data
        while len(pending) >= SZ:
            sec, usec, typ, code, val = struct.unpack(FMT, pending[:SZ])
            pending = pending[SZ:]
            total_evts += 1
            if first_evt is None:
                first_evt = time.monotonic()
            if typ == EV_ABS:
                if code == ABS_MT_SLOT:
                    cur_slot = val; seen_slots.add(val)
                elif code == ABS_MT_TRACKING_ID:
                    if val == -1:
                        slots.pop(cur_slot, None)
                    else:
                        slots.setdefault(cur_slot, {})["tid"] = val
                        tids.add(val)
                elif code == ABS_MT_POSITION_X:
                    slots.setdefault(cur_slot, {})["x"] = val
                elif code == ABS_MT_POSITION_Y:
                    slots.setdefault(cur_slot, {})["y"] = val
            elif typ == EV_SYN and code == SYN_REPORT:
                frames += 1
                syn_times.append(sec + usec / 1e6)
                max_slots = max(max_slots, len(slots))
    os.close(fd)

    print("\n=== RESULT ===")
    print(f"total raw events       = {total_evts}")
    print(f"frames (SYN_REPORT)    = {frames}")
    print(f"distinct slots         = {sorted(seen_slots)}")
    print(f"distinct tracking IDs  = {len(tids)}")
    print(f"max simultaneous touch = {max_slots}")
    if len(syn_times) > 2:
        d = sorted((syn_times[i+1]-syn_times[i])*1000 for i in range(len(syn_times)-1))
        n = len(d)
        print(f"frame interval ms      : min={d[0]:.2f} p50={d[n//2]:.2f} "
              f"p95={d[int(n*0.95)]:.2f} p99={d[int(n*0.99)]:.2f} max={d[-1]:.2f}")
        span = syn_times[-1] - syn_times[0]
        if span > 0:
            print(f"effective report rate  = {frames/span:.1f} Hz")

if __name__ == "__main__":
    main(sys.argv[1], float(sys.argv[2]) if len(sys.argv) > 2 else 15)
