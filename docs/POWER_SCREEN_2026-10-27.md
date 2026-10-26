# 电源键 + 息屏背光控制（2026-10-27）

本文件记录一次内核配置改动与一个用户态 daemon 的完整过程，包括
**一次失败的系统睡眠尝试**（s2idle 变砖，只能强制断电）。

---

## 1. 结论摘要

| 项 | 结果 |
|---|---|
| `CONFIG_INPUT_PM8941_PWRKEY` | `not set` → **`=y`**（默认内建） |
| 电源键事件 | 已验证：`event0 -> pm8941_pwrkey`，`KEY_POWER` press/release |
| 电源键 wakeup 能力 | 驱动自注册为 `wakeup1` |
| 音量- | `event1 -> pm8941_resin`（原本就有） |
| 音量+ | `event3 -> gpio-keys`（原本就有） |
| 300s 空闲息屏（背光 0） | 已验证 |
| 电源键 toggle 亮/灭 | 已验证，SSH 全程不断 |
| **系统睡眠 s2idle** | **已验证会变砖（不可用），已从软件中彻底移除** |
| RTC 定时唤醒 | 不可用（`CONFIG_RTC_DRV_PM8XXX` 未启用） |

镜像：`artifacts/boot.screen-1.img`
- 16150528 B，sha256 `38333e8c50df25fe50fab15def12e4f9ab0c627df3042ecb14dc519514cd4317`
- 相对 `boot.ally-1.img` 只含一项实质改动：`CONFIG_INPUT_PM8941_PWRKEY=y`
- DTS / cmdline / initrd 均未改动
- 回滚：`artifacts/boot.ally-1.img`（sha256 `b2af9018…`）

---

## 2. 电源键：为什么之前没有事件

**根因**：`CONFIG_INPUT_PM8941_PWRKEY` 未启用。DTS 与依赖 TPD 全都已经就绪，
只差这一个开关。

已满足的依赖（无需改动）：

```
CONFIG_MFD_SPMI_PMIC=y
CONFIG_REGMAP_SPMI=y
CONFIG_INPUT_MISC=y
CONFIG_INPUT_EVDEV=y
```

DTS 侧早已配好：

- `sdm710-meizu-x8.dts:965` → `&pon_pwrkey { status = "okay"; };`
- `pm660.dtsi:56` → `pon_pwrkey: pwrkey { compatible = "qcom,pm8941-pwrkey";
  ... linux,code = <KEY_POWER>; }`（dtsi 内默认 disabled，被 board dts 打开）

**注意**：`gpio-keys` 只有 `KEY_VOLUMEUP`（PM660L GPIO 7，active low），
**不存在独立的电源键 gpio-keys 节点**。电源键完全走 SPMI PMIC 的 PON 模块。

改动与编译：

```bash
cd work/ksrc
sudo env PATH=/usr/lib/llvm-15/bin:/usr/bin:/bin scripts/config -e INPUT_PM8941_PWRKEY
sudo env PATH=/usr/lib/llvm-15/bin:/usr/bin:/bin \
    make ARCH=arm64 LLVM=1 HOSTCC=gcc olddefconfig   # -> "No change to .config"
sudo env PATH=/usr/lib/llvm-15/bin:/usr/bin:/bin \
    make ARCH=arm64 LLVM=1 HOSTCC=gcc -j$(nproc) Image
```

验证内建成功（`System.map` 中出现驱动符号，且不再生成 `.ko`）：

```
$ grep pm8941_pwrkey System.map
ffff800080cdcc50 t pm8941_pwrkey_probe
ffff800080cdd1f0 t pm8941_pwrkey_remove
ffff800080cdd238 t pm8941_pwrkey_irq
$ ls drivers/input/misc/pm8941-pwrkey.ko
ls: cannot access ...: No such file or directory   # = built-in
```

刷机后设备侧实测：

```
$ for e in /sys/class/input/event*; do echo "$(basename $e) -> $(cat $e/device/name)"; done
event0 -> pm8941_pwrkey
event1 -> pm8941_resin
event2 -> nt36672a-ts
event3 -> gpio-keys

$ ls /sys/bus/platform/drivers/pm8941-pwrkey/
bind
c440000.spmi:pmic@0:pon@800:pwrkey
c440000.spmi:pmic@0:pon@800:resin
uevent
unbind

$ for w in /sys/class/wakeup/wakeup*; do echo "$(basename $w): $(cat $w/name)"; done
wakeup1: c440000.spmi:pmic@0:pon@800:pwrkey
wakeup2: mmc0
wakeup3: mmc1
```

