import socket, time, sys
def run(cmds, timeout=25):
    s=socket.create_connection(("172.16.42.1",23), timeout=10)
    s.settimeout(3)
    time.sleep(0.8)
    try: s.recv(8192)
    except: pass
    out=[]
    for c in cmds:
        s.sendall(c.encode()+b"\n")
        time.sleep(0.6)
        buf=b""
        end=time.time()+3
        while time.time()<end:
            try:
                d=s.recv(65536)
                if not d: break
                buf+=d
                if b"# " in buf[-200:] or b"$ " in buf[-200:]:
                    break
            except socket.timeout:
                break
        out.append(buf.decode(errors="replace"))
    s.close()
    return out
if __name__=="__main__":
    for r in run(sys.argv[1:]):
        print(r)
