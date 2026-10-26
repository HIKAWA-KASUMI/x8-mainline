/*
 * x8-kmsg-console.c — Meizu X8 屏幕内核日志控制台
 *
 * 在 DSI 面板上实时显示内核日志（/dev/kmsg），复用 kmsfill 的
 * KMS dumb-buffer 直绘路径（单缓冲、无 page flip → 规避 sde vsync 死锁类）。
 *
 * 用法: x8-kmsg-console [--all] [--fifo PATH] [--no-fifo] [--snap PATH] [--no-snap]
 *   --all     不过滤蓝牙高频噪音（默认过滤 Bluetooth: qca/hci0）
 *   --fifo P  附加屏幕输入管（默认 /var/run/x8-console.fifo，0666）
 *             任意 shell 可写:  echo "hello" > /var/run/x8-console.fifo
 *   --no-fifo 不启用 FIFO
 * 退出: kill 进程后画面保留（刻意不清 CRTC）。
 */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>
#include <signal.h>
#include <time.h>
#include <poll.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <xf86drm.h>
#include <xf86drmMode.h>
#include "font8x16.h"

#define MAX_LINES 2048
#define X8_LINE_MAX  320
#define FONT_W 8
#define FONT_H 16

static int COLS, LOG_ROWS;
static int fb_w, fb_h;
static uint32_t fb_pitch_px;
static uint32_t *fb;		/* 当前绘制目标（后台缓冲） */

/*
 * 双缓冲：单缓冲时 redraw() 先把整屏擦成背景色再写字，而 DPU 正在扫描
 * 同一块内存，屏幕上就能看见「整屏变黑 → 文字重新出现」，表现为每秒闪。
 * 改成画到后台缓冲再 page flip，扫描输出永远看到完整的一帧。
 */
static uint32_t *fb_map[2];
static uint32_t fb_handle[2];
static uint32_t fb_id[2];
static int fb_cur = -1;		/* 正在扫描输出的下标；-1 = 尚未上屏 */
static int flip_armed;		/* SetCrtc 成功后才能 page flip */
static int drm_fd = -1;
static uint32_t crtc_id, conn_id;
static drmModeModeInfo crtc_mode;
static uint32_t dpms_prop_id;
static int panel_dpms_on = 1;	/* 当前面板 DPMS 状态 */

static char lines[MAX_LINES][X8_LINE_MAX];
static uint32_t colors[MAX_LINES];
static int line_head;	/* next write slot */
static int line_count;
static volatile int dirty = 1;

static int filter_bt = 1;
static const char *fifo_path = "/var/run/x8-console.fifo";
static int fifo_on = 1;
static const char *snap_path = "/var/run/x8-console.snap";
static int snap_on = 1;

#define C_BG      0xFF101418u
#define C_HDR_BG  0xFF1A2E4Au
#define C_HDR_FG  0xFFFFFFFFu
#define C_DEF     0xFFD0D0D0u
#define C_FIFO    0xFF66DDFFu
#define C_EMERG   0xFFFF5555u
#define C_WARN    0xFFFFAA00u
#define C_NOTICE  0xFFFFFFFFu
#define C_INFO    0xFFB8B8B8u
#define C_DEBUG   0xFF808080u
#define C_HINT    0xFF80FF80u

static long long now_ms(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return (long long)ts.tv_sec * 1000 + ts.tv_nsec / 1000000;
}

static int uptime_sec(void)
{
	FILE *f = fopen("/proc/uptime", "r");
	double d = 0;
	if (f) {
		if (fscanf(f, "%lf", &d) != 1)
			d = 0;
		fclose(f);
	}
	return (int)d;
}

static int flip_frame(void);
static int panel_set_dpms(int on);

static void draw_char(int x, int y, unsigned char ch, uint32_t fg, uint32_t bg)
{
	int r, b;
	const unsigned char *g;

	if (ch < 32)
		ch = ' ';
	else if (ch > 126)
		ch = '?';
	g = font8x16 + (ch * 16);
	for (r = 0; r < FONT_H; r++) {
		unsigned char bits = g[r];
		uint32_t *row = fb + (size_t)(y + r) * fb_pitch_px + x;
		for (b = 0; b < FONT_W; b++)
			row[b] = (bits & (0x80 >> b)) ? fg : bg;
	}
}

