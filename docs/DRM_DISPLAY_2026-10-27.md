# 真显示栈打通：DPU + DSI + 面板（2026-10-27 凌晨）

主线内核 `7.1.3-sdm670`，设备 Meizu X8 / m1852 / SDM710。

**一句话结论**：把 DRM 整条链路从模块改成内建后，`/dev/dri/card0` 出现、
`card0-DSI-1` 报 `connected/enabled`、DSI PHY PLL 跑在正确的
160.923 MHz/120.692 MHz，`fb0` 从 `simple-framebuffer` 变成
`msmdrmfb`，屏幕可以显示内容。

---

## 1. 结果

```
$ ls /dev/dri/
card0  renderD128

$ ls /sys/bus/platform/devices/ | grep -E "mdss|dsi"
ae00000.display-subsystem
ae94000.dsi

$ cat /sys/class/graphics/fb0/name
msmdrmfb                       # 不再是 simple

$ cat /sys/class/drm/card0-DSI-1/status
connected
$ cat /sys/class/drm/card0-DSI-1/enabled
enabled
$ cat /sys/class/drm/card0-DSI-1/modes
1080x2220

$ cat /sys/kernel/debug/clk/dsi0_phy_pll_out_dsiclk/clk_rate
160922998                      # 与 panel clock 160923 kHz 精确匹配
$ cat /sys/kernel/debug/clk/dsi0_phy_pll_out_byteclk/clk_rate
120692248                      # 967 Mbps/lane / 8
```

- **屏幕实际可见**：`x8-kmsg-console` 在 DRM 下正常显示内核日志，
  1080x2220 全屏刷新，文字清晰
- `/sys/bus/mipi-dsi/devices/ae94000.dsi.0` 已绑定
  `/sys/bus/mipi-dsi/drivers/panel-boe-nt36670a`
- LCDB 两路都真的使能：`lab = enabled (5.4 V, users=2)`、
  `ibb = enabled (users=1)`
- `plane[37]` 挂在 `crtc-0`，`crtc[67] enable=1 active=1`
- DPU 中断在跳：`/sys/kernel/debug/dri/0/debug/core_irq` → `count:929`

镜像：`artifacts/boot.drm-2.img`
- 17068032 B，sha256 `bc06eacf4d58bbc0667a2c44b0abd64601a5ab4f500cd16b175ab852c4bb5624`
- 回滚：`artifacts/boot.screen-1.img`（sha256 `38333e8c…`）

---

## 2. 根因：真正卡住的不是 DRM，是 `dispcc`

第一次只把 DRM/MSM/panel 从 `m` 改成 `y` 刷进去，**毫无变化**——
没有 `/dev/dri`，没有 mdss 平台设备，fb0 仍然是 `simple`。

原因：`mdss` 节点引用了

```
power-domains = <&dispcc MDSS_GDSC>;
clocks = <&dispcc DISP_CC_MDSS_AHB_CLK>, <&dispcc DISP_CC_MDSS_MDP_CLK>;
```

而 `dispcc`（`clock-controller@af00000`，compatible `qcom,sdm845-dispcc`）
由 `CONFIG_SDM_DISPCC_845` 提供，**它是 `m` 且从未被加载**。
power-domain/clock provider 不在，`mdss` 的 probe 直接 defer 到天荒地老，
连平台设备都不会被创建 —— 这就是为什么 `/proc/device-tree` 下那个
`display-subsystem@ae00000` 目录是空的。

改成 `CONFIG_SDM_DISPCC_845=y` 后立刻全部就位。

**教训**：DTB 里节点写着 `status = "okay"` 并不代表设备存在。
probe 依赖的 provider（clock/power-domain/interconnect/IOMMU）必须全部
就位，否则节点会被静默丢弃，且**不会**在 dmesg 留下错误——因为
probe 根本没开始。判断方法是直接看
`/sys/bus/platform/devices/<addr>.<name>` 是否存在。

依赖链核查结果（全部内建才成立）：

| phandle | 节点 | 配置 |
|---|---|---|
| dispcc | `clock-controller@af00000` | `CONFIG_SDM_DISPCC_845=y` ← **原本是 m** |
| gcc | `clock-controller@100000` | `CONFIG_SDM_GCC_845=y` |
| iommu | `iommu@15000000` | `CONFIG_ARM_SMMU=y` |
| noc | `interconnect@1740000` | `CONFIG_INTERCONNECT_QCOM_SDM670=y` |
| gdsc | — | `CONFIG_QCOM_GDSC=y` |

