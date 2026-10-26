# 显示暗区修复 + 触摸多点/延迟实测（2026-10-27）

主线内核 `7.1.3-sdm670`，设备 Meizu X8 / m1852 / SDM710。
本文记录两件事：屏幕右下角暗区的**根因与修复**，以及触摸屏的
**多点触控 + 延迟**实测数据。

一句话结论：
**暗区 = WLED 背光串索引写错（0-based 写成 1-based），改 `<1 2 3>` → `<0 1 2>` 修复；
触摸 10 点容量实测 5 点全通，扫描率 118 Hz / 周期 8.4 ms，驱动层零额外延迟。**

---

## 1. 显示：右下角暗区

### 1.1 现象

屏幕右下角一块区域比周围明显偏暗，不是坏点，不随内容变化。

### 1.2 排查路径（结论在 1.3，过程价值在于排除法）

先确认是哪一层的问题：

| 层 | 观察 | 结论 |
|---|---|---|
| 面板初始化 | cmdline 里有 LK 注入的 `msm_drm.dsi_display0=dsi_boe_nt36670a_fhd_video_display:` | 屏幕点亮仍由 LK 完成，mainline 不负责面板 init |
| 显示控制器 | `/sys/class/graphics/fb0/name = simple`，无 `/sys/class/drm/` | 只有 simplefb，纯软件 framebuffer |
| 背光 | `/sys/class/backlight/backlight/` 的 `device` 指向 `c440000.spmi:pmic@3:leds@d800` | **WLED 驱动在工作**，不是 generic 背光 |

关键发现：背光**不是** simplefb 的 generic 驱动，而是 mainline `qcom-wled` 通过
PM660L 的 WLED 外设直接控制，`max_brightness = 4095`（12-bit type-4）。

于是问题锁定在 WLED 的**多串 LED 配置**。

### 1.3 根因

对照原厂 DT（`research/dts-extracted/m1852-stock.dts`，pm660l SID3 `qcom,leds@d800`）：

```
stock:  qcom,led-strings-list = [00 01 02]     ← 0, 1, 2（三串全用）
ours:   qcom,enabled-strings  = <1 2 3>        ← 1, 2, 3（错）
```

`qcom,enabled-strings` 是 **0-based** 索引。binding 原文
（`Documentation/devicetree/bindings/leds/backlight/qcom-wled.yaml`）：

> Array of the WLED strings **numbered from 0 to 3**.

驱动侧验证（`drivers/video/backlight/qcom-wled.c`）：

```c
/* :998-1006, wled4_sink_config() */
for (i = 0; i < wled->cfg.num_strings; i++) {
        j = wled->cfg.enabled_strings[i];
        temp = j + WLED4_SINK_REG_CURR_SINK_SHFT;   /* SHFT = 4 */
        sink_en |= 1 << temp;
}
```

所以 `<1 2 3>` 产生 `sink_en = BIT(5)|BIT(6)|BIT(7)`：

- **串 0 的 sink 从未被使能** → 那一串 LED 不亮 → 它负责的屏幕区域偏暗
- 串 3 在 PM660L 上不存在（`max_string_count = 4` 所以驱动不报错，静默接受）

这是典型的"不会报错的错配置"。驱动把 `<1 2 3>` 当作合法索引接受，
只会在成片上表现为亮度不均。

### 1.4 修复

`work/ksrc/arch/arm64/boot/dts/qcom/sdm710-meizu-x8.dts`：

```dts
&pm660l_wled {
-       qcom,enabled-strings = <1 2 3>;
+       qcom,enabled-strings = <0 1 2>;
        status = "okay";
};
```

同时把原厂其余 WLED 参数补进注释（这些值都等于驱动的内置默认值，所以不显式写）：

| 参数 | 原厂值 | 驱动默认 |
|---|---|---|
| `vref-uv` | 0x1f20c (127.5 mV) | 同 |
| `ovp-mv` | 0x73a0 (29.6 V) | 同 |
| `ilim-ma` | 0x3ca (970 mA) | 同 |
| `switch-freq-khz` | 0x320 (800 kHz) | 同 |
| `mod-freq-khz` | 0x2580 (9.6 MHz) | 同 |
| `hyb-thres` | 0x271 (625) | 同 |
| `fs-curr-ua` | 0x4e20 (20 mA) | 同 |
| `dim-mode` | "hybrid" | 同 |

### 1.5 验证

设备端读 DT：

```
/sys/.../leds@d800/qcom,enabled-strings → 0, 1, 2   (大端 u32)
```

纯白填充 framebuffer 后目视确认右下角暗区消失。

**副作用排除**：纯白测试时左下角发现一个 8×16 黑块，
经 `/dev/vcs1` 与控制台列数（135 列 × 8 px）比对，确认是
`meizu-x8 login: ` 之后的 **fbcon 文本光标**，不是坏点，也不是显示缺陷。

纯白 framebuffer 填充脚本（`/tmp` 级工具，可直接复用）：

