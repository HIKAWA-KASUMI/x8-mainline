# Meizu X8 (m1852) — mainline Linux bring-up

Meizu X8 (m1852, Qualcomm SDM710/Snapdragon 710) 的 mainline Linux 移植工作记录。

目前在这棵 7.1.3-sdm670 树上**实测可用**的子系统：

| 子系统 | 状态 | 说明 |
|---|---|---|
| 启动 / rootfs | 可用 | eMMC p69, ext4, OpenRC |
| USB NCM + SSH + telnet | 可用 | `172.16.42.1` |
| **WiFi (WCN3990 / ath10k)** | **冷启动全自动** | wlan0 → DHCP → 联网，无需人工 |
| modem remoteproc (MSS) | 可用 | `remoteproc0` running |
| **显示 (DPU/DSI)** | **可用** | `/dev/dri/card0`, `fb0=msmdrmfb`, 1080x2220@60 |
| 触摸 (novatek nt36672a) | **内建** | `event2`, 多点，开机即用 |
| 蓝牙 (WCN3990) | **内建 + 开机自启** | `hci0`, BLE HID 鼠标/键盘已验证 |
| 电源键 / 音量键 | **内建** | `pm8941_pwrkey` + `pm8941_resin` + `gpio-keys` |
| 息屏（DPMS + 背光） | **开机自启** | `x8-screenctl` service，300s；off=背光0+DPMS off，on=DPMS on+背光恢复 |
| 亮度调节 | **可用** | `x8-brightness [N\|+N\|-N\|on\|off\|save]`，0–100%，持久化 |
| 温度 / PMIC ADC | 可用 | thermal + spmi-adc |
| **CPU 调频 (cpufreq)** | **可用** | `qcom-cpufreq-hw` + `schedutil`：小核 300M–1.7088GHz（9 OPP）、大核 300M–2.208GHz（13 OPP，SDM710 gold），OSM L3 带宽投票；负载实测 1.21→1.71GHz / 1.54→2.21GHz。镜像 `release/boot.cpufreq-2.img`（v24.06 恢复版，修复 initrd；cmdline UUID 见 docs）与 `boot.cpufreq-1.img`，见 `docs/CPUFREQ_2026-10-30.md`、`docs/GPU_SCROLL_GSK_2026-10-31.md` |
| **SIM + LTE + 短信接收** | **可用** | `x8-modem` 开机自启；ModemManager + Chatty 实时收信；注册 LTE MCC 460/MNC 1（UNICOM）。`x8-sms` 已停用/不在 default，仅保留为手动 UIM 诊断；详见 `docs/MODEM_SMS_2026-10-31.md` |
| **GPU (Adreno 615)** | **可用** | freedreno `FD615`；kmscube 1080x2220@60fps 连续 60 秒无 hangcheck；固件已内嵌 `boot.gpu-4.img`（1.7s 就绪）。debugfs `gpu` 转储在恢复失败态会崩 → 已加 `kernel/patches/21/22`（msm_gem dma-sgt 校验，最坏降级为跳过 unmap+报错），归档镜像 `release/boot.gpu-guard.img`；GTK4 的 GSK 已从 cairo 切到 gl（cairo 软渲染会导致设置类应用滚动掉帧；GPU 实测 267MHz 即可 1080x2220@60），见 `docs/GPU_SCROLL_GSK_2026-10-31.md` |
| IPA | 可用 | 开机 probe 成功（`boot.gpu-4.img` 内嵌固件）；rmnet 数据路径未验证 |
| 电池 / 充电 | **基础可用** | 插拔检测/充电（SDP 470mA）/放电（-380mA）/FG 电压电流温度实测正常；容量模型未校准、SMB1355 快充未启用、UPower 未接，见 `docs/BATTERY_VERIFY_2026-10-29.md` |
| **音频（扬声器/听筒/麦克风）** | **可用** | 内置 codec 已切到 mainline msm8916-wcd 栈（PM660L ADC→PDM→LPASS，镜像 `boot.maincdc3.img`）：麦克风声学环回实测录到 1kHz（peak 1490，`Analog ADC1 Volume=8`）；扬声器（TFA9874，SEC MI2S）出声且无杂音（用户实测）；听筒路由 `Analog RDAC2 MUX=RX1`/`Analog EAR_S` 已通（耳听确认待补）。旧 vendor codec 栈缺 PDM RX 采集路径导致录音全零，已弃用。见 `docs/AUDIO_MIC_BRINGUP_2026-10-28.md`、`docs/TFA_SPEAKER_2026-10-29.md` |

以下仍未打通，原因见文末「未完成」：
**系统睡眠（s2idle 会变砖）**、数据/通话（QMI WDS/Voice 服务已枚举，
用户态未接）。

### 尚未测试（截至 2026-10-29 晚）

