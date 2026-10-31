# GPU 滚动掉帧定位与 GTK4 GSK 修复 — 2026-10-31

## 结论

- Adreno 615 硬件/驱动正常，滚动掉帧**不是 GPU 算力或频率不足**。
- 掉帧来自两处：
  1. GTK4 应用（`gnome-control-center` 46.4 等）被
     `/etc/tinydm.d/env-wayland.d/50-gsk-cairo.sh` 强制
     `GSK_RENDERER=cairo`，走 CPU 软件渲染；
  2. 当时运行的 maincdc3 内核没有 cpufreq，CPU 频率不随负载调整
     （已切到 cpufreq 内核，见 `docs/CPUFREQ_2026-10-30.md`）。
- 已改用 `GSK_RENDERER=gl`（仓库 overlay
  `rootfs/overlay/etc/tinydm.d/env-wayland.d/50-gsk-gl.sh`），
  设置/Wi-Fi 面板渲染正常，会话重启后生效。

## 实机环境

- postmarketOS v24.06 rootfs，p69 ext4，`LABEL=pmOS_root`，
  UUID `9ad433f1-d3e8-40b0-9825-d8033ae9ff21`。
- 内核 `7.1.3-sdm670` #43（cpufreq）+ 修复版 initrd（见下）。
- Phosh 0.39 / phoc 0.39（GTK3），gnome-control-center 46.4（GTK4）。
- GPU revision 615（`06010500`），freedreno `FD615`；
  `5000000.gpu` devfreq 180/267/355/430/504 MHz，
  governor `simple_ondemand`，`polling_interval=50ms`。

## GPU 基线实测

全屏 `es2gears_wayland -geometry 1080x2220`，连续 12 秒：

| governor | FPS | GPU 频率采样（约 13s） |
|---|---|---|
| `simple_ondemand`（默认） | 60.29 / 60.10 | 180M×55, 267M×54, 430M×1 |
| `userspace` 锁 504 MHz | 60.21 / 60.40 | 504M×110 |

默认 governor 下 GPU 主要跑 267 MHz 即可满 60 FPS；锁 504 MHz 无提升。
因此不需要提高 GPU `min_freq` 或常驻高频。`5000000.gpu` 没有
`upthreshold`/`sampling_rate` 属性，调优空间主要在 CPU 与渲染器侧。

复测命令：

```sh
export WAYLAND_DISPLAY=wayland-0 XDG_RUNTIME_DIR=/run/user/10000
es2gears_wayland -geometry 1080x2220
# 锁频对照（root）：
echo userspace > /sys/class/devfreq/5000000.gpu/governor
echo 504000000 > /sys/class/devfreq/5000000.gpu/min_freq
echo 504000000 > /sys/class/devfreq/5000000.gpu/max_freq
# 恢复：
echo simple_ondemand > /sys/class/devfreq/5000000.gpu/governor
echo 180000000 > /sys/class/devfreq/5000000.gpu/min_freq
```

## GSK cairo → gl

设备上原文件：

```sh
# /etc/tinydm.d/env-wayland.d/50-gsk-cairo.sh
export GSK_RENDERER=cairo
```

替换为：

```sh
# /etc/tinydm.d/env-wayland.d/50-gsk-gl.sh
export GSK_RENDERER=gl
```

重启会话必须显式杀掉旧 compositor（只 `rc-service tinydm restart` 不够，
旧 phoc 不退出、新环境变量不会生效）：

```sh
sudo killall -9 phoc phosh gnome-session-binary gnome-control-center
sudo rc-service tinydm restart
# 验证（两处都应为 gl）：
tr '\0' '\n' < /proc/$(pgrep -n phoc)/environ | grep GSK_RENDERER
tr '\0' '\n' < /proc/$(pgrep -n phosh)/environ | grep GSK_RENDERER
```

验证：GL 下设置主界面截图与 cairo 版本逐像素仅差状态栏时钟；Wi-Fi 面板
在 GL 下截图渲染正常，无花屏/黑块，GNOME 设置可正常打开。原 cairo 文件
备份在设备 `/home/user/gsk-cairo.env.bak-20261031`。

## cpufreq 镜像（v24.06 恢复后）

- `release/boot.cpufreq-2.img`（sha256
  `a2b210a3d382154ca9820a6f5ed1f88bf02502c1445143dcf97a96a7c28aebb6`，
  24,772,608 B）：#43 内核（15,451,509 B）+ 修复版 initrd（8,910,657 B）。
  **当前实机运行镜像**。
- `release/boot.maincdc3-fixed.img`（sha256
  `db2f92c162aeb15c56f69341a34be6bb049cd95881e0516de8a89f04e06bf6d1`，
  23,687,168 B）：maincdc3 内核 + 同款修复 initrd，无 cpufreq 回退镜像。
- 修复版 initrd 相对原 maincdc3 initrd 的改动：
  - `x8_force_mmc`：等待 `mmcblk0/1`，超时后 unbind/bind `7c4000.mmc`
    （`sdhci_msm`）强制探测；
  - `mount_root_partition` 后校验 `/sysroot/sbin/init`，失败则重复
    unbind/bind + 重新挂载（最多 8 次）。
  用于 #43 内核偶发 eMMC 晚探测。
- cmdline UUID 说明：cpufreq-2 / maincdc3-fixed 的 cmdline 是旧值
  `9ad433f1-43e0-40b0-9825-d0033ae9ff21`；p69 实际 UUID 是
  `9ad433f1-d3e8-40b0-9825-d8033ae9ff21`。`find_root_partition()` 在
  `blkid --uuid` 查不到时回退 `pmOS_root` label，实机挂载正常。
  `boot.cpufreq-1.img`（cmdline d3e8，原 initrd）仍是命令行走真实 UUID
  的干净版本。

## 触摸与 WiFi 备注

- 本轮 cpufreq 启动 `nt36672a-ts` 正常：`i2c-gpio` 的 `i2c-0`，地址
  `0x01`，`event2`，Phosh 通过 libinput 正常接管。
- 同一天早些时候一次 #43 启动曾无触摸并伴随 `15000000.iommu` faults，
  重启后未复现（本轮触摸正常、无 fault）。若再现，可加开机检测
  `event2` 不存在时 unbind/bind 触摸 i2c 客户端的重试服务。
- WiFi 保持同步版 `x8wifi`。异步/后台化版本曾在 maincdc3 启动时触发
  panic → 900E，已回滚，勿再用。

## 复现 / 回滚

- 安装 GSK 配置：

  ```sh
  sudo install -Dm644 rootfs/overlay/etc/tinydm.d/env-wayland.d/50-gsk-gl.sh \
      /etc/tinydm.d/env-wayland.d/50-gsk-gl.sh
  ```

  然后按上面的会话重启步骤生效。
- 回滚 cairo：恢复设备上的
  `/home/user/gsk-cairo.env.bak-20261031` 后重启会话。
- 回滚内核：刷 `release/boot.cpufreq-1.img`（d3e8，原 initrd）或
  `release/boot.maincdc3.img`；刷机用 `scripts/fbflash.py` 或 fastboot。
