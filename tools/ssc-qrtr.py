#!/usr/bin/env python3
"""ssc-qrtr - Snapdragon Sensor Core (SNS) 探测/取数工具（mainline/QRTR 版）

协议与 ssc-probe.py 完全一致（libqmi qmi-service-ssc.json + libssc protobuf），
只把传输层从 AF_MSM_IPC 换成 AF_QIPCRTR（mainline 内核）：

  NS 查找 service SSC=0x190 instance=1 → (node, port)；
  QMI 帧 <u8 type><u16 txn><u16 msgid><u16 len> + TLVs 原样作为 QRTR payload。

用法:
  ssc-qrtr.py --suid registry          # 就绪探针：0 uid = hexagonrpcd/文件服务没喂上
  ssc-qrtr.py --list                   # 枚举常见 data_type → UID
  ssc-qrtr.py --accel --rate 10 --run 10
  ssc-qrtr.py --stream gyro --rate 10 --run 5
  ssc-qrtr.py --node 1 --port 1234 --suid registry   # 跳过 NS，直连

注意：未在实机上验证（2026-10-29 设备 900e）。第一次先跑只读的 --suid registry。
"""
import select
import socket
import struct
import sys
import time

AF_QIPCRTR = getattr(socket, "AF_QIPCRTR", 42)
QRTR_PORT_CTRL = 0xFFFFFFFE
QRTR_TYPE_NEW_LOOKUP = 10
QRTR_TYPE_NEW_SERVER = 4

DEST_SVC = 0x190
DEST_INS = 1

CTRL_REQ = 0x00
CTRL_RESP = 0x02
CTRL_IND = 0x04

M_CTRL = 0x20
I_REPORT_SMALL = 0x21
I_REPORT_LARGE = 0x22
T_DATA = 0x01
T_REPORT_TYPE = 0x10

SUID_UID = 0xABABABABABABABAB
M_SUID_REQ = 512
M_SUID_RESP = 768
M_ENABLE_CONT = 513
M_ENABLE_ONCHANGE = 514
M_RESP_ENABLE = 768
M_DISABLE = 10
M_EVENT_PROX = 769
M_EVENT_HALL = 770
M_EVENT_PEDO_CFG = 775
M_EVENT_ORIENT = 776
M_EVENT_PEDO_STEP = 1028
M_GET_ATTR = 1
M_RESP_ATTR = 128
M_EVENT = 1025

DATA_TYPES = ["registry", "accel", "gyro", "mag", "ambient_light",
              "proximity", "hall", "pressure", "ambient_temperature",
              "humidity", "device_orient", "pedometer", "sensor_temperature"]

EAGAIN = 11
EINTR = 4


def log(m):
    print("[ssc-qrtr] " + m, flush=True)


def find_service(svc, ins, timeout=10):
    """QRTR name server lookup: send NEW_LOOKUP, wait for NEW_SERVER."""
    s = socket.socket(AF_QIPCRTR, socket.SOCK_DGRAM)
    s.settimeout(2)
    pkt = struct.pack("<III", QRTR_TYPE_NEW_LOOKUP, svc, ins)
    end = time.time() + timeout
    try:
        while time.time() < end:
            try:
                s.sendto(pkt, (1, QRTR_PORT_CTRL))
            except OSError as e:
                log("NS lookup send failed: %s" % e)
                return None
            deadline = time.time() + 2
            while time.time() < deadline:
                try:
                    d, _a = s.recvfrom(8192)
                except socket.timeout:
                    break
                except OSError:
                    break
                if len(d) >= 20:
                    cmd = struct.unpack_from("<I", d, 0)[0]
                    if cmd == QRTR_TYPE_NEW_SERVER:
                        rsvc, rins, node, port = struct.unpack_from("<IIII", d, 4)
                        if rsvc == svc and port not in (0, 0xFFFFFFFF):
                            return node, port
    finally:
        s.close()
    return None


def tlv(t, v):
    return struct.pack("<BH", t, len(v)) + v


def f_u8(t, x):
    return tlv(t, struct.pack("<B", x))


def parse_tlvs(pl):
    out = []
    i = 0
    while i + 3 <= len(pl):
        t = pl[i]
        ln = struct.unpack_from("<H", pl, i + 1)[0]
        if i + 3 + ln > len(pl):
            break
        out.append((t, pl[i + 3:i + 3 + ln]))
        i += 3 + ln
    return out


def dget(pl, t):
    for k, v in parse_tlvs(pl or b""):
        if k == t:
            return v
    return None


