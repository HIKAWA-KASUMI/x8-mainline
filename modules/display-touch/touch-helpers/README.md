# Touch test helpers (NT36672A / novatek-nvt-ts)

Pure-stdlib Python 3 scripts (`struct`, `select`, `os`, `mmap` only).
Run them **on the target device** with root, since `/dev/input/eventN`
is mode 0660 group `input`.

## THE ONE THING THAT WILL BITE YOU

The novatek driver wakes the chip in its `input_dev->open()` callback
(`nvt_ts_start`: enable regulators, release reset).  If you open the
event node with `O_NONBLOCK`, or use `select()` before the first read on
a socket-style fd, you may still get events — but if you ever see
"zero events" while the IRQ counter stays at 0, the cause is almost
always that `open()` never ran.

Always use a **blocking** `os.open(dev, os.O_RDONLY)`.  Verify with:

    grep "msmgpio 125" /proc/interrupts   # must increment while you touch

## Scripts

| script | purpose |
|---|---|
| `touchtest.py <event> <sec>` | slot / tracking-ID / max contacts / frame-interval percentiles |
| `touchcorners.py <event> <sec>` | bounding box of all points, four-corner reachability |
| `touchlat.py <event> <sec>` | scan period, down->first-report latency, active-mode rate |

## Baseline (measured 2026-10-27, kernel 7.1.3-sdm670)

- Chip reports `MAX_TOUCH = 10`; 5 fingers verified, all on distinct slots
- Scan period p50 **8.34-8.39 ms**, p99 **8.59-8.65 ms** (jitter ~0.3 ms)
- Active-mode rate **118 Hz**
- `ABS_MT_TRACKING_ID` -> first `SYN_REPORT` = **0.00 ms** (no driver latency)
- `ABS_MT_PRESSURE` is NOT reported by this driver

## Find the event node

    for e in /sys/class/input/event*/; do
        echo "$(basename $e) -> $(cat $e/device/name)"
    done

The index is **not stable across boots** (it depends on BT HID devices,
gpio-keys, etc. being present).  Always resolve by name.