static void append_raw(const char *s, uint32_t color)
{
	int len = (int)strlen(s);
	int pos = 0;

	if (len == 0) {
		lines[line_head][0] = 0;
		colors[line_head] = color;
		line_head = (line_head + 1) % MAX_LINES;
		if (line_count < MAX_LINES)
			line_count++;
		dirty = 1;
		return;
	}
	do {
		int chunk = len - pos;
		if (chunk > COLS)
			chunk = COLS;
		memcpy(lines[line_head], s + pos, chunk);
		lines[line_head][chunk] = 0;
		colors[line_head] = color;
		line_head = (line_head + 1) % MAX_LINES;
		if (line_count < MAX_LINES)
			line_count++;
		pos += chunk;
	} while (pos < len);
	dirty = 1;
}

/* kmsg 连续分块（contflag 'c'）：追加到上一条逻辑行合并后重排换行 */
static void append_cont(const char *s, uint32_t color)
{
	int idx;
	uint32_t c2;
	char comb[X8_LINE_MAX + 1100];

	if (line_count <= 0 || s[0] == 0) {
		append_raw(s, color);
		return;
	}
	idx = (line_head - 1 + MAX_LINES) % MAX_LINES;
	c2 = colors[idx];
	snprintf(comb, sizeof(comb), "%s%s", lines[idx], s);
	line_head = idx;
	line_count--;
	append_raw(comb, c2);
}

static void redraw(void)
{
	int x, y, i, vis;
	char hdr[256];

	for (y = 0; y < fb_h; y++) {
		uint32_t *row = fb + (size_t)y * fb_pitch_px;
		uint32_t c = (y < FONT_H) ? C_HDR_BG : C_BG;
		for (x = 0; x < fb_w; x++)
			row[x] = c;
	}

	snprintf(hdr, sizeof(hdr),
		 " X8 CONSOLE   up %ds   lines %d   filter:%s   fifo:%s ",
		 uptime_sec(), line_count, filter_bt ? "on" : "OFF",
		 fifo_on ? fifo_path : "off");
	for (i = 0; hdr[i] && i < COLS; i++)
		draw_char(i * FONT_W, 0, hdr[i], C_HDR_FG, C_HDR_BG);

	vis = line_count < LOG_ROWS ? line_count : LOG_ROWS;
	for (i = 0; i < vis; i++) {
		int idx = (line_head - vis + i + 2 * MAX_LINES) % MAX_LINES;
		const char *s = lines[idx];
		uint32_t c = colors[idx];
		int row_y = (1 + i) * FONT_H;
		int j;
		for (j = 0; s[j] && j < COLS; j++)
			draw_char(j * FONT_W, row_y, s[j], c, C_BG);
	}
	dirty = 0;

	/*
	 * 双缓冲：整帧画完后一次性 flip，扫描输出不会看到中间态。
	 * flip 失败（例如只有一块 buffer）就退回单缓冲，不再重试。
	 */
	if (fb_id[0] && fb_id[1])
		flip_frame();

	/* 快照导出（供远程镜像/中转） */
	if (snap_on) {
		char sp[300];
		FILE *f;
		snprintf(sp, sizeof(sp), "%s.tmp", snap_path);
		f = fopen(sp, "w");
		if (f) {
			fprintf(f, "# x8-console up=%ds lines=%d filter=%s\n",
				uptime_sec(), line_count, filter_bt ? "on" : "off");
			for (i = 0; i < vis; i++) {
				int idx = (line_head - vis + i + 2 * MAX_LINES) % MAX_LINES;
				fputs(lines[idx], f);
				fputc('\n', f);
			}
			fclose(f);
			rename(sp, snap_path);
		}
	}
}