本次会话验证过的：麦克风采集（扬声器 1kHz 声学环回，peak 1490）、扬声器（TFA）正常、
GPS LOC 引擎 ON + NMEA/位置数据流（室内无 fix）、PON 重置原因读取（自重启为 PS_HOLD，
非欠压）、PMIC PON 狗硬复位配置（驱动源码核实）。

以下**仍未实测**，不要当作已验证：

| 项目 | 说明 |
| --- | --- |
| GPS 室外 fix | 只在室内验证了无 fix 数据流（GGA 空、GSA=1、GSV 空）；真实经纬度、精度、可见星数、冷启动时长（预计 1–3 分钟）、连续跟踪均未测 |
| 听筒主观出声 | mainline codec 栈下路由已配、aplay RC=0，但**没有耳听确认**（vendor 栈时代听筒已确认过） |
| 耳机 / 3.5mm | HPHL/HPHR 输出、插拔检测（MBHC）、耳机麦 AMIC2 未测 |
| 副麦 / 通话质量 | AMIC3、实际语音录音质量未测（只测了 1kHz 环回） |
| TFA 寄存器 | 播放中 0x10/0x11（AREF/CLKS/PLL）状态未读 |
| 音频自重启复现 | 2026-10-29 15:04 自重启（PS_HOLD 硬复位）的触发源未查明，未复现 |
| AGPS / XTRA | 时间注入、XTRA/预测轨道注入均未实现（libqmi 1.34 无对应命令行） |
| GPS 消费端 | NMEA 尚未接到 gpsd/geoclue（目前 x8-gps 直接打印） |
| 长时间稳定性 | 音频/GPS 连续长跑未测 |

### SIM / modem 要点

modem 固件启动后默认处于 DMS `shutting-down`：**此时 UIM 可用（能读卡），
但 NAS 永远不注册**。必须显式切 online，并且**必须 pin 到 LTE**——留自动
模式会在首次注册后约 3 秒回翻全制式，把射频链卡死到重启为止。

```sh
qmicli -d qrtr://0 --dms-set-operating-mode=online
qmicli -d qrtr://0 --nas-set-system-selection-preference="lte"
qmicli -d qrtr://0 --uim-get-card-status
qmicli -d qrtr://0 --nas-get-serving-system
```

依赖 Alpine 包 `qmi-utils` + `qrtr`。内核侧无需改动（QRTR/GLINK 已内建）。

**短信**：当前收信路径是 **ModemManager 1.22 + Chatty**。MM 会设置 WMS
`New MT Message Indicator`，新短信经 `Event Report` 实时进入 Chatty 本地库；
随后 Chatty/MM 消费并删除 modem 副本，所以事后 `mmcli --messaging-list-sms`
和 UIM `EF_SMS` 为空是正常的。

`tools/x8-sms.c` 仅保留为手动 UIM 诊断：它没有发送 `Set Event Report`，
不能作为实时收信判断；服务默认已停用（`rc-service x8-sms status` 应为
stopped，不在 default runlevel）。需要 headless 收信时再修它。

早期“不要装 ModemManager”的结论已作废（MM 1.22 实测可用）；MM 会把
class 0/1 路由设回 nv，但这不影响 Chatty，只影响 x8-sms 的 UIM 路径。

详见 `docs/MODEM_SMS_2026-10-31.md` 与 `docs/MODEM_SIM_2026-10-27.md`。

```
$ cat /sys/class/remoteproc/remoteproc0/state
running
$ ls /sys/class/net/
lo  usb0  wlan0
$ ip addr show wlan0 | grep 'inet '
inet 192.168.7.105/24
$ nmcli dev status | grep wifi
wlan0  wifi  connected  <SSID>
$ ping -c2 1.1.1.1
2 packets transmitted, 2 received, 0% packet loss
```

---

## 仓库用途

这个仓库的目的很直接：**如果本机构建环境丢失，可以从这里完整重建设备。**

四层内容：

1. **源码补丁**（`kernel/patches/`）— 26 个 patch，覆盖设备树、ath10k WiFi、
   QMI/SCM/SMMU、显示与触摸所需的一切内核侧改动
2. **完整配置**（`kernel/config/x8-full.config`）— 8499 行内核 `.config`，
   WiFi/BT/触摸/电源键全内建（`=y`），显示走 `simple-framebuffer`
3. **initrd 与 rootfs 服务**（`initrd/`, `rootfs/overlay/`）— 固件 staging 与开机自启
4. **用户态工具**（`scripts/`）— 构建/刷机脚本、蓝牙配对助手、
   `scripts/screen/x8-screenctl`（空闲息屏 + 电源键切换背光）、
   `scripts/reboot-fastboot.c`（RESTART2 一键进 LK fastboot，免按键）