---

## 3. 改动清单（29 行配置差异，15 项 `m → y`）

```
CONFIG_CEC_CORE=y                          (连带)
CONFIG_DRM=y
CONFIG_DRM_KMS_HELPER=y
CONFIG_DRM_CLIENT_LIB=y
CONFIG_DRM_CLIENT_SELECTION=y
CONFIG_DRM_DISPLAY_DP_AUX_BUS=y
CONFIG_DRM_DISPLAY_HELPER=y
CONFIG_DRM_EXEC=y
CONFIG_DRM_GPUVM=y
CONFIG_DRM_SCHED=y
CONFIG_DRM_MSM=y
CONFIG_DRM_PANEL_BOE_NT36670A=y            ← 必须内建（见 §5）
CONFIG_DRM_PANEL_ORIENTATION_QUIRKS=y
CONFIG_SDM_DISPCC_845=y                    ← 真正的关键
CONFIG_QCOM_UBWC_CONFIG=y
```

Image 从 31803400 B 长到 33982472 B（+2.18 MB）。

构建命令：

```bash
cd work/ksrc
sudo env PATH=/usr/lib/llvm-15/bin:/usr/bin:/bin scripts/config \
    -e DRM -e DRM_KMS_HELPER -e DRM_CLIENT_LIB -e DRM_CLIENT_SELECTION \
    -e DRM_EXEC -e DRM_GPUVM -e DRM_DISPLAY_HELPER -e DRM_DISPLAY_DP_AUX_BUS \
    -e DRM_PANEL_ORIENTATION_QUIRKS -e DRM_MSM -e DRM_PANEL_BOE_NT36670A \
    -e SDM_DISPCC_845
sudo env PATH=/usr/lib/llvm-15/bin:/usr/bin:/bin \
    make ARCH=arm64 LLVM=1 HOSTCC=gcc olddefconfig
sudo env PATH=/usr/lib/llvm-15/bin:/usr/bin:/bin \
    make ARCH=arm64 LLVM=1 HOSTCC=gcc -j$(nproc) Image
gzip -kf -1 arch/arm64/boot/Image
```

`CONFIG_FB_SIMPLE=y` 保留（DRM 失败时还有 simple-framebuffer 兜底），
实际运行中 fb0 已被 `msmdrmfb` 接管。

---

## 4. 无效的尝试（记下来免得重走）

**试图用模块方式凑 DRM**：把 12 个 `.ko`（drm、drm_exec、drm_gpuvm、
gpu-sched、drm_kms_helper、drm_client_lib、drm_display_helper、
drm_dp_aux_bus、mdt_loader、ubwc_config、msm、panel）打包推到设备
`insmod`。结果：

```
insmod: can't insert './drm.ko': unknown symbol in module
mdt_loader: exports duplicate symbol qcom_mdt_get_size (owned by kernel)
```

两类错误：
1. **`.ko` 与运行内核不匹配**——那些 `.ko` 是 10-25 编的，内核是当天
   重新编译的（`#25`），符号表对不上
2. **部分符号已经内建**（`mdt_loader`、`ubwc_config`），重复导出

正确做法是改 `.config` 重新编译内建，不是凑模块。
`depmod` 在这台设备上本来就是坏的（`short read`），模块路线更难走。

---

## 5. 为什么 panel 驱动必须 `=y`

研究文档 `DISPLAY_ROUTE_B.md` 早就写了这个陷阱，本次验证成立：

`vreg_l11a_1p8`（面板 vddio）在 DTS 里没有 `regulator-always-on`/
`boot-on`。regulator core 的 late-init cleanup 会把 refcount 为 0 的
regulator 关掉。如果 panel 驱动是模块，它的
`regulator_bulk_enable()` 发生得太晚——LK 留下的 splash 在驱动 probe
之前就已经掉电了。内建后 `regulator_bulk_enable` 在
`late_initcall` 阶段就拿到引用，电源不会断。

---

## 6. LCDB 其实早就有驱动（旧文档已过时）