/*
 * 解析 /dev/kmsg 单条记录。记录有两种实测形态：
 *   "<pri,seq,usec,contflag;text"（部分内核/接口带尖括号）
 *   "pri,seq,usec,contflag;text" （本 4.9 实测形态）
 * 判定法：前 48 字节内有 ';'，且其前缀仅由 [0-9,-c] 组成。
 */
static void feed_record(const char *rec)
{
	char tsbuf[32] = "";
	const char *msg = rec;
	const char *h = rec;
	uint32_t color = C_DEF;
	int was_cont = 0;

	if (*h == '<')
		h++;
	if ((*h >= '0' && *h <= '9')) {
		const char *semi = strchr(h, ';');
		if (semi && (semi - h) < 48) {
			const char *p;
			int ok = 1;

			for (p = h; p < semi; p++) {
				if (!((*p >= '0' && *p <= '9') || *p == ',' ||
				      *p == '-' || *p == 'c')) {
					ok = 0;
					break;
				}
			}
			if (ok) {
				char hdr[64];
				size_t hn = (size_t)(semi - h);
				char *save = NULL;
				char *tp, *fp;
				int level = 6, cont = 0;
				unsigned long long usec = 0;

				if (hn >= sizeof(hdr))
					hn = sizeof(hdr) - 1;
				memcpy(hdr, h, hn);
				hdr[hn] = 0;
				tp = strtok_r(hdr, ",", &save);
				if (tp)
					level = atoi(tp) & 7;
				strtok_r(NULL, ",", &save);	/* seq */
				tp = strtok_r(NULL, ",", &save);/* usec */
				if (tp)
					usec = strtoull(tp, NULL, 10);
				fp = strtok_r(NULL, "", &save);	/* contflag */
				if (fp && strchr(fp, 'c'))
					cont = 1;
				was_cont = cont;

				if (!cont)
					snprintf(tsbuf, sizeof(tsbuf),
						 "[%5llu.%06llu] ",
						 usec / 1000000ULL,
						 usec % 1000000ULL);
				switch (level) {
				case 0: case 1: case 2: case 3:
					color = C_EMERG; break;
				case 4: color = C_WARN; break;
				case 5: color = C_NOTICE; break;
				case 6: color = C_INFO; break;
				case 7: color = C_DEBUG; break;
				}
				msg = semi + 1;
			}
		}
	}

	if (filter_bt && (strstr(msg, "Bluetooth: qca") ||
			  strstr(msg, "Bluetooth: hci0") ||
			  strstr(msg, "hdd_validate_adapter")))
		return;

	if (was_cont)
		append_cont(msg, color);
	else if (tsbuf[0]) {
		char out[X8_LINE_MAX * 2];
		snprintf(out, sizeof(out), "%s%s", tsbuf, msg);
		append_raw(out, color);
	} else {
		append_raw(msg, color);
	}
}

static void drain_kmsg(int fd)
{
	char buf[8192];

	for (;;) {
		ssize_t n = read(fd, buf, sizeof(buf) - 1);
		ssize_t i;

		if (n < 0) {
			if (errno == EINTR)
				continue;
			break;	/* EAGAIN/EOF */
		}
		if (n == 0)
			break;
		buf[n] = 0;
		for (i = n - 1; i >= 0 && (buf[i] == '\n' || buf[i] == '\r'); i--)
			buf[i] = 0;
		if (buf[0])
			feed_record(buf);
	}
}

