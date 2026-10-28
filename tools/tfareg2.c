typedef unsigned char u8; typedef unsigned short u16; typedef unsigned int u32; typedef long i64;
struct i2c_msg { u16 addr; u16 flags; u16 len; u8 *buf; };
struct i2c_rdwr_ioctl_data { struct i2c_msg *msgs; u32 nmsgs; };
static i64 sc(i64 n, i64 a, i64 b, i64 c) {
    register i64 x8 asm("x8") = n;
    register i64 x0 asm("x0") = a;
    register i64 x1 asm("x1") = b;
    register i64 x2 asm("x2") = c;
    asm volatile("svc 0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2) : "memory");
    return x0;
}
static int slen(const char *s){int n=0;while(s[n])n++;return n;}
static char *app(char *p, const char *s){while(*s)*p++=*s++;return p;}
static char *hex16(char *p, unsigned v){const char *h="0123456789abcdef";*p++=h[(v>>12)&0xf];*p++=h[(v>>8)&0xf];*p++=h[(v>>4)&0xf];*p++=h[v&0xf];return p;}
static int openat_(const char *path){ return (int)sc(56, -100, (i64)path, 2); }
static int main_(void){
    char buf[256]; char *p;
    int fd = openat_("/dev/i2c-1");
    if (fd < 0) { p=buf; p=app(p,"open fail\n"); sc(64,1,(i64)buf,p-buf); return 1; }
    u8 regs[] = {0x00,0x01,0x02,0x03,0x04,0x05,0x06,0x07,0x08,0x09,0x0a,0x0b,0x0c,0x0d,0x0e,0x0f,0x10,0x11,0x12,0x13,0x14,0x1a,0x1b,0x1c,0x1d,0x1e,0x1f,0x20,0x21,0x22,0x23,0x24,0x40,0x41,0x42,0x43,0x44,0x45,0x46};
    for (unsigned k=0;k<sizeof(regs);k++){
        u8 w = regs[k]; u8 r[2]={0,0};
        struct i2c_msg m[2] = { {0x34,0,1,&w}, {0x34,1,2,r} };
        struct i2c_rdwr_ioctl_data d; d.msgs=m; d.nmsgs=2;
        i64 rc = sc(29, fd, 0x0707, (i64)&d);
        p=buf; p=app(p,"reg "); p=hex16(p, w); p=app(p," rc=");
        *p++ = rc<0?'-':'0'; p=app(p," val=");
        p=hex16(p, ((unsigned)r[0]<<8)|r[1]); *p++='\n';
        sc(64,1,(i64)buf,p-buf);
    }
    return 0;
}
void _start(void){ int r = main_(); sc(93, r, 0, 0); }