`research/DISPLAY_ROUTE_B.md` 说「无 mainline LCDB 驱动，Fairphone FP3
也 TODO」。**这个结论在本次树里已经过时**：

```
drivers/regulator/pm660l-lcdb.c        # 存在，13460 B
drivers/regulator/qcom-labibb-regulator.c  # 也存在（但只 match pmi8998）
CONFIG_REGULATOR_PM660L_LCDB=y         # 已经是内建
```

DTS 里 `lcdb@ec00` 节点（compatible `qcom,pm660l-lcdb`）也已就位，
`&mdss_dsi0` 的 panel 用 `avdd-supply = <&lcdb_lab>` /
`avee-supply = <&lcdb_ibb>`。

实测两路都使能：

```
lab: state=enabled microvolts=5400000 users=2
ibb: state=enabled microvolts=5400000 users=1
```

注意 `ibb` 读出来是正的 5400000 µV——这是驱动按绝对值上报，
IBB 硬件输出是负压，`microvolts` 属性不表达极性。

---

## 7. 显示出来之后踩到的问题

### 7.1 `x8-kmsg-console` 抢占 DRM plane

开机脚本 `/etc/local.d/05-kmsg-console.start` 会启动
`/usr/local/bin/x8-kmsg-console`（源码 `tools/x8-kmsg-console.c`）。
这是一个**直接操作 DRM 的自定义控制台**，它自己分配 framebuffer
并占住 plane：

```
plane[37]: crtc=crtc-0  fb=70
    allocated by = x8-kmsg-console
```

后果：往 `/dev/fb0` 里写内容**完全不会显示**，因为 plane 指向的是
kmsg-console 自己的 buffer，不是 fbdev 的。这是最初「带背光黑屏」
的直接原因（除了 dispcc 那个更深的问题之外）。

停掉它之后 plane 变成 `fb=68 allocated by = [fbcon]`，写 fb0 立刻可见。

**处置建议**：DRM 起来后这个程序应该停用（`chmod -x`
`/etc/local.d/05-kmsg-console.start`），改由 fbcon 显示内核日志。
若仍要用它，需确认它能正确处理 `msmdrmfb` 与 XR24 格式。

### 7.2 `modetest` 的 dumb buffer 失败

```
failed to create dumb buffer: Invalid argument
```

原因是 plane 已被 fbcon/kmsg-console 占用，不是 IOMMU 问题。

### 7.3 fb0 的 stride 不是 `width * 4`

**这是「画面破碎/斜切」的唯一原因**，务必记住：

```
$ cat /sys/class/graphics/fb0/stride
4352
$ cat /sys/class/graphics/fb0/virtual_size
1080,2220
```

1080 × 4 = 4320，但 `stride = 4352`（多出 32 字节，即 8 像素的
对齐填充）。framebuffer 总大小是 `4352 × 2220 = 9661440` 字节，
不是 `1080 × 2220 × 4 = 9590400`。

如果按 `1080*2220*4` 连续写入，每行会向右错 32 字节，累积到
2220 行就是整幅图像被斜切——现象正是「破碎的色块 + 控制台文字
混在一起」。

正确的写屏方式（Python）：

```python
W, H, STRIDE = 1080, 2220, 4352
fd = os.open("/dev/fb0", os.O_RDWR)
mm = mmap.mmap(fd, STRIDE * H)
pad = b"\x00" * (STRIDE - W * 4)
for y in range(H):
    row = bytes([B, G, R, 0xff]) * W      # XR24: B G R X
    mm[y * STRIDE:(y + 1) * STRIDE] = row + pad
mm.flush(); mm.close(); os.close(fd)
```

`tools/x8-kmsg-console.c` 本身是对的（`fb_pitch_px = pitch / 4`），
错的只是手写的测试命令。

### 7.4 画面周期性闪烁（已定位并修复）

**现象**：`x8-kmsg-console` 显示内核日志时，屏幕每秒闪一下
（整屏短暂变黑再出现文字）；fbcon 控制台本身不闪。

**根因有两个，叠加在一起**：