static void drain_fifo(int fd)
{
	static char acc[X8_LINE_MAX * 2];
	static size_t acc_len;
	char buf[1024];

	for (;;) {
		ssize_t n = read(fd, buf, sizeof(buf));
		ssize_t i;

		if (n <= 0)
			break;
		for (i = 0; i < n; i++) {
			char c = buf[i];
			if (c == '\n') {
				acc[acc_len] = 0;
				/*
				 * 以 '@' 开头的是控制命令，不上屏。
				 *   @on / @off  面板 DPMS 开关（真正下电）
				 *   @status     把当前状态打到 stderr
				 * 其他内容照旧当文本显示。
				 */
				if (acc[0] == '@') {
					if (!strcmp(acc, "@on")) {
						panel_set_dpms(1);
					} else if (!strcmp(acc, "@off")) {
						panel_set_dpms(0);
					} else if (!strcmp(acc, "@status")) {
						fprintf(stderr,
							"dpms=%s cur=%d\n",
							panel_dpms_on ? "on" : "off",
							fb_cur);
					} else {
						fprintf(stderr,
							"unknown cmd: %s\n", acc);
					}
				} else {
					append_raw(acc, C_FIFO);
				}
				acc_len = 0;
			} else if (acc_len < sizeof(acc) - 1) {
				acc[acc_len++] = c;
			}
		}
	}
}

static void on_sig(int sig)
{
	(void)sig;
	_exit(0);	/* 不清 CRTC，画面保留 */
}

/*
 * 面板 DPMS 控制。
 *
 * /sys/class/drm/card0-DSI-1/dpms 是只读的 —— 那是给「没有用户态 DRM
 * master」的场景用的 sysfs 辅助属性。本进程是唯一的 DRM master，所以
 * 息屏必须由它自己通过 drmModeConnectorSetProperty 完成，否则面板
 * 永远停在 on、DSI 时钟不停、真正省不了电。
 *
 * DPMS off 会走完整的 disable 链：crtc 关 → DSI video 停 → panel
 * .disable()（发 0x28 Display Off）→ .unprepare()（发 0x10 进 sleep、
 * 关 reset、关 LAB/IBB）。这与只把背光写 0 完全不是一回事。
 */
static int panel_set_dpms(int on)
{
	int rc;

	if (!dpms_prop_id)
		return -1;
	if (panel_dpms_on == on)
		return 0;

	rc = drmModeConnectorSetProperty(drm_fd, conn_id, dpms_prop_id,
					 on ? DRM_MODE_DPMS_ON
					    : DRM_MODE_DPMS_OFF);
	if (rc) {
		fprintf(stderr, "DPMS %s failed: %s\n",
			on ? "on" : "off", strerror(-rc));
		return -1;
	}
	panel_dpms_on = on;
	return 0;
}

static unsigned long flip_ok, flip_fail, flip_setcrtc;

static int flip_frame(void)
{
	int back, ret;

	if (!flip_armed || fb_cur < 0 || !fb_id[0] || !fb_id[1])
		return -1;
	/*
	 * 面板 DPMS off 时 crtc 已关，此时 flip 会失败；更重要的是
	 * 一旦有 flip 请求，DRM 可能把 crtc 重新 enable，面板就白关了。
	 */
	if (!panel_dpms_on)
		return -1;

	back = fb_cur ^ 1;

	ret = drmModePageFlip(drm_fd, crtc_id, fb_id[back],
			      DRM_MODE_PAGE_FLIP_EVENT, NULL);
	if (ret) {
		static int warned;

		if (!warned) {
			fprintf(stderr, "page flip unsupported (%s), "
				"falling back to SetCrtc\n", strerror(-ret));
			warned = 1;
		}
		flip_setcrtc++;
		if (drmModeSetCrtc(drm_fd, crtc_id, fb_id[back], 0, 0,
				   &conn_id, 1, &crtc_mode)) {
			flip_fail++;
			return -1;
		}
	} else {
		/*
		 * 必须等 flip 在下一个 vblank 真正生效，再动旧的那块；
		 * 否则会往「已排队的下一帧」或「仍在扫描的当前帧」里写字，
		 * 屏幕上就是撕裂/闪一下。
		 */
		struct pollfd p = { .fd = drm_fd, .events = POLLIN };
		drmEventContext ev = { .version = 2 };

		if (poll(&p, 1, 200) > 0)
			drmHandleEvent(drm_fd, &ev);
		flip_ok++;
	}

	fb_cur = back;
	/* 下一次画到「刚被换下去、当前不显示」的那块 */
	fb = fb_map[back ^ 1];
	return 0;
}