```python
import mmap, os
W, H = 1080, 2220
size = W * 4 * H
fd = os.open("/dev/fb0", os.O_RDWR)
m = mmap.mmap(fd, size, mmap.MAP_SHARED, mmap.PROT_READ | mmap.PROT_WRITE)
m[:] = b"\xff" * size
m.flush()
m.close(); os.close(fd)
```

（fb0 是 32bpp、stride 4320、1080×2220。填充后可用同样的 mmap 读回，
逐像素扫描非白点来定位任何显示异常。）

### 1.6 教训

1. **0-based / 1-based 的 DT 属性必须查 binding 原文**，不能靠命名习惯猜。
2. **越界的串索引不会报错**，因为 `max_string_count=4` 而 PM660L 实配 3 串。
   驱动的校验范围是硬件最大能力，不是本板实际接线。
3. 排查时先用 `/sys/class/backlight/*/device` 确认**背光归谁管**，
   能一步区分"面板问题"和"背光问题"。本例背光是 WLED，不是 generic。

---

## 2. 触摸：多点与延迟

### 2.1 硬件与配置（已知事实，来自 2026-10-21 归档）

- 芯片 Novatek **NT36672A**，i2c 地址 **0x01**（app 固件寄存器区；
  0x62 是 vendor 命令地址，不是数据地址）
- INT = TLMM 125，`IRQ_TYPE_EDGE_FALLING`
- RESET = TLMM 99，**`GPIO_ACTIVE_LOW`**
- 总线 i2c-gpio：SCL=GPIO7、SDA=GPIO6（顺序不能反，反了无 ACK）
- 供电 `vcc = lcdb_lab`、`iovcc = vreg_l11a_1p8`
- 驱动 `novatek-nvt-ts`，`CONFIG_TOUCHSCREEN_NOVATEK_NVT_TS=m`

probe 从芯片读到的参数块：

```
05 fa 12 24 04 38 08 ac 0e 0a 00 01 01 01 08
                  ^^^^^ ^^^^^    ^^
                  W=1080 H=2220 MAX_TOUCH=0x0a=10   CHIP_ID=0x08 (NT36672A)
```

**芯片自报 10 点容量。**

### 2.2 驱动行为要点

`drivers/input/touchscreen/novatek-nvt-ts.c`：

```c
/* :195-270 probe */
input->open  = nvt_ts_start;   /* enable regulators + release reset */
input->close = nvt_ts_stop;    /* assert reset + disable regulators */

/* :301-303 */
input_mt_init_slots(input, data->max_touches, INPUT_MT_DIRECT | INPUT_MT_DROP_UNUSED);
```

**关键**：芯片只在 input 设备被 `open()` 后才出复位开始上报。
不打开的 fd 拿不到任何事件（IRQ 计数保持 0）。
测试工具必须用**阻塞式 `os.open()`**（`O_RDONLY` 不带 `O_NONBLOCK`），
否则 `nvt_ts_start` 的 regulator/reset 序列不会生效。

实测佐证：
```
打开前: 139: 0  ... nt36672a-ts
打开后: 139: 1  ... nt36672a-ts   ← nvt_ts_start 已跑
持续触摸: 139: 2744 ...           ← 中断正常
```

### 2.3 事件能力

```
/sys/class/input/inputN/capabilities/abs = 0x260800000000003
```

解析后置位的是：

| bit | 常数 |
|---|---|
| 0 | `ABS_X` |
| 1 | `ABS_Y` |
| 47 (0x2f) | `ABS_MT_SLOT` |
| 53 (0x35) | `ABS_MT_POSITION_X` |
| 54 (0x36) | `ABS_MT_POSITION_Y` |
| 57 (0x39) | `ABS_MT_TRACKING_ID` |

`ev = 0xb` → `EV_SYN | EV_KEY | EV_ABS`。

注意 **`ABS_MT_PRESSURE` 未上报**（bit 58 未置位）。这颗驱动不上报压力值，
对多点定位无影响，但依赖压力的应用（压感画笔、按压力度手势）拿不到数据。

### 2.4 多点实测

用原始事件抓取（`struct input_event` = `llHHi`，24 B/条）统计 slot 与 tracking ID：

| 测试 | 事件数 | 帧数 | slots | tracking IDs | 最大同时触点 | 帧间隔 p50 | p99 | 等效频率 |
|---|---|---|---|---|---|---|---|---|
| 单指画圈 | 3,721 | 751 | — | 3 | 1 | 8.39 ms | 8.60 ms | 114.9 Hz |
| 双指画圈 | 6,669 | 761 | 0,1 | 3 | 2 | 8.34 ms | 8.59 ms | 95.2 Hz |
| **五指点按** | 12,921 | 738 | **0–4** | 7 | **5** | 8.36 ms | 8.65 ms | 92.3 Hz |