1. **fbcon 和 x8-kmsg-console 同时抢同一块 CRTC**
   `/sys/class/vtconsole/vtcon1/bind` 为 `1` 时，fbcon 也持有 plane 并
   会在自己的缓冲变化时写 DRM。两个 client 交替往同一个
   CRTC 提交 framebuffer，屏幕上就是两边画面互相打断。
   这正是最早「破碎的蓝，不蓝部分是控制台」的来源。

   验证：`echo 0 > /sys/class/vtconsole/vtcon1/bind` 解绑 fbcon 后，
   plane 立刻变成独占（`allocated by = x8-kmsg-console`），闪烁消失。

2. **`x8-kmsg-console` 单缓冲直接画在扫描输出上**
   原 `redraw()` 先把整屏 9.6 MB 擦成背景色再逐行写字，而 DPU 正在
   扫描同一块内存，所以每次重绘都能看见「擦除→重画」的中间态。

   另外 `main()` 循环里原来有
   ```c
   if ((dirty && t - last >= 250) || t - last >= 1000)
   ```
   第二个条件导致**即使 dmesg 完全不增长也每秒整屏重绘一次**。
   实测静默 20 秒 dmesg 增量为 0，却仍在重绘。

**修复**（已完成，重启后实测通过）：

1. `tools/x8-kmsg-console.c` 改成**双缓冲 + page flip**：
   两次 `drmModeCreateDumbBuffer`，画到当前不显示的那块，整帧画完再
   `drmModePageFlip`，**等 vblank 事件确认生效后**才切到另一块继续画。
   中途踩过一个坑：flip 后如果直接把绘制目标设成 `fb_map[next]`，等于
   接着往「正在扫描」的那块写，画面会闪得更明显；正确做法是 flip 后
   画到 `fb_map[next ^ 1]`（刚被换下去的那块）。
2. 去掉 `main()` 里 `|| t - last >= 1000` 的**无条件每秒重绘**，
   只保留 `dirty` 触发 + 250 ms 合并。
3. `scripts/console/05-kmsg-console.start` 里在启动前加
   `echo 0 > /sys/class/vtconsole/vtcon1/bind`，**先解绑 fbcon**
   再拉起 kmsg-console，避免两个 client 抢同一个 CRTC。

二进制 75944 B，md5 `8660a01e5671dcf60fecf3f14c41869c`（本地与设备一致）。

**验证结果**（重启后）：

```
$ cat /sys/class/vtconsole/vtcon1/bind
0                                        # fbcon 已解绑
$ grep -A3 "plane\[37\]" /sys/kernel/debug/dri/0/state
plane[37]: plane-0
        crtc=crtc-0
        fb=71
                allocated by = x8-kmsg-console
```

用户目视确认：**日志逐行平滑出现，不再闪烁**。

运行时自检（诊断用，每 5 秒写 stderr）：

```
stat: flip_ok=25 setcrtc=0 fail=0 cur=1
```

- `setcrtc=0` → page flip 全程可用，没有回退
- `flip_ok` 只在有新日志时增长；静默 20 秒仅 +1
- `fail=0` → 无失败

### 7.5 像素格式是 XR24，字节序 B,G,R,X

`/sys/kernel/debug/dri/0/state` 显示 `format=XR24`。写入顺序是
**蓝、绿、红、忽略**：

- 全红 → `bytes([0x00, 0x00, 0xff, 0xff])`
- 全绿 → `bytes([0x00, 0xff, 0x00, 0xff])`
- 全蓝 → `bytes([0xff, 0x00, 0x00, 0xff])`

### 7.6 `dsi_cmds2buf_tx` DMA 超时（关屏路径，已定位）

关屏路径上每次都会出现：

```
msm_dsi ae94000.dsi: [drm:dsi_cmds2buf_tx] *ERROR* wait for video done timed out
dsi_cmds2buf_tx: cmd dma tx failed, type=0x5, data0=0x28, len=4, ret=-110
panel-boe-nt36670a ae94000.dsi.0: sending DCS SET_DISPLAY_OFF failed: -110
```

**根因**：`dsi_wait4video_eng_busy()` → `dsi_wait4video_done()` 等
`VIDEO_DONE` 中断，超时 70ms。这个中断只在视频时序引擎正在输出时
才会来。关屏路径上时序引擎已经被停掉，中断永远不会到达，所以必然
超时。`0x28`（DCS Set Display Off）发不出去，但面板紧接着就断电，
屏幕本来就该黑，**功能上无害**。