文档：
- `docs/FINAL_ARCHIVE.md` — WiFi 攻关的每个根因，共 51 节
- `docs/DISPLAY_TOUCH_2026-10-27.md` — 显示暗区修复 + 触摸实测
- `docs/BUILD_FORM_UNCHANGED.md` — 内建配置的不变量清单
- `docs/POWER_SCREEN_2026-10-27.md` — 电源键 + 息屏，含 s2idle 失败记录
- `docs/MODEM_SIM_2026-10-27.md` — modem 自启、SIM/LTE、短信接收与解码
- `docs/MODEM_SMS_2026-10-31.md` — SIM 感叹号/短信收信排查：MM+Chatty 链路、x8-sms 停用、SMSC 时间戳异常
- `docs/BATTERY_VERIFY_2026-10-29.md` — 电池/充电实测：插拔、充放电电流、FG 容量模型问题
- `docs/GPU_ADRENO_615_2026-10-27.md` — GPU 打通、长跑验收、debugfs 陷阱
- `docs/GPU_STATE_DUMP_CRASH_OFFLINE_2026-10-28.md` — debugfs gpu 转储崩溃离线分析、guard 补丁与实测
- `docs/TFA_SPEAKER_2026-10-29.md` — TFA9874 扬声器：真容器、amixer oops 修复、SEC MI2S 链路、keeper 超时根因（已出声）
- `docs/AUDIO_MIC_BRINGUP_2026-10-28.md` — 麦克风 bring-up：vendor 栈缺 PDM RX 的根因、切 mainline msm8916-wcd codec（USID3 节点/ahbix/assigned rate）、声学环回实测
- `docs/GPS_LOC_2026-10-29.md` — GPS 实测：QMI LOC over QRTR 打通、follow-nmea 触发 900e、PMIC 看门狗自救方案
- `docs/SENSOR_MAINLINE_2026-10-29.md` — 传感器 mainline 路线：ADSP SSC over QRTR + hexagonrpcd + ssc-qrtr 工具
- `docs/VENUS_MAINLINE_2026-10-30.md` — Venus 硬解/硬编：固件 staging、v4l2 回环、stock 固件 EOS quirk（0xdeadb000）、并发会话修复（补丁 26）与 MPEG2 OPB 特例（补丁 24）
- `docs/CPUFREQ_2026-10-30.md` — CPU 调频：qcom-cpufreq-hw + schedutil、OSM L3 投票、负载实测与大核 LMH 说明
- `docs/GPU_SCROLL_GSK_2026-10-31.md` — GPU 60fps 基线（es2gears）、GTK4 滚动掉帧根因（GSK cairo→gl）、cpufreq-2 修复 initrd 与触摸偶发说明
- `docs/TODO_2026-10-30.md` — 小尾巴与后续调优清单（MPEG2 Q08C、WCD 配置残留、CPU 基准、温控/功耗等）

> 注：部分早期文档引用了本地未入库的 `research/` 目录；本仓库只保留
> `docs/` 下的正式记录。

---

## 硬件

| 项 | 值 |
|---|---|
| 设备 | Meizu X8 (m1852) |
| SoC | Qualcomm SDM710 (Snapdragon 710) |
| WiFi/BT | WCN3990 (ath10k_snoc) |
| Modem | MSS @ `4080000.remoteproc` |
| eMMC | 58.2 GiB, 69 分区 |
| rootfs | ext4, `UUID=9ad433f1-d3e8-40b0-9825-d8033ae9ff21` (p69) |
| 固件分区 | vfat, `LABEL=modem` (p21) |
| 屏幕 | 1080x2220, BOE NT36670A, DSI |
| 触摸 | Novatek NT36672A, i2c-gpio (SCL=GPIO7, SDA=GPIO6, addr 0x01) |

---

## 快速构建

### 0. 依赖

```bash
# Debian/Ubuntu
sudo apt install build-essential bc bison flex libssl-dev libelf-dev \
                 device-tree-compiler cpio gzip python3 \
                 clang-15 lld-15 llvm-15
```

### 1. 取上游内核

```bash
git clone https://gitlab.com/sdm670-mainline/linux.git
cd linux
git checkout sdm670-v7.1.3
git checkout -b x8
```

### 2. 应用补丁

```bash
cd /path/to/this/repo
for p in kernel/patches/*.patch; do
    patch -d /path/to/linux -p1 < "$p"
done
```

> 已验证：从干净的 `sdm670-v7.1.3` 应用 26 个 patch 后，与开发者工作树**逐字节一致**。

### 3. 配置

```bash
cp kernel/config/x8-full.config /path/to/linux/.config
cd /path/to/linux
make ARCH=arm64 LLVM=1 olddefconfig      # 必须跑，确认无回退
```

**关键配置检查**（缺一不可）：

