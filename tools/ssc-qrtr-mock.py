#!/usr/bin/env python3
"""ssc-qrtr-mock — host-side QRTR loopback mock for ssc-qrtr.py.

Binds (1, 0x4321) on the LOCAL qrtr node, answers Control (0x20) with an ok
response and pushes a fake SUID("registry") indication. Used to verify the
transport/framing/parsing without a phone:

  python3 ssc-qrtr-mock.py &
  python3 ssc-qrtr.py --node 1 --port 0x4321 --suid registry
  -> [ssc-qrtr] suid 'registry': 1 uid ...
"""
import socket, struct, sys, time

AF = socket.AF_QIPCRTR
SUID_UID = 0xABABABABABABABAB
PORT = 0x4321

def pv(n):
    out=b""
    while True:
        b=n&0x7f; n>>=7
        out+=bytes([b|0x80]) if n else bytes([b])
        if not n: return out
def ptag(f,wt): return pv((f<<3)|wt)
def pblob(f,b): return ptag(f,2)+pv(len(b))+b
def pfix32(f,v): return ptag(f,5)+struct.pack("<I",v)
def pfix64(f,v): return ptag(f,1)+struct.pack("<Q",v)
def enc_uid(lo,hi): return pfix64(1,lo)+pfix64(2,hi)

lo,hi = 0x1122334455667788, 0x99AABBCCDDEEFF00
body = pblob(1,b"registry") + pblob(2, enc_uid(lo,hi))
entry = pfix32(1,768) + pfix64(2,int(time.time()*1e6)) + pblob(3, body)
client_resp = pblob(1, enc_uid(SUID_UID,SUID_UID)) + pblob(2, entry)

s = socket.socket(AF, socket.SOCK_DGRAM)
s.bind((1, PORT))
print("mock SSC listening on (1,0x%x)" % PORT, flush=True)
while True:
    data, addr = s.recvfrom(8192)
    if len(data) < 7: continue
    typ, txn, mid, ml = struct.unpack_from("<BHHH", data, 0)
    print("rx type=%d txn=%d mid=0x%x len=%d from=%s" % (typ,txn,mid,ml,addr), flush=True)
    # control response
    tlvs = struct.pack("<BH", 0x02, 4) + struct.pack("<HH", 0, 0)
    s.sendto(struct.pack("<BHHH", 0x02, txn, 0x20, len(tlvs)) + tlvs, addr)
    # suid indication
    ind = struct.pack("<BH", 0x02, len(client_resp)+2) + struct.pack("<H", len(client_resp)) + client_resp
    s.sendto(struct.pack("<BHHH", 0x04, 0, 0x22, len(ind)) + ind, addr)