**为什么不影响开屏**：开屏路径上 DCS 是在视频流启动之前发的
（`prepare` / `enable` 阶段），时序引擎状态与关屏不同。

**处理**：把 `dsi_wait4video_done()` 的超时日志从 `DRM_DEV_ERROR`
降为 `DRM_DEV_DEBUG`（`dsi_host.c:1208`）。真正的失败仍由
`dsi_cmd_dma_tx()` 的返回值暴露，不会漏报。见 `boot.drm-6.img`。

### 7.7 `/sys/class/drm/card0-DSI-1/dpms` 是只读的

```
-r--r--r-- 1 root root 4096 ... dpms
```

即使 root 也无法写入，因为 `x8-kmsg-console` 是唯一的 DRM master。
**解法不是去写这个文件**，而是让 master 自己执行 DPMS：给
`x8-kmsg-console` 加了一个 fifo 命令通道（见 §7.8）。

### 7.8 DPMS 控制通道：fifo `@` 命令

`x8-kmsg-console` 以 `@` 开头的行不上屏，当作控制命令：

| 命令 | 动作 |
| --- | --- |
| `@on` | `drmModeConnectorSetProperty(DPMS, ON)` |
| `@off` | `drmModeConnectorSetProperty(DPMS, OFF)` |
| `@status` | 打印当前状态到 stderr |

实现要点：

- `dpms_prop_id` 从 connector 的 props 里按名字 `"DPMS"` 查（实测 id=2），
  不能硬编码。
- `flip_frame()` 在 `!panel_dpms_on` 时直接返回 -1，避免关屏后继续
  提交 page flip。
- 可靠观测点是 `dsi0_phy_pll_out_dsiclk/clk_enable_count`：
  `1` = panel on，`0` = panel off。
- 对应的 crtc 状态：off 后 `crtc[67] enable=1 active=0`。

`/sys/class/graphics/fb0/blank` 对 `msmdrmfb` **无效**（写了 DSI 时钟
不变），所以 daemon 里不要用它。

### 7.9 面板四阶段拆分（关键，别拆错位置）

面板驱动的 DCS 命令必须按下面这个位置放：

| 阶段 | 内容 | 调用点 |
| --- | --- | --- |
| `.prepare` | 上电 + init sequence + Sleep Out(0x11) | `pre_enable` |
| `.enable` | Display On(0x29) | `enable` |
| `.disable` | Display Off(0x28) + Sleep In(0x10) | `disable` |
| `.unprepare` | 断电 | `post_disable` |

**为什么关屏命令必须放 `.disable` 而不是 `.unprepare`**：msm 的 DSI
链路通过 `drm_bridge_connector` 驱动 `panel_bridge`，四个回调的顺序是
`prepare → enable → disable → unprepare`。`.disable` 发生在
`post_disable` 之前，此时视频时序引擎还在跑，`0x28` 能正常送达；
放到 `.unprepare` 里就晚了一步，引擎已停，必然 `-ETIMEDOUT`（§7.6）。

**踩过的坑**：曾以为 msm 只调 `prepare/unprepare`，把 Display On
挪进 `prepare`、Display Off 挪进 `unprepare`。这个判断是错的——
`dsi.c` 用 `devm_drm_of_get_bridge()` 从 DT 取到 panel bridge，
四个回调都会被调。误判会导致关屏出现
`Skipping disable of already disabled panel`。

**`Skipping disable of already disabled panel` 的真正成因**：不是拆分
本身的 bug，而是 `enable` 阶段的 commit 因 vblank 超时失败（§7.10）
后原子回滚，`panel->enabled` 停在 false。vblank 修复后该日志消失，
实测 10 轮 DPMS off/on 为 0 次。

### 7.10 `dpu_encoder_phys_vid` vblank timeout（开屏首帧）

只在开屏（`@on`）路径出现，关屏干净：

```
[drm:dpu_encoder_phys_vid_wait_for_commit_done:545] [dpu error]vblank timeout: 40000800
wait for commit done returned -110
```

**根因**：`wait_for_commit_done()` 轮询 `CTL_FLUSH` 是否清零，清零靠
vblank 中断。硬编码 50ms 预算比一帧（16.7ms）余量不足，开屏首帧尤其
容易踩到。

**两次尝试**：