```bash
grep -E '^CONFIG_(QCOM_Q6V5_MSS|RPMSG_QCOM_GLINK_SMEM|QRTR|QRTR_SMD|QCOM_SYSMON|QCOM_COMMON|RESET_QCOM_PDC|RESET_QCOM_AOSS|CFG80211|MAC80211|RFKILL|ATH10K|ATH10K_SNOC)=y$' .config
```

全部必须是 `=y`。任何一项变成 `m` 都会导致 WiFi 失败（见下方「坑」）。

### 4. 编译

```bash
make ARCH=arm64 LLVM=1 HOSTCC=gcc -j$(nproc) Image
make ARCH=arm64 LLVM=1 HOSTCC=gcc qcom/sdm710-meizu-x8.dtb
gzip -kf -1 arch/arm64/boot/Image
```

显示、触摸、背光、蓝牙**全部内建**（`=y`），不再需要 `make modules`。
WiFi 也是内建。`simple-framebuffer` 保留作为 DRM 失败时的兜底，实际运行
中 fb0 已由 `msmdrmfb` 接管。

**DRM 的关键依赖**：`CONFIG_SDM_DISPCC_845=y`。dispcc 是 mdss 的
power-domain 和 clock provider，它若是 `=m` 且从未加载，mdss 的 probe
会静默 defer，平台设备根本不会被创建，而且**不留任何 dmesg 错误**。
排查时直接看 `/sys/bus/platform/devices/ae00000.display-subsystem`
是否存在。

### 5. 打包 boot.img

```bash
./scripts/build-boot-fast.sh \
  --img arch/arm64/boot/Image.gz \
  --dts arch/arm64/boot/dts/qcom/sdm710-meizu-x8.dts \
  --initrd /path/to/this/repo/initrd/initrd-wifi3.img \
  --cmdline "console=tty0 clk_ignore_unused pd_ignore_unused panic=0 \
msm_rtb.filter=0x237 lpm_levels.sleep_disabled=1 swiotlb=1 cpuidle.off=1 \
arm_smmu.disable_bypass=0 \
pmos_root_uuid=9ad433f1-d3e8-40b0-9825-d8033ae9ff21 \
earlycon=ramcon,0x17df00000,64K console=ramcon0" \
  --out boot.img
```

> `--dts` 必须显式传工作树里的 `.dts`。`build-boot-fast.sh` 的默认路径指向
> 一份更旧的副本，不传会打包出落后的 DTB。

`scripts/build.sh` 把上面 4–5 步串起来，并额外产出一个可直接上机的模块包：

```bash
./scripts/build.sh /path/to/linux out/
# out/boot.img
# out/display-touch-modules.tar.gz
```

### 6. 刷入

```bash
# 音量下 + 电源 ~10s 进入 fastboot（屏幕显示 "any key to shutdown" 是正常的）
python3 scripts/fbflash.py boot boot.img
```

---

## 关键改动说明

### 内核源码（`kernel/patches/`）

| Patch | 内容 |
|---|---|
| `01-sdm710-meizu-x8.dts` | 设备树主文件：memory 六段硬编码、USB iommus、MSS 固件名、**触摸屏（SCL/SDA/地址/极性）**、面板与 LCDB、simpledrm 的 fb_mem 保留区 |
| `02-sdm670.dtsi` | SoC 级 DTS：WiFi 节点 iommus 与 MSA 内存 |
| `03-snoc.c` / `04-snoc.h` | **ath10k WCN3990 平台数据（WiFi 核心）** |
| `05-qmi.c` / `06-qmi.h` | **ath10k QMI 通信（WiFi 核心）** |
| `07-qmi_interface.c` | QMI 接口修正 |
| `08-gpi.c` | GENI I2C 修复（触摸屏必需） |
| `09-qcom_scm.c` | SCM 调用修正（MSA 属主变更） |
| `10-arm-smmu.c` / `11-arm-smmu-qcom.c` | SMMU 修正 |
| `12-ramcon.c` | RAM console（早期启动调试通道） |
| `13-msm-poweroff.c` | 关机/重启 |
| `14`–`17` | msm DRM/DSI/DPU（当前未启用，保留存档） |
| `18-panel-boe-nt36670a.c` | 面板驱动（BOE NT36670A） |
| `19-simpledrm.c` | simpledrm 驱动改名，DRM 起来后由 `msmdrmfb` 接管 |
| `20-Makefile` | clang 自动变量初始化参数兼容 |

### initrd（`initrd/init`）

`initrd/init` 是打过补丁的完整脚本，`initrd/initrd-wifi3.img` 是预构建产物。
重建方式（用上游 stock initrd 作为底）：

```bash
./scripts/build-initrd.sh /path/to/stock-initrd.img
```

原 postmarketOS initrd 的三处必要修改：

1. **mmcblk 编号动态发现** — eMMC 可能是 `mmcblk0` 也可能是 `mmcblk1`，
   全部改用 `blkid --uuid` / `blkid -t LABEL=modem`；同时删除了一段
   等待 `/dev/mmcblk1` 的**无出口死循环**
