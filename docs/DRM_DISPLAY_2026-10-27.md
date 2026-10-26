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

### 7.6 `dsi_cmds2buf_tx` DMA 超时（一次）

关屏路径上抓到一条：

```
dsi_cmds2buf_tx: cmd dma tx failed, type=0x5, data0=0x28, len=4, ret=-110
```

`0x28` 是 DCS Set Display Off，`-110` 是 ETIMEDOUT。发生在
`nt36670a_off()`。仅一次、且是关闭方向，不影响点亮。若后续出现
开屏方向（`0x11`/`0x29`）超时，则需查 DSI 的 DMA 与 IOMMU 映射。

### 7.7 `/sys/class/drm/card0-DSI-1/dpms` 是只读的

```
-r--r--r-- 1 root root 4096 ... dpms
```

即使 root 也无法写入，因为 connector 被 fbcon 占用。要改必须有
别的 DRM client（如 weston/modetest）接管，或先解绑 fbcon：

```sh
echo 0 > /sys/class/vtconsole/vtcon1/bind
```

---

## 8. 下一步

1. **停用 `x8-kmsg-console`**，让 fbcon 独占 DRM，避免双写冲突
2. **验证彩色输出正确性**：用 XR24 写入纯红/绿/蓝，确认 RGB 通道
   顺序没有颠倒（写入 `00 00 ff ff` 应显示红色）
3. **接上 weston 或 kmscube**，验证 page flip / vsync 路径
4. **息屏逻辑要改**：`x8-screenctl` 现在只写背光，DRM 有了之后
   应该走 `DPMS off`（真正的面板下电）+ 背光，才是完整息屏
5. **ESD 恢复**：读 0x0A 期望 0x9C，掉线时重新初始化
6. **刷新率/DSI 参数复核**：当前 160923 kHz / hfp50 hpw1 hbp50 /
   vfp16 vpw1 vbp34，来自 stock DT，显示正常但未做抖动/撕裂测试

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