static int alloc_fb(int fd, int idx, int w, int h, uint32_t *pitch_out,
		    size_t *size_out)
{
	uint32_t handle, pitch;
	uint64_t size, moff;
	void *map;

	if (drmModeCreateDumbBuffer(fd, w, h, 32, 0, &handle, &pitch, &size))
		return -1;
	if (drmModeMapDumbBuffer(fd, handle, &moff)) {
		drmModeDestroyDumbBuffer(fd, handle);
		return -1;
	}
	map = mmap(0, size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, moff);
	if (map == MAP_FAILED) {
		drmModeDestroyDumbBuffer(fd, handle);
		return -1;
	}
	if (drmModeAddFB(fd, w, h, 24, 32, pitch, handle, &fb_id[idx])) {
		munmap(map, size);
		drmModeDestroyDumbBuffer(fd, handle);
		return -1;
	}

	fb_map[idx] = map;
	fb_handle[idx] = handle;
	*pitch_out = pitch;
	*size_out = size;
	return 0;
}

int main(int argc, char **argv)
{
	int fd, i, ret;
	drmModeResPtr res;
	drmModeConnectorPtr conn = NULL;
	drmModeModeInfoPtr mode = NULL;
	uint32_t pitch;
	uint64_t size = 0;
	int kfd = -1, ffd = -1;
	char hint[256];

	for (i = 1; i < argc; i++) {
		if (!strcmp(argv[i], "--all"))
			filter_bt = 0;
		else if (!strcmp(argv[i], "--no-fifo"))
			fifo_on = 0;
		else if (!strcmp(argv[i], "--fifo") && i + 1 < argc)
			fifo_path = argv[++i];
		else if (!strcmp(argv[i], "--no-snap"))
			snap_on = 0;
		else if (!strcmp(argv[i], "--snap") && i + 1 < argc)
			snap_path = argv[++i];
	}

	fd = open("/dev/dri/card0", O_RDWR | O_CLOEXEC);
	if (fd < 0) {
		perror("open /dev/dri/card0");
		return 1;
	}

	res = drmModeGetResources(fd);
	if (!res) {
		perror("drmModeGetResources");
		return 1;
	}

	for (i = 0; i < res->count_connectors; i++) {
		drmModeConnectorPtr c =
		    drmModeGetConnector(fd, res->connectors[i]);
		if (!c)
			continue;
		if (c->connection == DRM_MODE_CONNECTED && c->count_modes > 0) {
			if (c->connector_type == DRM_MODE_CONNECTOR_DSI) {
				conn = c;
				break;
			}
			if (!conn)
				conn = c;
			continue;
		}
		drmModeFreeConnector(c);
	}
	if (!conn) {
		fprintf(stderr, "no connected connector with modes\n");
		return 1;
	}

	for (i = 0; i < conn->count_modes; i++) {
		if (conn->modes[i].hdisplay == 1080 &&
		    conn->modes[i].vdisplay == 2220) {
			mode = &conn->modes[i];
			break;
		}
	}
	if (!mode)
		mode = &conn->modes[0];

	fb_w = mode->hdisplay;
	fb_h = mode->vdisplay;

	/* 双缓冲：两次独立分配，任何一次失败都退回单缓冲 */
	if (alloc_fb(fd, 0, fb_w, fb_h, &pitch, &size)) {
		perror("alloc_fb[0]");
		return 1;
	}
	if (alloc_fb(fd, 1, fb_w, fb_h, &pitch, &size))
		fprintf(stderr, "second buffer unavailable, single-buffered\n");

	crtc_id = res->crtcs[0];
	conn_id = conn->connector_id;
	crtc_mode = *mode;
	drm_fd = fd;

	for (i = 0; i < conn->count_props; i++) {
		drmModePropertyPtr pr =
			drmModeGetProperty(fd, conn->props[i]);
		if (!pr)
			continue;
		if (!strcmp(pr->name, "DPMS"))
			dpms_prop_id = pr->prop_id;
		drmModeFreeProperty(pr);
	}
	if (dpms_prop_id)
		printf("DPMS property id=%u (panel control enabled)\n",
		       dpms_prop_id);
	else
		fprintf(stderr, "no DPMS property on connector, "
			"panel power control unavailable\n");

	fb = fb_map[0];
	fb_pitch_px = (int)(pitch / 4);
	COLS = fb_w / FONT_W;
	LOG_ROWS = fb_h / FONT_H - 1;
	printf("console %dx%d cols=%d rows=%d pitch=%u bufs=%d\n", fb_w, fb_h,
	       COLS, LOG_ROWS, pitch, fb_id[1] ? 2 : 1);

	append_raw("=== x8-kmsg-console started ===", C_HINT);
	if (fifo_on) {
		if (mkfifo(fifo_path, 0666) && errno != EEXIST)
			fprintf(stderr, "mkfifo(%s): %s\n", fifo_path,
				strerror(errno));
		snprintf(hint, sizeof(hint),
			 "fifo ready:  echo \"hello\" > %s", fifo_path);
		append_raw(hint, C_HINT);
	}

	ret = drmModeSetCrtc(fd, crtc_id, fb_id[0], 0, 0, &conn_id, 1, mode);
	if (ret) {
		int ok = 0;
		for (i = 1; i < res->count_crtcs; i++) {
			ret = drmModeSetCrtc(fd, res->crtcs[i], fb_id[0], 0, 0,
					     &conn_id, 1, mode);
			if (!ret) {
				crtc_id = res->crtcs[i];
				printf("SetCrtc ok on crtc[%d]\n", i);
				ok = 1;
				break;
			}
		}
		if (!ok) {
			fprintf(stderr, "SetCrtc failed on all crtcs\n");
			return 1;
		}
	}

	/*
	 * 上屏成功后才允许 flip；此后 redraw() 画的是「当前不显示的」
	 * 那块缓冲，画完整帧再交换。
	 */
	fb_cur = 0;
	flip_armed = 1;
	fb = fb_map[1];
	redraw();

	printf("displayed; following /dev/kmsg\n");
	fflush(stdout);

	kfd = open("/dev/kmsg", O_RDONLY | O_NONBLOCK);
	if (kfd < 0)
		perror("open /dev/kmsg (需要 root)");
	if (fifo_on) {
		ffd = open(fifo_path, O_RDWR | O_NONBLOCK);
		if (ffd < 0)
			perror("open fifo");
	}

	signal(SIGINT, on_sig);
	signal(SIGTERM, on_sig);
	signal(SIGHUP, on_sig);

	if (kfd >= 0)
		drain_kmsg(kfd);	/* 初始灌入整个内核缓冲 */
	redraw();

	{
		long long last = now_ms();

		for (;;) {
			struct pollfd pfd[2];
			int np = 0;
			long long t;

			if (kfd >= 0) {
				pfd[np].fd = kfd;
				pfd[np].events = POLLIN;
				np++;
			}
			if (ffd >= 0) {
				pfd[np].fd = ffd;
				pfd[np].events = POLLIN;
				np++;
			}
			poll(pfd, np, 300);
			if (kfd >= 0)
				drain_kmsg(kfd);
			if (ffd >= 0)
				drain_fifo(ffd);
			t = now_ms();
			/*
			 * 只在有新内容时重绘（dirty），并做 250ms 合并。
			 * 原来还有一路 `|| t - last >= 1000` 无条件每秒重绘：
			 * 即使 dmesg 完全不增长也会每秒整屏重画一次，
			 * 配合单缓冲就是肉眼可见的每秒闪一下。
			 */
			if (dirty && t - last >= 250) {
				redraw();
				last = t;
			}
			{
				static long long last_stat;
				if (t - last_stat >= 5000) {
					fprintf(stderr,
						"stat: flip_ok=%lu setcrtc=%lu fail=%lu cur=%d\n",
						flip_ok, flip_setcrtc,
						flip_fail, fb_cur);
					last_stat = t;
				}
			}
		}
	}
	return 0;
}