2. **roofs 分区** — 用 `pmos_root_uuid` 而非硬编码 p61/p69
3. **固件 staging** — 挂载 modem 分区并把 258 个 blob 链接到
   `/lib/firmware/qcom/sdm710/m1852/`，`modem.mbn -> modem.mdt`

> initrd **不**启动 rmtfs 或 MSS。所有运行时服务归 rootfs 管，
> 避免 switch_root 后孤儿进程占住 QRTR socket。

### rootfs 服务（`rootfs/overlay/`）

| 文件 | 安装到 | 作用 |
|---|---|---|
| `init.d-rmtfs` | `/etc/init.d/rmtfs` | OpenRC 托管 rmtfs，`before x8wifi` |
| `rmtfs-start.sh` | `/usr/local/bin/rmtfs-start.sh` | 挂载固件分区并 exec rmtfs |
| `init.d-x8wifi` | `/etc/init.d/x8wifi` | `need rmtfs`，启动 MSS |
| `x8wifi-up.sh` | `/usr/local/bin/x8wifi-up.sh` | 幂等 bringup：挂固件 → 等 QRTR → 起 MSS → 等 wlan0 |
| `init.d-bluetooth` | `/etc/init.d/bluetooth` | 启动 `bluetoothd`；`start_pre()` 先 unbind/bind 复位控制器 |
| `init.d-x8-screenctl` | `/etc/init.d/x8-screenctl` | 空闲息屏 + 电源键切换背光 |
| `x8-screenctl` | `/usr/local/bin/x8-screenctl` | 上述 service 的 Python daemon |
| `fstab` | `/etc/fstab` | 块设备路径挂载 `/persist`、`/vendor`（ro；两者 UUID 与其他分区冲突） |
| `init.d-hexagonrpcd` | `/etc/init.d/hexagonrpcd` | OpenRC 托管 hexagonrpcd（SSC 文件服务；`start_pre` bind `/persist/sensors`） |
| `etc/tinydm.d/env-wayland.d/50-gsk-gl.sh` | `/etc/tinydm.d/env-wayland.d/50-gsk-gl.sh` | GTK4 走 GL 渲染（cairo 软渲染会掉帧） |

安装：

```bash
sudo install -m 755 rootfs/overlay/init.d-rmtfs    /etc/init.d/rmtfs
sudo install -m 755 rootfs/overlay/rmtfs-start.sh  /usr/local/bin/rmtfs-start.sh
sudo install -m 755 rootfs/overlay/init.d-x8wifi   /etc/init.d/x8wifi
sudo install -m 755 rootfs/overlay/x8wifi-up.sh    /usr/local/bin/x8wifi-up.sh
sudo install -m 755 rootfs/overlay/init.d-bluetooth /etc/init.d/bluetooth
sudo install -m 755 rootfs/overlay/init.d-x8-screenctl /etc/init.d/x8-screenctl
sudo install -m 755 rootfs/overlay/x8-screenctl    /usr/local/bin/x8-screenctl
sudo install -m 644 rootfs/overlay/fstab           /etc/fstab
sudo install -m 755 rootfs/overlay/init.d-hexagonrpcd /etc/init.d/hexagonrpcd
sudo install -Dm644 rootfs/overlay/etc/tinydm.d/env-wayland.d/50-gsk-gl.sh /etc/tinydm.d/env-wayland.d/50-gsk-gl.sh
sudo install -m 755 tools/ssc-qrtr.py              /usr/local/bin/ssc-qrtr.py
sudo rc-update add rmtfs default
sudo rc-update add x8wifi default
sudo rc-update add bluetooth default
sudo rc-update add x8-screenctl default
```

> **`init.d-bluetooth` 的 `start_pre()` 不能删。** 内核的 `hci_uart_qca`
> 一定会在用户态启动前把 `hci0` 拉起来；控制器已 up 时 `bluetoothd` 的
> `SET_PRIVACY` 会被内核以 `MGMT_STATUS_REJECTED` 拒绝，导致 BLE 配对
> 永远停在 `disconnected reason 0`。unbind/bind 让控制器回到 down 并重新
> 下载固件，是唯一可靠的修复。详见 `docs/BT_HID_PAIRING_2026-10-27.md`。

---

## 显示与触摸

**2026-10-27 起这两项已内建（`=y`），开机即用，无需加载任何模块。**

历史说明：早期版本里它们是模块，需要手动 `insmod`。现在
`CONFIG_TOUCHSCREEN_NOVATEK_NVT_TS=y`、`CONFIG_BACKLIGHT_QCOM_WLED=y`，
触摸在开机后自动 probe 成 `/dev/input/eventN`，背光在
`/sys/class/backlight/backlight/`（4095 级）。