def op_result(pl):
    v = dget(pl, 0x02)
    if v is None:
        return "no-result-tlv"
    r, e = struct.unpack_from("<HH", v, 0)
    return "ok" if r == 0 else "result=%d error=%d" % (r, e)


def pv(n):
    out = b""
    while True:
        b7 = n & 0x7F
        n >>= 7
        if n:
            out += bytes([b7 | 0x80])
        else:
            out += bytes([b7])
            return out


def ptag(f, wt):
    return pv((f << 3) | wt)


def pblob(f, b):
    return ptag(f, 2) + pv(len(b)) + b


def pfix32(f, v):
    return ptag(f, 5) + struct.pack("<I", v)


def pfix64(f, v):
    return ptag(f, 1) + struct.pack("<Q", v)


def pflt(f, v):
    return ptag(f, 5) + struct.pack("<f", v)


def pvar(f, v):
    return ptag(f, 0) + pv(v)


def enc_uid(lo, hi):
    return pfix64(1, lo) + pfix64(2, hi)


def enc_req(uid_lo, uid_hi, msg_id, body, processor=1, suspend=0):
    cfg = pvar(1, processor) + pvar(2, suspend)
    return (pblob(1, enc_uid(uid_lo, uid_hi)) + pfix32(2, msg_id) +
            pblob(3, cfg) + pblob(4, body))


def enc_body_msg(msg):
    return pblob(2, msg)


def enc_suid_req(dt, upd=False):
    return pblob(1, dt.encode()) + pvar(2, 1 if upd else 0)


def enc_enable(rate):
    return pflt(1, rate)


def rv(buf, i):
    n = 0
    sh = 0
    while True:
        b7 = buf[i]
        i += 1
        n |= (b7 & 0x7F) << sh
        if not (b7 & 0x80):
            return n, i
        sh += 7


def fields(buf):
    i = 0
    out = []
    while i < len(buf):
        try:
            key, i = rv(buf, i)
        except IndexError:
            break
        f, wt = key >> 3, key & 7
        if wt == 0:
            v, i = rv(buf, i)
            out.append((f, 0, v))
        elif wt == 1:
            out.append((f, 1, buf[i:i + 8]))
            i += 8
        elif wt == 2:
            ln, i = rv(buf, i)
            out.append((f, 2, buf[i:i + ln]))
            i += ln
        elif wt == 5:
            out.append((f, 5, buf[i:i + 4]))
            i += 4
        else:
            break
    return out


def dec_uid(buf):
    lo = hi = 0
    for f, wt, v in fields(buf):
        if f == 1 and wt == 1:
            lo = struct.unpack("<Q", v)[0]
        elif f == 2 and wt == 1:
            hi = struct.unpack("<Q", v)[0]
    return lo, hi


def dec_client_response(buf):
    uid = (0, 0)
    bodies = []
    for f, wt, v in fields(buf):
        if f == 1 and wt == 2:
            uid = dec_uid(v)
        elif f == 2 and wt == 2:
            mid = ts = 0
            msg = b""
            for g, gwt, gv in fields(v):
                if g == 1 and gwt == 5:
                    mid = struct.unpack("<I", gv)[0]
                elif g == 2 and gwt == 1:
                    ts = struct.unpack("<Q", gv)[0]
                elif g == 3 and gwt == 2:
                    msg = gv
            bodies.append((mid, ts, msg))
    return uid, bodies


def dec_suid_response(buf):
    dt = ""
    uids = []
    for f, wt, v in fields(buf):
        if f == 1 and wt == 2:
            dt = v.decode("utf-8", "replace")
        elif f == 2 and wt == 2:
            uids.append(dec_uid(v))
    return dt, uids


def dec_accel(buf):
    acc = []
    accuracy = 0
    for f, wt, v in fields(buf):
        if f == 1 and wt == 5:
            acc.append(struct.unpack("<f", v)[0])
        elif f == 2 and wt == 0:
            accuracy = v
    return acc, accuracy


def dec_config_response(buf):
    rate = None
    mode = ""
    for f, wt, v in fields(buf):
        if f == 1 and wt == 5:
            rate = struct.unpack("<f", v)[0]
        elif f == 5 and wt == 2:
            mode = v.decode("utf-8", "replace")
    return rate, mode