事件抓取（阻塞式 `select`，20 秒窗口内两次按压）：

```
code=116(KEY_POWER) value=1
code=116(KEY_POWER) value=0
code=116(KEY_POWER) value=1
code=116(KEY_POWER) value=0
```

**教训**：第一次抓 `cat /dev/input/event0 > file` 得到 0 字节，不是驱动问题——
`cat` 在该环境下没有正确阻塞/刷新。改用 `open(O_RDONLY|O_NONBLOCK)` +
`select()` 立刻拿到事件。抓 evdev 必须用程序而不是 `cat`。

---

## 3. 为什么息屏必须由用户态做

这是本次最关键的结构性发现。

**显示栈是 `simple-framebuffer`，不是 DRM**：

```
$ cat /sys/class/graphics/fb0/name
simple
$ readlink -f /sys/class/graphics/fb0/device/driver
.../drivers/video/fbdev/core/... -> simple-framebuffer
$ ls /dev/dri
ls: /dev/dri: No such file or directory
```

内核配置：`CONFIG_FB_SIMPLE=y`、`CONFIG_DRM=m`、`CONFIG_DRM_MSM=m`、
`# CONFIG_DRM_SIMPLEDRM is not set`。DRM/MSM 模块从未加载（`lsmod` 只有
`qcom_pd_mapper`）。

`fb0` 来自 `/chosen/framebuffer@9c000000` 的 UEFI/LK 交接帧缓冲，1080x2220。

后果链条：

```
do_blank_screen()            drivers/tty/vt/vt.c:4664
  -> fbcon_blank()           drivers/video/fbdev/core/fbcon.c:2285
     -> fb_blank()           -> simple-framebuffer 的 .fb_blank 基本是空操作
        (x) drm_fb_helper_blank()      <- 走不到，因为 fb0 不是 DRM fbdev
            (x) drm_panel_disable()    <- 走不到
                (x) backlight_disable() <- 走不到
                    (x) wled_update_status() 关 LED
```

**因此内核 console blanking 在这台机器上必然表现为「背光仍亮的黑屏」**：
显存被涂黑（或不动），但不发 DSI 命令、不动 WLED。

实测确认 `/sys/class/graphics/fb0/blank` 写入 `1` 或 `0` 都返回 `EINVAL`
（simple-framebuffer 未实现该操作），只有背光节点真的有效：

```
/sys/class/backlight/backlight/brightness   # 0..4095，实测 0 与 2048 都 OK
/sys/class/backlight/backlight/max_brightness = 4095
```

参考代码位置（当前不可达，但属于正确修复方向）：

- `drivers/gpu/drm/drm_panel.c:266` `drm_panel_disable()` →
  `backlight_disable(panel->backlight)`
- `drivers/video/backlight/qcom-wled.c:432` `wled_update_status()` 用
  `backlight_get_brightness()`，blank 时返回 0 从而关 LED

**如果要走内核路径**，需要把 `CONFIG_DRM=y` + `CONFIG_DRM_MSM=y` 内建并把
DSI 面板真正跑起来（还要 `CONFIG_DRM_FBDEV_EMULATION`）。这是一条独立的大工程，
不在本次范围内。

---

## 4. `x8-screenctl` daemon

位置：`scripts/screen/x8-screenctl`（236 行，纯标准库，无第三方依赖）

### 行为

- 300 秒无活动 → 背光写 0（进程全部继续运行，SSH 不断）
- 短按电源键：
  - 屏幕亮 → 息屏
  - 屏幕灭 → 点亮（恢复进入息屏前保存的亮度）
- 「活动」= 被监听 evdev 节点上的任意 `EV_KEY`，或 `/dev/vcs` 文本快照发生变化
- 不监听触摸唤醒：触摸会重置空闲计时，但**不会**点亮已熄灭的屏幕
  （符合「只有电源键能亮屏」的要求）

### 实现要点

- evdev 直接 `struct.unpack("<llHHi")` 解析，64 位 `timeval`，24 字节/事件
- 设备按名字匹配，不按 `eventN` 编号——编号在加驱动后完全变了
  （本次从 `event0/1` 变成 `event0..3`）