内置的 `simplefb` 先接管 bootloader 留下的 splash 帧缓冲，DRM probe
成功后由 `msmdrmfb` 接管（`/sys/class/graphics/fb0/name` 会变成
`msmdrmfb`）。

### 显示链路状态（2026-10-27 打通）

```
$ ls /dev/dri/
card0  renderD128
$ cat /sys/class/graphics/fb0/name
msmdrmfb
$ cat /sys/class/drm/card0-DSI-1/status
connected
$ cat /sys/kernel/debug/clk/dsi0_phy_pll_out_dsiclk/clk_rate
160922998
```

面板：BOE NT36670A，4 lane，video mode，1080x2220@60
（clock 160923 kHz，hfp50/hpw1/hbp50，vfp16/vpw1/vbp34）。
初始化序列烧在面板 OTP 里，host 只发 3 个厂商字节 + DCS
Sleep Out/Display On。

**注意 fb0 的 stride 是 4352，不是 1080×4=4320**（多 32 字节对齐填充）。
按 `width*4` 连续写入会导致每行错位、整屏斜切。像素格式 XR24，
字节序 B,G,R,X。

### 背光：右下角暗区的根因

`qcom,enabled-strings` 是 **0-based**（binding 原文 "numbered from 0 to 3"）。
写成 `<1 2 3>` 会让驱动 `wled4_sink_config()` 算出
`sink_en = BIT(5)|BIT(6)|BIT(7)` —— **串 0 的 sink 从未使能**，
那一串 LED 不亮，它负责的区域就偏暗；串 3 在 PM660L 上不存在，
但 `max_string_count=4` 所以驱动静默接受、不报错。
原厂 DT 是 `qcom,led-strings-list = [00 01 02]`，正确写法 **`<0 1 2>`**。

### 触摸实测（2026-10-27，内核 7.1.3-sdm670）

| 指标 | 数值 |
|---|---|
| 同时触点 | **5 点**（5 个独立 slot + 7 个 tracking ID，无丢点串号） |
| 芯片容量 | `MAX_TOUCH = 0x0a = 10`（参数块 byte 9），驱动按 10 slot 初始化 |
| 扫描周期 p50 | **8.34–8.39 ms** |
| 扫描周期 p99 | **8.59–8.65 ms**（抖动仅 0.3 ms） |
| 等效扫描率 | **118 Hz**（active mode） |
| `TRACKING_ID` → 首帧 `SYN_REPORT` | **0.00 ms** ⇒ 驱动层零额外延迟 |

**用户可感知延迟上限 = 一个扫描周期 ≈ 8.4 ms**，是 NT36672A 的硬件扫描率，
与内核/驱动无关。对照 60 Hz 屏幕帧间隔 16.7 ms，触摸比刷新快一倍。

注意：本驱动**不上报 `ABS_MT_PRESSURE`**，依赖压力的应用拿不到压感。

测试脚本在 `modules/display-touch/touch-helpers/`（纯标准库 Python）。
**必须用阻塞式 `os.open()`** —— 芯片只在 `input_dev->open()` 回调
（`nvt_ts_start`：使能 regulator + 释放复位）之后才开始上报，
用 `O_NONBLOCK` 或 IRQ 计数为 0 时先查这一点。

完整的显示/触摸攻坚记录见 `docs/DISPLAY_TOUCH_2026-10-27.md`。

预构建包在 `modules/display-touch/`：

```bash
# 设备上执行（/tmp 空间有限时用 tmpfs）
mkdir -p /mnt/mods && mount -t tmpfs -o size=250M tmpfs /mnt/mods
tar xzf simplefb-modules.tar.gz -C /mnt/mods
sh /mnt/mods/load-simpledrm.sh /mnt/mods
```

期望结果：

```bash
ls /sys/class/drm/          # card0
dmesg | grep simpledrm      # Initialized simpledrm 1.0.0
cat /proc/bus/input/devices # nt36672a-ts, event1
```

weston（需 `user` 在 `seat` 组）：

```bash
export XDG_RUNTIME_DIR=/tmp/xdg && mkdir -p $XDG_RUNTIME_DIR && chmod 700 $XDG_RUNTIME_DIR
weston --backend=drm --renderer=pixman --shell=kiosk --socket=wl-kiosk
```

### 为什么不用 msm 显示栈

`msm`（MDSS/DPU/DSI）probe 全部成功，但约 1 秒后 SoC **静默硬复位**，
没有 oops、没有 panic 记录（`panic=0` 下 WDT 也没留下日志）。给
mdss/dpu/dsi 的 `runtime_suspend` 返回 `-EBUSY` 规避 genpd 掉电无效，
崩溃点只是漂移到 dsi suspend 之后，说明不是 GDSC 掉电单一原因。
在拿到显示 SMMU/TZ 的直接证据前，`msm` 路线搁置存档。