class Ssc:
    def __init__(self, node=None, port=None):
        self.s = socket.socket(AF_QIPCRTR, socket.SOCK_DGRAM)
        self.s.setblocking(False)
        if node is None or port is None:
            r = find_service(DEST_SVC, DEST_INS)
            if not r:
                raise OSError("SSC 0x%x/%d not found via QRTR nameserver"
                              % (DEST_SVC, DEST_INS))
            node, port = r
        self.dst = (int(node), int(port))
        self.txn = 0x7100
        self.suid = {}
        self.events = []
        self.enable_resp = []
        self.ctrl_results = []
        self.stream_name = "accel"
        self.n_events = 0
        log("SSC target node=%d port=%d" % self.dst)

    def send(self, mid, tlvs=b"", timeout=5):
        self.txn += 1
        msg = struct.pack("<BHHH", CTRL_REQ, self.txn, mid, len(tlvs)) + tlvs
        end = time.time() + timeout
        last = None
        while time.time() < end:
            try:
                n = self.s.sendto(msg, self.dst)
                if n == len(msg):
                    return self.txn
                last = "short %d" % n
            except BlockingIOError:
                last = "EAGAIN"
            except OSError as e:
                last = e
            time.sleep(0.05)
        raise OSError("sendto blocked %ds (last=%s)" % (timeout, last))

    def dispatch(self, mid, pl):
        if mid == I_REPORT_LARGE or mid == I_REPORT_SMALL:
            data = dget(pl, 0x02)
            if data is None:
                return
            if len(data) >= 2:
                n = struct.unpack_from("<H", data, 0)[0]
                data = data[2:2 + n] if 2 + n <= len(data) else data[2:]
            uid, bodies = dec_client_response(data)
            for bmid, ts, msg in bodies:
                if uid[0] == SUID_UID and uid[1] == SUID_UID:
                    if bmid == M_SUID_RESP:
                        dt, uids = dec_suid_response(msg)
                        self.suid[dt] = uids
                else:
                    if bmid == M_EVENT:
                        vals, accuracy = dec_accel(msg)
                        self.n_events += 1
                        if vals:
                            print("%s %s acc=%d  (uid %08x%08x)"
                                  % (self.stream_name,
                                     " ".join("%s=%8.3f" % (ax, v)
                                              for ax, v in zip("xyz", vals)),
                                     accuracy, uid[1], uid[0]), flush=True)
                        else:
                            print("%s event raw=%s (uid %08x%08x)"
                                  % (self.stream_name, msg.hex(), uid[1], uid[0]), flush=True)
                    elif bmid in (M_EVENT_PROX, M_EVENT_HALL, M_EVENT_ORIENT,
                                  M_EVENT_PEDO_CFG, M_EVENT_PEDO_STEP):
                        self.n_events += 1
                        kv = {}
                        for f, wt, v in fields(msg):
                            if wt == 0:
                                kv[f] = v
                        st = kv.get(1)
                        if bmid == M_EVENT_ORIENT and st is not None and st > (1 << 63):
                            st -= (1 << 64)
                        if bmid == M_EVENT_PROX:
                            print("proximity type=%s raw_adc=%s status=%s (uid %08x%08x)"
                                  % (kv.get(1), kv.get(2), kv.get(3), uid[1], uid[0]), flush=True)
                        elif bmid == M_EVENT_HALL:
                            print("hall state=%s (uid %08x%08x)" % (kv.get(1), uid[1], uid[0]), flush=True)
                        elif bmid == M_EVENT_ORIENT:
                            print("device_orient state=%s (uid %08x%08x)" % (st, uid[1], uid[0]), flush=True)
                        elif bmid == M_EVENT_PEDO_CFG:
                            print("pedometer config resp=%s (uid %08x%08x)" % (kv.get(1), uid[1], uid[0]), flush=True)
                        else:
                            print("pedometer steps=%s (uid %08x%08x)" % (kv.get(1), uid[1], uid[0]), flush=True)
                    elif bmid == M_RESP_ENABLE:
                        rate, mode = dec_config_response(msg)
                        self.enable_resp.append((rate, mode))
                        log("enable resp: rate=%s mode=%r" % (rate, mode))
                    elif bmid == M_RESP_ATTR:
                        log("attr resp (%d bytes)" % len(msg))

    def pump(self, timeout, quiet=False):
        end = time.time() + timeout
        while True:
            rem = end - time.time()
            if rem <= 0:
                return False
            r, _, _ = select.select([self.s], [], [], rem)
            if not r:
                return False
            try:
                data, _a = self.s.recvfrom(65536)
            except BlockingIOError:
                continue
            except OSError:
                return False
            if len(data) < 7:
                continue
            ctrl, txn, mid, mlen = struct.unpack_from("<BHHH", data, 0)
            pl = data[7:7 + mlen]
            if ctrl == CTRL_IND:
                self.dispatch(mid, pl)
            elif ctrl == CTRL_RESP:
                if mid == M_CTRL:
                    res = op_result(pl)
                    self.ctrl_results.append(res)
                    if not quiet:
                        log("ctrl resp: %s" % res)
            return True

    def ctrl(self, pb, quiet=False, wait=2.0):
        tlvs = tlv(T_DATA, struct.pack("<H", len(pb)) + pb) + f_u8(T_REPORT_TYPE, 1)
        self.send(M_CTRL, tlvs)
        end = time.time() + wait
        while time.time() < end:
            if not self.pump(0.5, quiet):
                continue
        return True

    def wait_for(self, pred, timeout):
        end = time.time() + timeout
        while time.time() < end:
            if pred():
                return True
            self.pump(min(1.0, end - time.time()))
        return pred()