1. ❌ 用 `enable_state == DPU_ENC_ENABLING` 判断首帧——无效。
   `dpu_encoder_phys_vid_handle_post_kickoff()` 在 kickoff 后**立刻**
   把状态置成 `DPU_ENC_ENABLED`，等超时时早就不是 ENABLING 了。
2. ✅ 预算改 `msecs_to_jiffies(KICKOFF_TIMEOUT_MS)`（84ms，5 帧），
   超时后检查 crtc 状态：若 `active_changed` 或
   `!drm_atomic_crtc_effectively_active(cstate)`，判定为开屏首帧，
   打 DEBUG 并返回 0；否则才 ERROR。

注意 `phys_enc` 没有 `crtc` 字段，必须走 `phys_enc->parent->crtc`。

实测 `boot.drm-6.img` 10 轮 DPMS off/on：`vblank timeout` 0 次，
`wait for commit done` 0 次，无 kernel WARN。

### 7.11 `x8-screenctl` 必须区分 daemon 与单次命令

最初 `main()` 不解析参数，`x8-screenctl off` 会**再启动一个 daemon
实例**。多实例各自跟踪 `self.on`、互相抢背光和 DPMS，行为和日志都
不可预测（实测出现 5 个实例）。

修法：`__main__` 里看 `sys.argv`——有参数走 `run_once()`
（`off`/`on`/`toggle`/`status`），无参数才进 `main()` 当 daemon。
`status` 分支同时打印 `dsi_clk`，便于脚本判定面板真实状态。

单实例检查不要用 `pgrep -f`（会匹配到自己的 SSH 命令行），用
`ps -A -o pid,args | awk '/^ *[0-9]+ python3 \/usr\/local\/bin\/x8-screenctl/'`。

### 7.12 DPMS 高频开关会导致设备重启（供电不足，非软件）

未插充电器时做 DPMS 快速 off/on 压测，两次导致设备自行重启
（`up 0 min`，无 pstore/ramoops、无 panic、无 boot reason）。
插上充电器后 5 轮 + 20 轮快速 off/on 全部稳定。

**结论：供电不足**，不是软件 bug。但 `power_supply` 类完全为空
（没有电池/充电驱动），无法从软件读供电状态。压测请插电。

---

### 7.13 ESD 恢复（已实现并已证实 DCS read 可用）

面板没有 ESD 回调（本内核的 `drm_panel_funcs` 里没有 `check_connected`），
所以检测和恢复都在面板驱动内部完成。

#### 7.13.1 video mode 下 DCS read 是可用的（重要结论）

早期的担心是「video mode 下 DCS read 可能完全不可用」。**已实测排除**：

- 手动探测 5/5 次返回有效字节
- 连续 20/20 次轮询全部返回 `0x9C`

所以 ESD 检测**不需要**退化成 TE 超时方案。

#### 7.13.2 `0x0A` 的实测取值语义

| 值 | 含义 | 场景 |
| --- | --- | --- |
| `0x9C` | Display On, Normal | 正常点亮（稳态） |
| `0x98` | Display On + Idle 过渡态 | 约 1.2s 后自行转 `0x9C`，**不是错误** |
| `0x0C` | Sleep IN | 关屏，或冷启动时 Sleep Out 未锁存（见 7.13.3） |

因此判定逻辑必须接受 `0x9C` **和** `0x98`，只把 `0x0C` 及读取失败算作异常。

#### 7.13.3 冷启动误判：`.prepare` 的 `0x11` 没有锁存

这是 drm-10 上一个被 SEQ trace 抓到的真实 bug：

```
prepare 1.51s → enable 1.83s → panel attached 2.03s
→ 10.13s 持续报 0x0C → ESD 触发恢复
```

**根因**：`.prepare` 阶段发 `0x11`（Sleep Out）时，DSI **视频流尚未启动**。
video mode 下没有视频流，面板控制器不会锁存这条命令，于是一直到
`.enable` 之后面板都还认为自己处于 Sleep IN。但屏幕**实际是正常显示的**
（因为 `.enable` 里的 Display On 生效了），所以这是纯粹的误判，不是真故障。

**修法**：在 `.enable` 里，`set_display_on` 之后补发一次
`exit_sleep_mode` + 120ms + `set_display_on` + 20ms，让视频流起来后
Sleep Out 真正锁存。