- 名称读取路径是 `/sys/class/input/eventN/device/name`
  （**不是** `/sys/class/input/inputN/name`，两者编号空间不同）
- `/sys/class/graphics/fb0/blank` 的 `EINVAL` 被容忍并记录，不影响背光控制
- 监听列表：`gpio-keys`、`pm8941_pwrkey`、`pm8941_resin`、`nt36672a`、
  `BT5.2 Mouse`、`DELUX`（后两个是已配对的 BLE 鼠标/键盘）
- 掉线的 evdev 节点会被自动移除（键盘/鼠标关机会触发）

### 运行参数

```bash
X8_IDLE_SECONDS=300 /usr/local/bin/x8-screenctl   # 默认 300
```

日志写 `/var/log/x8-screenctl.log`，同时输出到 stderr。

### 实测记录

`X8_IDLE_SECONDS=6` 的加速测试（真实值为 300）：

```
started: idle=6s
screen off (saved brightness 2048)
screen on (brightness 2048)
screen off (saved brightness 2048)
screen on (brightness 2048)
screen off (saved brightness 2048)
screen on (brightness 2048)
```

来回五次切换，SSH 会话全程未中断。

---

## 5. 失败记录：s2idle 系统睡眠（重要）

### 为什么尝试

查询睡眠能力得到：

```
$ cat /sys/power/state
freeze mem
$ cat /sys/power/mem_sleep
[s2idle]
```

`CONFIG_SUSPEND=y`、`CONFIG_PM_SLEEP=y`、`CONFIG_PM_AUTOSLEEP=y`、
`CONFIG_PM_WAKELOCKS=y`、`CONFIG_ARM_PSCI_CPUIDLE=y` 都已启用。
`s2idle` 是唯一可用的睡眠模式（**没有 `deep`**，即没有真正的 SoC 深睡）。

`pm8941_pwrkey` 驱动里 `wakeup_source_default = true`
（`drivers/input/misc/pm8941-pwrkey.c:431`），因此电源键会自动注册成唤醒源，
刚上电就能在 `wakeup1` 看到它。

### 发生了什么

直接执行：

```bash
echo mem > /sys/power/state
```

结果：

1. 屏幕熄灭
2. **USB gadget（CDC NCM）消失**，`172.16.42.1` 立即不可达（`No route to host`）
3. 按电源键**未能唤醒**
4. fastboot 也不可达（USB 未重新枚举）
5. 只能**长按电源 15–20 秒强制断电**，再正常开机

也就是说设备进入了 s2idle 但**永远出不来**。

### 判断与处置

- s2idle 在这台机器上**不可用**。即使在 `wakeup1` 看到 pwrkey，
  实际的 PON IRQ 在 s2idle 期间并没有把系统拉回来；同时 USB gadget 断开
  意味着连远程诊断都做不到。
- **没有 RTC 兜底**：`/sys/class/rtc/rtc0` 根本不存在，因为
  `CONFIG_RTC_DRV_PM8XXX` 未启用（DTS 里 `pm660.dtsi:43 rtc@6000` 是存在的，
  compatible `qcom,pm8941-rtc`）。所以没有任何定时唤醒的安全网。
- 结论：**彻底移除睡眠代码**。`x8-screenctl` 现在不含任何写入
  `/sys/power/state` 的路径（文件里仅在注释中说明为何不做）。

### 如果将来要重新尝试，必须先做这些

1. 启用 `CONFIG_RTC_DRV_PM8XXX=y`，确认 `/sys/class/rtc/rtc0/wakealarm`
   出现并可用（这是唯一的安全网）
2. 确认 s2idle 期间 pwrkey 的 IRQ 是否真的被设成唤醒中断
   （检查 `/sys/class/wakeup/wakeup1/enabled`、`/proc/interrupts` 计数变化）
3. 优先保证 USB gadget 在 s2idle 中不掉线（否则无法远程恢复）
4. 在小步验证（例如先测 `freeze`、再用 RTC 30 秒后唤醒）之前，
   不要在主力设备上做
5. 需要真正的省电则要考虑 `deep`，但 mainline 在该平台上没有对应实现

---

## 6. 设备环境备忘（本次新踩到的）

- **`/dev/input/eventN` 编号不是稳定标识**。加 pwrkey 后从
  `event0=nt36672a-ts, event1=gpio-keys` 变成
  `event0=pm8941_pwrkey, event1=pm8941_resin, event2=nt36672a-ts,
  event3=gpio-keys`。任何脚本都必须按 `device/name` 匹配。