### simpledrm 的三个前置条件（缺一不可）

1. `/memory` **不得**覆盖 splash 区 `0x9c000000..0x9e400000`，
   否则 `ioremap` 返回 `-12`（内核拒绝映射 System RAM）。
   DTS 里第 5 段已截到 `0x9c000000` 为止。
2. 必须有 `fb_mem` 的 `no-map` 保留区（`0x9c000000/0x2400000`）。
3. simpledrm 的 platform driver 名必须与 fbdev 的 `simplefb` **不同**，
   否则报 `Driver 'simple-framebuffer' is already registered`。
   这就是 patch 19 把 `.name` 改成 `"simpledrm"` 的原因
   （`of_match` 仍按 `compatible` 匹配，不影响绑定）。

### 触摸的三处叠加错误

排查顺序即修复顺序，每一处单独都足以让 probe 失败（`-6`，i2c 无 ACK）：

| # | 错误 | 正确值 |
|---|---|---|
| 1 | reset 极性写成 `GPIO_ACTIVE_HIGH` | **`GPIO_ACTIVE_LOW`**（驱动把值 1 当"处于复位"，与厂商驱动语义相反） |
| 2 | 从机地址 `<0x62>` | **`<0x01>`**（0x62 是厂商命令地址，芯片在这条总线上应 0x01） |
| 3 | `scl=GPIO6, sda=GPIO7` | **`scl=GPIO7, sda=GPIO6`**（厂商 qup9 实际 SDA 在低脚） |

修复后 `nt36672a-ts` 正常注册。早期实测 17011 个事件、8 指同时、覆盖全屏；
2026-10-27 复测确认 5 点同时（受手指数限制），芯片自报容量 10 点。


---

## 十一个坑

按发现顺序，每一个都曾让 WiFi 完全不可用。

| # | 症状 | 根因 | 修复 |
|---|---|---|---|
| 1 | USB gadget 死 | `usb_1_dwc3` 缺 `iommus` | DTS 加 `<&apps_smmu 0x740 0x0>` |
| 2 | initrd 挂载失败 | 等 `mmcblk0`，实际 `mmcblk1` | 改用 UUID |
| 3 | rootfs 找不到 | 分区 p61 → p69 | `pmos_root_uuid` |
| 4 | `qmi handle init failed` | 缺 QRTR | `QRTR=y` `QRTR_SMD=y` |
| 5 | MSS 只能是模块 | Kconfig 隐藏依赖 | `RPMSG_QCOM_GLINK_SMEM=y` |
| 6 | `request_firmware` 失败 | DTS 要 `modem.mbn`，实际是 split | 改名 `modem.mdt` |
| 7 | 固件 404 | `/lib/firmware/...` 是悬空链接 | 挂载 modem 分区并重建链接 |
| 8 | MSS `-EPROBE_DEFER` | PDC reset provider 是 `m` | `RESET_QCOM_PDC=y` |
| 9 | 卡在 initrd | **eMMC 编号不固定** + 死循环 | 全部动态发现 |
| 10 | `Unknown symbol` | ath10k 模块与内核不匹配 | `ATH10K=y` 全家内建 |
| 11 | `Address in use` | initrd 与 rootfs 争夺 rmtfs | 单一所有权：只由 rootfs 管 |

### 三条可复用经验

1. **内建 consumer 的所有 DT provider 必须也内建**
   模块能靠用户态重试，内建驱动 `-EPROBE_DEFER` 后就永远不 probe 了。
2. **绝不硬编码 mmcblk 编号**
   一律 `blkid --uuid` / `blkid -t LABEL=`。
3. **WiFi 驱动链整体内建**
   `CFG80211` / `MAC80211` / `ATH10K` / `ATH10K_SNOC` 全部 `=y`，
   彻底消除模块与内核的版本漂移。

---

## 目录

```
kernel/patches/     26 个内核源码 patch（可重放，已验证逐字节一致）
kernel/config/      x8-full.config（8502 行完整配置）
initrd/init         打补丁的 initrd 主脚本（源码）
initrd/init_functions.sh  postmarketOS initrd 函数库（源码）
initrd/*.img        预构建 initrd
rootfs/overlay/     OpenRC 服务与 bringup 脚本（源码）
modules/display-touch/  显示 + 触摸的预构建 .ko 与加载脚本
modules/venus/      Venus 解码/编码的预构建 .ko 与加载脚本
scripts/            构建、刷机、调试工具
release/            预构建 boot.img + 校验和
docs/               WiFi 完整攻关档案（51 节）
```

---

## 未完成

以下子系统在 mainline 上**不可用**，记录原因以免重复劳动：