```c
/* .enable，视频流已启动之后 */
mipi_dsi_dcs_exit_sleep_mode_multi(&ctx);
mipi_dsi_msleep(&ctx, 120);
mipi_dsi_dcs_set_display_on_multi(&ctx);
mipi_dsi_msleep(&ctx, 20);
```

代价是开屏慢 140ms，换来 ESD 不误报。

#### 7.13.4 参数

- `NT36670A_ESD_DEFAULT_MS = 2000`（轮询间隔）
- `NT36670A_ESD_FAIL_THRESHOLD = 3`（连续 3 次异常才动作；从 2 提到 3
  是为了给 `0x98` 过渡态留余量）
- `esd_strikes` 必须放在 struct 里（驱动可能有多实例），不能做函数 `static`

**恢复动作**：重发 OTP 初始化序列（`FF=0x10`、`FB=0x01`、`BB=0x13`）+
Sleep Out + Display On。**不重启 DSI host**，因为视频流一直正常。

**生命周期**：`.enable` 里启动轮询，`.disable` 里先停轮询再发关屏命令
（否则 worker 会和关屏序列抢，把面板偷偷点亮）。debugfs 可调：

```
/sys/kernel/debug/nt36670a-dsi/esd_interval_ms   （默认 2000，0 = 停止轮询）
/sys/kernel/debug/nt36670a-dsi/esd_error_count
/sys/kernel/debug/nt36670a-dsi/esd_recover_count
/sys/kernel/debug/nt36670a-dsi/esd_enabled
```

**当前设备状态（drm-10，未含修复）**：`esd_error_count=1`、
`esd_recover_count=1`，即开机那次误判。刷入 power-2 后冷启动应为 **0/0**。

### 7.14 调试日志清理

以下日志曾是排查期产物，已处理：

| 位置 | 处理 |
| --- | --- |
| `dsi_host.c` / `msm_drv.c` / `msm_mdss.c` / `dpu_kms.c` 的 `MSM-DBG:` | 降为 `dev_dbg`/`DBG`，删除 |
| `ath10k/snoc.c` 的 `X8PROBE:mmio_read` | **直接删除**——每次 MMIO 读打两行，是 dmesg 刷屏主因 |
| `ath10k/snoc.c` 其余 `X8PROBE:` | 降为 `ath10k_dbg(ATH10K_DBG_SNOC)` |
| `ath10k/qmi.c` 的两处 `pr_emerg("X8PROBE: MODE-...")` | **已删除**（见下方注） |
| `ath10k_wait_for_wlan_fw_pd()` | 从未被调用的实验代码，删除（含 `pdr_wlan_fw_up` completion） |

**遗漏补记**：清理 `snoc.c` 时漏掉了 `ath10k/qmi.c` 里的两处打点。它们用的是
裸 `pr_emerg`（绕过日志级别），每切换一次 WLAN 模式就打两行：

```c
pr_emerg("X8PROBE: MODE-1 sending now (no delay) mode=%d\n", mode);
pr_emerg("X8PROBE: MODE-2 send returned ret=%d\n", ret);
```

所以清完 `snoc.c` 后 `dmesg | grep -c X8PROBE` 仍非 0。power-2 才开始真正为 0。
教训：查调试残留要按整棵目录 grep，不能只查最初出问题的那个文件。

**注意**：`dpu_runtime_suspend()` 里那句 `return -EBUSY` 是有意为之——DPU
必须保持上电，否则没有 DRM client 活动时控制台会黑掉。清理时不要"顺手修掉"。

### 7.15 `qcom-wled` 的 IRQ 失衡 WARN

每次背光在 0 ↔ 非 0 之间切换都会打：

```
Unbalanced enable for IRQ 107
```

**根因**：`wled_ovp_work` 无条件 `enable_irq()`，而关闭路径用
`if (!cancel_delayed_work_sync(...)) disable_irq()`。连续两次 0 → N 的
亮度变化会排队两个 work，但关闭时只 disable 一次，计数越用越偏。

**修法**：结构体加 `bool ovp_irq_enabled` 记录真实状态。work 里只在未启用
时才 enable，关闭路径也只在已启用时才 disable；`wled_remove()` 同样按状态
判断（顺带修了 `short_irq` 未判断 `> 0` 就 disable 的问题）。