- **`cat /dev/input/eventN` 抓不到数据**（得到 0 字节）。用
  `os.open(...O_NONBLOCK)` + `select()` 才行。
- `/sys/class/graphics/fb0/blank` 对 simple-framebuffer 返回 `EINVAL`，
  不是错误配置，是驱动没实现。
- 设备无 `stdbuf`、无 `btmgmt`/`btmon`/`hciconfig`；有 `python3`、`script`。
- `pgrep -f` / `pkill -f` 会匹配到自己的 SSH 命令行导致自杀，
  用 `pgrep -x` 或带 `^` 的完整路径匹配。

---

## 7. 复现步骤（从零到可用）

```bash
# 1. 本地：改配置 + 编译
cd /home/kasumi/meizu-x8-linux/work/ksrc
sudo env PATH=/usr/lib/llvm-15/bin:/usr/bin:/bin scripts/config -e INPUT_PM8941_PWRKEY
sudo env PATH=/usr/lib/llvm-15/bin:/usr/bin:/bin make ARCH=arm64 LLVM=1 HOSTCC=gcc olddefconfig
sudo env PATH=/usr/lib/llvm-15/bin:/usr/bin:/bin make ARCH=arm64 LLVM=1 HOSTCC=gcc -j$(nproc) Image
gzip -kf -1 arch/arm64/boot/Image

# 2. 本地：打包 boot.img（14 项自检必须全 OK）
cd /home/kasumi/meizu-x8-linux
CMDLINE='console=tty0 clk_ignore_unused pd_ignore_unused panic=0 msm_rtb.filter=0x237 lpm_levels.sleep_disabled=1 swiotlb=1 cpuidle.off=1 arm_smmu.disable_bypass=0 pmos_root_uuid=9ad433f1-d3e8-40b0-9825-d8033ae9ff21 earlycon=ramcon,0x17df00000,64K console=ramcon0'
sudo scripts/build-boot-fast.sh \
    --img work/ksrc/arch/arm64/boot/Image.gz \
    --initrd /tmp/opencode/initrd-staged5.img \
    --dts work/ksrc/arch/arm64/boot/dts/qcom/sdm710-meizu-x8.dts \
    --cmdline "$CMDLINE" \
    --out artifacts/boot.screen-1.img

# 3. 设备进 fastboot 后刷入（物理操作：长按电源 15-20s，再音量下+电源）
python3 scripts/fbflash.py boot artifacts/boot.screen-1.img

# 4. 设备侧：部署 daemon
scp -o PubkeyAuthentication=no scripts/screen/x8-screenctl user@172.16.42.1:/tmp/
# 在设备上：
echo x1 | sudo -S -p '' cp /tmp/x8-screenctl /usr/local/bin/x8-screenctl
echo x1 | sudo -S -p '' chmod +x /usr/local/bin/x8-screenctl

# 5. 手动验证
echo x1 | sudo -S -p '' env X8_IDLE_SECONDS=10 /usr/local/bin/x8-screenctl
```

验证要点：

- `event0 -> pm8941_pwrkey`
- `/sys/bus/platform/drivers/pm8941-pwrkey/` 下有 `...pon@800:pwrkey`
- `/sys/class/wakeup/wakeup1/name` = `...pon@800:pwrkey`
- 按电源键后 `/var/log/x8-screenctl.log` 出现 `screen off` / `screen on` 交替
- SSH 连接全程不中断

---

## 8. 开机自启（已完成）

两个 OpenRC service 都已安装并 `rc-update add ... default`，**重启实测通过**。

### 8.1 `x8-screenctl` service

`scripts/screen/x8-screenctl.initd` → `/etc/init.d/x8-screenctl`

```
name="x8-screenctl"
command="/usr/local/bin/x8-screenctl"
command_background=true
pidfile="/run/x8-screenctl.pid"
depend() { after localmount; use dbus; }
```

```bash
rc-update add x8-screenctl default
rc-service x8-screenctl start
```

### 8.2 Bluetooth service 与 privacy 时序

`scripts/bt/bluetooth.initd` → `/etc/init.d/bluetooth`