| 子系统 | 状态 | 已确认的事实 |
|---|---|---|
| 数据连接 / 通话 | ❌ 用户态未接 | IPA/rmnet 驱动已就绪；QMI WDS/Voice 服务已枚举 |
| 电池 / 充电 | ⚠️ 基础可用 | 插拔/充放电/FG 实测通过；容量模型未校准（3050mAh 初始猜测），SMB1355 并联快充未接 |
| 系统睡眠 (s2idle) | ❌ 会变砖 | 写入 `mem` 后设备失联，只能断电 |
| Venus 视频 | ✅ 硬解/硬编（MPEG2 限 Q08C） | `/dev/video0` 解码 H264/VP8/VP9/HEVC/MPEG2，`/dev/video1` 编码 NV12→H264/VP8/HEVC；H.264 60 帧往返、VP9/VP8/HEVC 实测通过。编+解并发会话已修复（补丁 26）。stock `VIDEO.VE.5.0-00073` 不认 NULL EOS 地址（补丁 24/25，0xdeadb000），MPEG2 不支持 OPB，只能单输出 Q08C（补丁 24；GStreamer 标准 NV12 路径不可用）。开机 `/etc/local.d/16-x8-venus.start` 自动加载。见 `docs/VENUS_MAINLINE_2026-10-30.md` |
| GPS（GNSS, QMI LOC） | ⚠️ 引擎/数据流已通，室外 fix 待测 | 新增 `x8-gps`（`tools/x8-gps.c`，已装 `/usr/local/bin`）：补齐 stock HAL 的 LOC 初始化（periodic + intermediate report + 全事件掩码）。实测引擎 `ON`、NMEA 流（GGA/RMC/GSA/VTG…）与周期位置指示正常；室内无星（GSV 空、GSA 无 fix、坐标为 modem 占位值）。PMIC PON 狗（硬复位）可做 900e 自救。见 `docs/GPS_LOC_2026-10-29.md` |
| 传感器（ADSP SSC） | ⚠️ 7/9 可用 | ADSP SNS over QRTR（svc 0x190）：registry 1 uid；accel/gyro/mag/hall/orient/pedometer/sensor_temperature 取数实测通过（accel z≈9.79 m/s² @10Hz）。**proximity / ambient_light 使能会使 ADSP 崩溃（prox 已致一次 900e）**，vendor config/socinfo 服务补全后重试仍崩，已永久禁用；AP 侧 SX9310@0x28 无 ACK（未贴片或需 vendor 私有使能）。hexagonrpcd 开机自启，依赖 `/persist` 早挂载（fstab 用 PARTUUID 避开 UUID 冲突与 mmcblk 枚举漂移）。libssc/ssccli 可用。无 pressure/温湿度。见 `docs/SENSOR_MAINLINE_2026-10-29.md` |
| 相机 / 指纹 | ❌ 无驱动 | mainline 无对应驱动或不适用 |

> 显示、蓝牙、GPU、IPA 已从本表移出——均在当前镜像实测可用，见上方状态表。

> 蓝牙的 `900e` 是 Qualcomm ramdump 模式。该平台 **warm reset 不保持 DDR**
> （XBL 重训 DRAM），因此 pstore/ramoops 在本机物理失效，崩溃日志无法取回。
> 只能靠隔离实验（逐级加载、DTB 里单独 disable 节点）定位。
>
> **900e 自救（prepared，未上机验证）**：内核已加 `CONFIG_PM8916_WATCHDOG` + DTS
> `&pon { watchdog { ... } }`（PM660 PON 看门狗，寄存器块与 pm8916 相同），构建出
> `artifacts/boot.wdt.img`。用户态武装后，即使 modem/ADSP 崩溃把整机带进 900e，
> PMIC 也会到点复位整机 → 自动回到已刷 boot。见 `docs/GPS_LOC_2026-10-29.md` §3。

---

## 调试通道

设备启动后有两个通道：

- **SSH**：`ssh user@172.16.42.1`（密码见本地私密记录，不在仓库保存）— rootfs 起来后可用
- **Telnet**：`telnet 172.16.42.1` — initrd 阶段即可用，root shell

刷机工具 `scripts/fbflash.py` 实现了裸 fastboot 协议（不依赖 android-tools）：

```bash
python3 scripts/fbflash.py boot boot.img
```

> ⚠️ **不要用 `fastboot oem edl`。** 返回 OKAY 后设备会从 USB 消失，
> 必须长按电源 10s 才能恢复。

> 主机侧 USB 网卡名每次枚举都会变，但设备 IP 固定 `172.16.42.1`，
> 主机侧配 `172.16.42.2/24` 即可。

---

## 研究文档

`docs/FINAL_ARCHIVE.md` 是完整攻关档案（51 节）：从 MSS 启动失败一路到冷启动
自动联网，包含每个根因的现场证据、内核日志、源码位置和修复验证。

---

## 许可

内核 patch 遵循上游 GPL-2.0。本仓库文档为研究记录，可自由参考。
