# Meizu X8 (m1852) — mainline Linux bring-up

Meizu X8 (m1852, Qualcomm SDM710/Snapdragon 710) 的 mainline Linux 移植工作记录，
重点是从零打通 **WCN3990 WiFi**，直到冷启动全自动联网。

> **状态：WiFi 已完全工作。** 从 fastboot 刷机到 `ping 1.1.1.1` 成功，全程无需手动干预。

```
$ cat /sys/class/remoteproc/remoteproc0/state
running
$ ls /sys/class/net/
lo  usb0  wlan0
$ ip addr show wlan0 | grep 'inet '
inet 192.168.7.105/24
$ nmcli dev status | grep wifi
wlan0  wifi  connected  PZL8
$ ping -c2 1.1.1.1
2 packets transmitted, 2 received, 0% packet loss
```

---

## 仓库用途

这个仓库的目的很直接：**如果本机构建环境丢失，可以从这里完整重建可用的 boot.img。**

因此包含三层：

1. **源码补丁**（`kernel/patches/`）— 20 个 patch，可从上游 tag 复现出完全一致的内核源码树
2. **完整配置**（`kernel/config/x8-full.config`）— 8499 行的内核 `.config`
3. **initrd 与 rootfs 服务**（`initrd/`, `rootfs/overlay/`）— 固件 staging 与开机自启逻辑

文档（`docs/FINAL_ARCHIVE.md`）记录了每个根因是怎么被发现和修复的，共 51 节。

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

> 已验证：从干净的 `sdm670-v7.1.3` 应用 20 个 patch 后，与开发者工作树**逐字节一致**。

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
| `01-sdm710-meizu-x8.dts` | 设备树：USB iommus、modem.mdt、触摸屏、面板等 |
| `02-sdm670.dtsi` | SoC 级 DTS 修正 |
| `03-snoc.c` / `04-snoc.h` | **ath10k WCN3990 平台数据（核心）** |
| `05-qmi.c` / `06-qmi.h` | **ath10k QMI 通信（核心）** |
| `07-qmi_interface.c` | QMI 接口修正 |
| `08-gpi.c` | GENI I2C 修复（触摸屏必需） |
| `09-qcom_scm.c` | SCM 调用修正 |
| `10-arm-smmu.c` / `11-arm-smmu-qcom.c` | SMMU 修正 |
| `12-ramcon.c` | RAM console（早期调试用） |
| `13-msm-poweroff.c` | 关机/重启 |
| `14`–`19` | DRM/DSI/DPU/面板（显示） |
| `20-Makefile` | 版本标识 |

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

安装：

```bash
sudo install -m 755 rootfs/overlay/init.d-rmtfs    /etc/init.d/rmtfs
sudo install -m 755 rootfs/overlay/rmtfs-start.sh  /usr/local/bin/rmtfs-start.sh
sudo install -m 755 rootfs/overlay/init.d-x8wifi   /etc/init.d/x8wifi
sudo install -m 755 rootfs/overlay/x8wifi-up.sh    /usr/local/bin/x8wifi-up.sh
sudo rc-update add rmtfs default
sudo rc-update add x8wifi default
```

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
kernel/patches/     20 个内核源码 patch（可重放，已验证逐字节一致）
kernel/config/      x8-full.config（8499 行完整配置）
initrd/init         打补丁的 initrd 主脚本（源码）
initrd/init_functions.sh  postmarketOS initrd 函数库（源码）
initrd/*.img        预构建 initrd
rootfs/overlay/     OpenRC 服务与 bringup 脚本（源码）
scripts/            构建、刷机、调试工具
release/            预构建 boot.img + 校验和
docs/               WiFi 完整攻关档案（51 节）
```

---

## 调试通道

设备启动后有两个通道：

- **SSH**：`ssh user@172.16.42.1`（密码 `x1`）— rootfs 起来后可用
- **Telnet**：`telnet 172.16.42.1` — initrd 阶段即可用，root shell

刷机工具 `scripts/fbflash.py` 实现了裸 fastboot 协议（不依赖 android-tools）：

```bash
python3 scripts/fbflash.py boot boot.img
```

> ⚠️ **不要用 `fastboot oem edl`。** 返回 OKAY 后设备会从 USB 消失，
> 必须长按电源 10s 才能恢复。

---

## 研究文档

`docs/FINAL_ARCHIVE.md` 是完整攻关档案（51 节）：从 MSS 启动失败一路到冷启动
自动联网，包含每个根因的现场证据、内核日志、源码位置和修复验证。

---

## 许可

内核 patch 遵循上游 GPL-2.0。本仓库文档为研究记录，可自由参考。
