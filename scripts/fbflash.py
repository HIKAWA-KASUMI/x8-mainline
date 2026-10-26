import usb.core, usb.util, sys, os, struct, time
dev=usb.core.find(idVendor=0x18d1, idProduct=0xd00d)
if not dev: sys.exit("no device")
dev.set_configuration()
EP_IN, EP_OUT = 0x81, 0x01
def read_resp():
    buf=b''
    while True:
        d=bytes(dev.read(EP_IN,512,timeout=10000))
        buf+=d
        if len(d)<512: break
    return buf
def cmd(s, resp=True, timeout=10000):
    dev.write(EP_OUT, s, timeout=timeout)
    if resp: return read_resp()
    return None
def getvar(name):
    r=cmd(('getvar:%s'%name).encode()+b'\0')
    return r
def flash(part, path, sparse_limit=256*1024*1024):
    size=os.path.getsize(path)
    print("flashing %s (%d B) -> %s"%(path,size,part))
    r=cmd(('download:%08x'%size).encode()+b'\0')
    print("  download cmd ->",r[:40])
    if not r.startswith(b'DATA'):
        return False
    # send data in chunks of 1MB
    with open(path,'rb') as f:
        sent=0
        while sent<size:
            chunk=f.read(1024*1024)
            if not chunk: break
            dev.write(EP_OUT, chunk, timeout=30000)
            sent+=len(chunk)
            print("  sent %d/%d"%(sent,size), end='\r')
    print()
    r=read_resp()
    print("  download resp ->", r[:60])
    if not r.startswith(b'OKAY'): return False
    r=cmd(('flash:%s'%part).encode()+b'\0')
    print("  flash resp ->",r[:60])
    return r.startswith(b'OKAY')

part=sys.argv[1] if len(sys.argv)>1 else 'boot'
img=sys.argv[2]
# probe
print("version:",getvar('version'))
print("product:",getvar('product'))
ok=flash(part,img)
print("RESULT:", "OK" if ok else "FAIL")
if ok:
    r=cmd(b'reboot\0'); print("reboot ->",r)