def main():
    args = sys.argv[1:]
    node = None
    port = None
    if "--node" in args:
        node = int(args[args.index("--node") + 1], 0)
    if "--port" in args:
        port = int(args[args.index("--port") + 1], 0)

    if "--list" in args or "--suid" in args or "--accel" in args or "--stream" in args:
        try:
            s = Ssc(node=node, port=port)
        except OSError as e:
            log("error: %s" % e)
            return 1
        dt_list = DATA_TYPES
        if "--suid" in args:
            dt_list = [args[args.index("--suid") + 1]]
        else:
            dt_list = ["registry"]
        for dt in dt_list:
            s.ctrl(enc_req(SUID_UID, SUID_UID, M_SUID_REQ,
                           enc_body_msg(enc_suid_req(dt))))
            ok = s.wait_for(lambda: dt in s.suid, 5)
            if not ok:
                log("suid %r: 无响应" % dt)
                continue
            uids = s.suid[dt]
            log("suid %r: %d uid" % (dt, len(uids)))
            for lo, hi in uids:
                log("  uid hi=%08x%08x lo=%08x%08x" % (hi >> 32, hi & 0xFFFFFFFF,
                                                       lo >> 32, lo & 0xFFFFFFFF))
        if "--list" in args:
            for dt in DATA_TYPES:
                if dt in s.suid:
                    continue
                s.ctrl(enc_req(SUID_UID, SUID_UID, M_SUID_REQ,
                               enc_body_msg(enc_suid_req(dt))), quiet=True)
                if s.wait_for(lambda: dt in s.suid, 3):
                    uids = s.suid[dt]
                    if uids:
                        log("suid %r: %d uid (%08x%08x)" %
                            (dt, len(uids), uids[0][1], uids[0][0]))
                    else:
                        log("suid %r: 0 uid" % dt)
                else:
                    log("suid %r: -" % dt)
        if "--accel" in args or "--stream" in args:
            name = args[args.index("--stream") + 1] if "--stream" in args else "accel"
            rate = 10.0
            run = 20
            if "--rate" in args:
                rate = float(args[args.index("--rate") + 1])
            if "--run" in args:
                run = float(args[args.index("--run") + 1])
            s.stream_name = name
            s.ctrl(enc_req(SUID_UID, SUID_UID, M_SUID_REQ,
                           enc_body_msg(enc_suid_req(name))), quiet=True)
            if not s.wait_for(lambda: name in s.suid, 5) or not s.suid.get(name):
                log("%s 传感器不可用" % name)
                return 1
            lo, hi = s.suid[name][0]
            log("%s uid %08x%08x, enable @%.1fHz %ss%s"
                % (name, hi, lo, rate, run, " on-change" if "--onchange" in args else ""))
            emid = M_ENABLE_ONCHANGE if "--onchange" in args else M_ENABLE_CONT
            t0 = time.time()
            s.ctrl(enc_req(lo, hi, emid, enc_body_msg(enc_enable(rate))))
            end = time.time() + run
            while time.time() < end:
                s.pump(min(2.0, end - time.time()))
            dt = time.time() - t0
            log("disable（%d events in %.1fs → %.2fHz）"
                % (s.n_events, dt, s.n_events / dt if dt else 0))
            s.ctrl(enc_req(lo, hi, M_DISABLE, enc_body_msg(b"")), quiet=True, wait=1)
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main())