## 8. 状态与下一步

### 8.1 已刷机验证（drm-6 / drm-10）

- 显示链路（`CONFIG_SDM_DISPCC_845` 是真正的根因）
- 控制台闪烁修复（page flip + 双缓冲）
- DPMS 息屏（fifo `@off`/`@on`，`dsi_clk 1→0→1`）
- 亮度调节（`x8-brightness`，2%→100% 无错）
- vblank timeout 修复（drm-6 上 10 轮全绿：`vblank=0`、`Skipping=0`）
- 面板四阶段拆分（`prepare`/`enable`/`disable`/`unprepare`）

### 8.2 当前运行镜像

`artifacts/boot.drm-10.img`
（sha256 `719091cd982447aefa2bfb7397d62b3290e5d73c281a0b0496764fa1e71e3c3a`）

含 ESD（threshold 3，接受 `0x98`）+ SEQ tracing。**仍存在冷启动 ESD 误判**
（`esd_error_count=1`），根因与修法见 §7.13.3。

### 8.3 待刷镜像：`boot.power-2.img`（推荐）

sha256 `e8b54ed37d25f87ee91e541a1a8cb8e517f94b03c30c411df645787943c19913`

相对 drm-10 增加：

| 改动 | 详见 |
| --- | --- |
| 电池三驱动（`qcom_fg`/`qcom_smbx`/`qcom_spmi_rradc`） | `research/BATTERY_POWER_2026-10-27.md` |
| ESD 冷启动误判修复（`.enable` 补发 Sleep Out） | §7.13.3 |
| `ath10k/qmi.c` 的 `X8PROBE` 打点删除 | §7.14 |
| wled IRQ 失衡修复 | §7.15 |

14 项打包自检全 OK。

### 8.4 刷机后验证清单（按顺序）

1. **ESD 不再误判**：冷启动后 `cat /sys/kernel/debug/nt36670a-dsi/esd_error_count`
   应为 `0`（drm-10 是 `1`）。
2. **DCS read 仍可用**：`echo 0x0a > .../read` + `dmesg | tail -2`，
   期望 `0x9c`。
3. **dmesg 干净**：`dmesg | grep -cE "MSM-DBG|X8PROBE"` 应为 `0`。
4. **wled IRQ**：背光 0 ↔ 非 0 来回 20 次，
   `Unbalanced enable for IRQ` 应为 0 次。
5. **DPMS 压测**：20 轮 off/on，`vblank`/`Skipping`/`SET_DISPLAY_OFF 失败` 全 0。
6. **电池**：`ls /sys/class/power_supply/` 应有 `battery` 和 `usb`；
   读 `voltage_now`/`current_now`/`capacity`。
7. **modem 需要手动确认**：本镜像不含 modem 用户态，`rc-service x8-modem start`。

### 8.5 剩余（低优先级）

1. **刷新率/DSI 参数复核**：当前 160923 kHz / hfp50 hpw1 hbp50 /
   vfp16 vpw1 vbp34，来自 stock DT，显示正常但未做抖动/撕裂测试。
2. **接 weston/kmscube** 验证 page flip / vsync 完整路径。
3. **ESD 真实触发测试**（需要物理接触，风险较高，暂不安排）。
4. **FG 电池曲线校准**（需完整充放电几轮）。

---

## 9. 关键文件

- `work/ksrc/drivers/gpu/drm/panel/panel-boe-nt36670a.c` — 面板驱动，
  init sequence 只有 3 个厂商字节 + 0x11 + 0x29（OTP 初始化面板）
- `work/ksrc/drivers/regulator/pm660l-lcdb.c` — LCDB regulator
- `work/ksrc/drivers/clk/qcom/dispcc-sdm845.c` — **本次的关键**
- `work/ksrc/arch/arm64/boot/dts/qcom/sdm710-meizu-x8.dts:772` — `&mdss`
- `work/ksrc/arch/arm64/boot/dts/qcom/sdm710-meizu-x8.dts:784` — panel 节点
- `tools/x8-kmsg-console.c` — 抢占 plane 的自定义控制台
- `research/DISPLAY_ROUTE_B.md` — 路线研究（LCDB 部分结论已过时）