**这是本次的关键修复。** 原 service 只有 `command=bluetoothd`，但
`hci_uart_qca` 会在内核启动时就把 `hci0` 拉起来。控制器已 up 时
`bluetoothd` 发 `SET_PRIVACY` 会被 `net/bluetooth/mgmt.c:set_privacy()`
以 `MGMT_STATUS_REJECTED (0x0b)` 拒绝，导致 privacy 能力没设置成功，
LE 对端的 RPA 无法解析，配对握手结束在 `disconnected reason 0`，
`Pairing successful` 永不出现。

所以 service 加了 `start_pre()`：

```sh
SERDEV=/sys/bus/serial/drivers/hci_uart_qca
SERDEV_DEV=serial0-0

reset_controller() {
	[ -e "$SERDEV/unbind" ] || return 0
	if [ -e "$SERDEV/$SERDEV_DEV" ]; then
		ebegin "Resetting Bluetooth controller (unbind)"
		echo "$SERDEV_DEV" > "$SERDEV/unbind"
		eend $?
		sleep 2
	fi
	ebegin "Rebinding Bluetooth controller (firmware reload)"
	echo "$SERDEV_DEV" > "$SERDEV/bind"
	eend $?
	# btqca 要下 crbtfw21.tlv + crnv21.bin，实测 ~8s
	local i=0
	while [ $i -lt 40 ]; do
		[ -e /sys/class/bluetooth/hci0 ] && break
		sleep 0.5
		i=$((i + 1))
	done
	sleep 5
}

start_pre() {
	rfkill unblock bluetooth 2>/dev/null || true
	reset_controller
}
```

`depend()` 里补了 `provide bluetooth`，`start_pre` 之前先 `rfkill unblock`
（开机时 `hci0` 常常是 soft-blocked）。

副作用（正面的）：unbind/bind 会让 `btqca` 重新下载固件，这同时清掉了
「LE scan enabled」残留状态。若用户态扫描进程被 `kill -9`，控制器会停在
「正在扫描」，下一次 `StartDiscovery` 返回 `MGMT_STATUS_BUSY (0x0a)`，
`bluetoothctl` 只显示无意义的 `InProgress`。reset 是唯一清它的办法。

### 8.3 重启实测

```
$ uptime
0 min

$ ps -A | grep -E "supervise-daemon bluetooth|/usr/lib/bluetooth/bluetoothd"
7103 root  supervise-daemon bluetooth --start --pidfile /run/bluetoothd.pid ...
7104 root  /usr/lib/bluetooth/bluetoothd

$ ps -A | grep x8-screenctl
7505 root  python3 /usr/local/bin/x8-screenctl

$ bluetoothctl show
Controller 5C:E0:C4:02:6C:D8 (public)
	Powered: yes
```

daemon 日志（`1970-01-01` 时间戳 = 开机时 RTC 尚未同步）：

```
08:00:41 watched event0..3 (pwrkey/resin/ts/gpio-keys), started: idle=300s
08:00:47 watching /dev/input/event4 (BT5.2 Mouse)
08:00:47 watching /dev/input/event5 (BT5.2 Mouse Keyboard)
```

**鼠标在开机 6 秒后自动重连成功**，无需人工干预。
`bluetoothctl devices` 里 4 条配对记录（3 个鼠标地址 + 1 个键盘）都保留。

---

## 9. 尚未完成

- **亮度可调**：目前固定保存/恢复 `2048`，没有接用户选择的亮度值
- **`CONFIG_RTC_DRV_PM8XXX`** 仍为 `not set`，RTC 与定时唤醒不可用
- **`wled_ovp_work` 的 `Unbalanced enable for IRQ 107` WARN**：
  每次背光在 0/非0 之间切换都会触发一次。原因是
  `drivers/video/backlight/qcom-wled.c:300 wled_module_enable()` 里
  `schedule_delayed_work(&wled->ovp_work, HZ/100)` 与
  `cancel_delayed_work_sync()` 的配对有竞态：work 被重复调度时会
  `enable_irq()` 两次。**功能无影响**（IRQ 仍可用），但会往 dmesg
  写一条 WARN。属上游驱动缺陷，未修。
- 旧的 `/root/bt/bt-up.sh` + `btattach-qca.py` 是 **`hci_uart_qca` 之前的
  遗留方案**（手动 btattach + 硬编码 `BT_BDADDR=00:07:64:21:90:39`），
  已被 DTS `local-bd-address` + 内核驱动取代，`21-bt.start.disabled`
  保持禁用状态即可，不要启用。