**五指全部上报，5 个 slot 独立、5 个 tracking ID 并存，无丢点、无串号。**
芯片自报上限 10，驱动按 10 个 slot 初始化，本次只测到 5（受手指数量限制），
**10 点理论全部可用**。

（频率一列低于 118 Hz 是因为统计窗口里包含了手指离屏的空闲期；
活跃期真实扫描率见下。）

### 2.5 延迟实测

用内核在 `input_event` 里打的时间戳（`tv_sec`/`tv_usec`，微秒精度）：

| 指标 | 数值 |
|---|---|
| 活跃期扫描周期 p50 | **8.34–8.39 ms** |
| p95 | 8.52–8.54 ms |
| **p99** | **8.59–8.65 ms** |
| 抖动（p99 − p50） | **≈ 0.3 ms** |
| 等效扫描率（active mode） | **118 Hz** |
| `ABS_MT_TRACKING_ID` → 首帧 `SYN_REPORT` | **0.00 ms** |

**结论：驱动层没有引入任何额外延迟。**
触摸数据在中断上下文里完成解析并立即 `input_sync()`，
从"驱动收到数据"到"用户态可读"是 0 ms。

用户感受到的延迟上限 = **一个扫描周期 ≈ 8.4 ms**，
这是 NT36672A 控制器的硬件扫描率，与内核/驱动无关。

对照：60 Hz 屏幕帧间隔 16.7 ms。**触摸扫描比屏幕刷新快一倍**，
触摸不会成为显示链路的瓶颈。

### 2.6 测试工具

三个纯标准库 Python 脚本（只用 `struct`/`select`/`os`/`mmap`），
无第三方依赖，可直接在目标机跑：

- `touchtest.py <eventN> <seconds>` — 统计 slot / tracking ID / 最大触点数 / 帧间隔分位
- `touchcorners.py <eventN> <seconds>` — 记录坐标包围盒，检查四角可达性
- `touchlat.py <eventN> <seconds>` — 统计扫描周期、触点到首帧延迟、活跃期频率

**共同前提：必须阻塞式 `os.open()`**，否则 `nvt_ts_start` 不执行（见 2.2）。

坐标范围实测（手指无法精确点到物理边缘，属正常）：
X 116–990 / Y 175–2100，面板 1080×2220。

### 2.7 注意事项

1. **`vcc = lcdb_lab` 是真实依赖**：触摸模拟供电来自 LCDB 的 LAB 轨，
   而 LAB 同时是面板的 AVDD。ADC 上 `lcdb_lab` 若被拆掉，触摸立刻失效。
2. **`0-0001-iovcc` 的 use count 在 close 后归 0**。这是 `nvt_ts_stop`
   主动关的，正常。排查时看到 "iovcc = 0mV" 不代表供电缺失，
   要配合"是否有进程持有 event 节点"一起判断。
3. i2c-gpio `delay-us = 2`（≈100 kHz）**不影响延迟**，因为芯片自主上报，
   主机不做轮询读。这个速率只影响参数块读取和固件升级。

---

## 3. 当前构建形态与下一步

显示和触摸现在都是**模块态**：

```
CONFIG_TOUCHSCREEN_NOVATEK_NVT_TS=m
CONFIG_DRM_PANEL_BOE_NT36670A=m
CONFIG_BACKLIGHT_QCOM_WLED=y     ← 背光已是内建
```

BT 全链也仍是 `=m`（详见 `research/BT_BRINGUP_2026-10-26.md` §11）。

**决定：BT + 触摸一起做一次 `=y` 迁移**，一次刷机验证。
显示面板驱动（`BOE_NT36670A`）暂不动 —— 当前屏由 LK 点亮、
mainline 走 simplefb，面板驱动真正接管是后续独立课题。

迁移时必须同时成立（否则会复现历史坑）：

| 必须成对/成组 | 原因 |
|---|---|
| `HID=y` **且** `HID_GENERIC=y` | 只内建 HID 而不内建 hid-generic，HOGP 设备会挂上总线但没有 event 节点 |
| `QCOM_Q6V5_MSS` / `RPMSG_QCOM_GLINK_SMEM` / `QRTR` / `QRTR_SMD` / `QCOM_SYSMON` / `QCOM_COMMON` / `RESET_QCOM_PDC` / `RESET_QCOM_AOSS` | ath10k 整链的隐式依赖 |
| `CFG80211` / `MAC80211` / `RFKILL` / `ATH_COMMON` / `ATH10K` / `ATH10K_SNOC` | WiFi 全链 |

另外迁移后需要补两件事（与 `=y` 无关但同期做）：

1. DTS 加 `local-bd-address = [d8 6c 02 c4 e0 5c]`（`&uart6` bluetooth 节点），
   否则每次开机都要手工 MGMT `SET_PUBLIC_ADDRESS` 才能过 `HCI_UNCONFIGURED`
2. OpenRC 自启：insmod/`rfkill unblock`/`HCIDEVUP`/`bluetoothd -K -E`/agent 注册
   （`=y` 后 insmod 可去掉，其余保留）
