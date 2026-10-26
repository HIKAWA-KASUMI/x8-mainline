# BLE HID 鼠标配对失败排查（2026-10-27）

目标：让 "BT5.2 Mouse"（BLE HOGP）在 mainline `7.1.3-sdm670` + WCN3990
上完成配对、绑定、连接，并生成 `/dev/input/eventN`。

结论：**根因是 BlueZ 设置 LL Privacy 的时序条件被违反**，不是 DTS、
不是固件、不是配对方式。修好后一次配对成功，全链路 `UHID → hid-generic
→ input` 正常。

---

## 1. 最终成功状态

```
Device 13:08:AC:00:14:2B BT5.2 Mouse     # bluetoothctl devices Paired
Device 13:08:AC:00:14:2B BT5.2 Mouse     # bluetoothctl devices Connected

Name: BT5.2 Mouse
Icon: input-mouse
Paired: yes   Bonded: yes   Trusted: yes   Connected: yes
UUID: Battery Service (0000180f-...)

/sys/class/input/input2/name = BT5.2 Mouse
/sys/class/input/input3/name = BT5.2 Mouse Keyboard
input2/device/driver -> /sys/bus/hid/drivers/hid-generic
HID_ID=0005:00001235:0000AA22   HID_NAME=BT5.2 Mouse
```

`/dev/input/event2`（鼠标）、`event3`（键盘接口）均已生成；连同触摸
`event0` 与 `gpio-keys` `event1`，共 4 个 event 节点。

---

## 2. 根因：`SET_PRIVACY` 必须在设备 powered-off 时下发

`bluetoothd -d` 日志里的决定性一行：

```
src/adapter.c:set_privacy() sending set privacy command for index 1
src/adapter.c:set_privacy_complete() Successfuly set privacy for index 1
```

对比失败时的同一位置：

```
Failed to set privacy: Rejected (0x0b)
```

`0x0b` = `MGMT_STATUS_REJECTED`。内核 `net/bluetooth/mgmt.c:set_privacy()`
里只有一条路径会返回它：

```c
if (hdev_is_powered(hdev))
        return mgmt_cmd_status(sk, hdev->id, MGMT_OP_SET_PRIVACY,
                               MGMT_STATUS_REJECTED);
```

即：**控制器已上电（`HCI_UP`）时，内核拒绝任何 privacy 配置**。

BlueZ 在 adapter 初始化早期就要下发 `SET_PRIVACY`。如果此时 hci 设备
已经处于 up 状态（常见于先手动 `HCIDEVUP`、或上一轮 bluetoothd 被
`kill -9` 后留下 up 的控制器），BlueZ 就拿不到 privacy 能力，随后：

1. 主机侧不做 RPA 解析（`HCI_RPA_RESOLVING` 标志没置位）；
2. BLE 鼠标用可解析私有地址（RPA）连上来，主机识别不到这是同一个
   bond；
3. 配对握手完成后立刻断开，`bluetoothd` 侧表现为
   `disconnected with reason 0`（正常断开）或 `reason 2`（远程断开），
   而 `Pairing successful` 永远不出现。

这也解释了为什么 `bluetoothctl pair` 每次都「连上了又马上掉」——
连接本身是成功的（`type LE Public connected eir_len 31`），掉的是
后续的加密/绑定阶段。

### 复现与修复

```sh
# 让控制器处于 down 状态（unbind/bind 最可靠，比 HCIDEVDOWN 稳）
echo serial0-0 > /sys/bus/serial/drivers/hci_uart_qca/unbind
sleep 2
echo serial0-0 > /sys/bus/serial/drivers/hci_uart_qca/bind
sleep 8

# 此时再启动 bluetoothd，它会自己在上电前完成 privacy 配置
setsid /usr/lib/bluetooth/bluetoothd </dev/null >/tmp/btd.log 2>&1 &
```

验证成功与否只看一行：

```sh
grep 'set_privacy_complete' /tmp/btd.log
#   ... Successfuly set privacy for index N   <- 成功
#   Failed to set privacy: Rejected (0x0b)    <- 失败，需重新 unbind/bind
```

**注意**：`bluetoothctl power off` / `power on` 不能替代上述步骤。
power off 走的是 MGMT `SET_POWERED`，BlueZ 此时已经错过了初始化窗口，
不会重发 `SET_PRIVACY`。

---

## 3. 次级根因：控制器必须 able to send MGMT ops（`InProgress` 卡死）

排障过程中反复出现：

```
$ bluetoothctl --timeout 25 scan on
Failed to start discovery: org.bluez.Error.InProgress
$ bluetoothctl show | grep Discovering
        Discovering: no          # 自相矛盾：没在扫，却说 in progress
```

`bluetoothd -d` 揭示了真正的错误码：

```
src/adapter.c:start_discovery_complete() status 0x0a
```

`0x0a` = `MGMT_STATUS_BUSY`。**是内核 MGMT 拒绝了 start discovery**，
不是 BlueZ 自己的状态机卡住。`Discovering: no` 只是 BlueZ 回滚后的
缓存值，具有误导性。

### 为什么会 BUSY

控制器固件里残留了「正在扫描」的状态。HCI 的
`LE_Set_Scan_Enable` / `Inquiry` 状态由**控制器固件**维护，独立于
主机内核；主机进程被 `kill -9` 时来不及下发 `scan disable`，固件就
一直认为自己还在扫，于是后续所有 `START_DISCOVERY` 都返回 BUSY。

本机实测：`hci_lescan.py` 被 `kill -9`（外加一次 `timeout` 强杀）之后，
`InProgress` 就开始稳定复现；而用同样的脚本正常发
`LE Set Scan Enable = 0x00` 收尾时不会出现。

### 修复

同上的 unbind/bind，或在 USER channel 上显式关扫描再 reset：

```
LE Set Scan Enable (0x200C, params 00 00)
Inquiry Cancel      (0x0402, params 00)
Reset               (0x0C03)
```

unbind/bind 更彻底：它会重新走一遍 QCA 固件下载
（`QCA Downloading qca/crbtfw21.tlv` / `crnv21.bin`），固件内部状态
全部清零。代价是 hci 设备号会 +1（本机 `hci0` → `hci1`），
`/var/lib/bluetooth/<adapter>/` 目录名不受影响，但
`bluetoothctl` 输出的 D-Bus 路径会变成 `/org/bluez/hci1/...`。

---

## 4. 次级根因：鼠标地址在轮换，必须按名称匹配

同一只鼠标在多次扫描中出现了 6 个不同地址，全部是 `13:08:AC:00:14:xx`：

```
13:08:AC:00:14:48
13:08:AC:00:14:91
13:08:AC:00:14:C8
13:08:AC:00:14:CC
13:08:AC:00:14:D8
13:08:AC:00:14:2B   <- 最终配对成功的这个
```

这些不是 RPA（RPA 的最高两位有固定模式，且会周期性变化），而是这把
鼠标固件在**多个 public 地址之间轮换广播**。记录里 `AddressType=public`
也印证了这点。

后果：任何「先扫到地址、再拿这个地址去 pair」的流程都会随机失败，
因为配对时鼠标可能已经换成另一个地址在广播了。

正确做法：**扫描 → 按 `Name` 过滤 → 取当前时刻的地址 → 立即 pair**，
整个窗口要短（本脚本 16s 扫描 + 2s 取名，够用）。

---

## 5. 另一个坑：旧配对记录会让 bluetoothd 启动即崩

现象：

```
$ /usr/lib/bluetooth/bluetoothd -n
bluetoothd[9260]: Bluetooth management interface 1.23 initialized
bluetoothd[9260]: Failed to add device 13:08:AC:00:13:C5 (1): Busy (0x0a)
bluetoothd[9260]: Terminating
bluetoothd[9260]: Exit
```

`/var/lib/bluetooth/<adapter>/13:08:AC:00:13:C5/info` 是一条陈旧的
配对记录（注意地址是 `...13:C5`，鼠标后来的地址都在 `...14:xx`）。
BlueZ 加载失败后**整个 daemon 退出**，而不是跳过这条记录，于是
`org.bluez` 根本没注册到 D-Bus，表现为：

```
$ bluetoothctl list
（空输出）
$ dbus-send ... ListNames | grep -c bluez
0
```

处置：备份后删掉该目录即可。

```sh
mkdir -p /tmp/btbak
cp -a /var/lib/bluetooth/<adapter>/13:08:AC:00:13:C5 /tmp/btbak/
rm -rf /var/lib/bluetooth/<adapter>/13:08:AC:00:13:C5
```

顺带一提，那条旧记录里的 LTK 是 `33221166554499887722110055443366`，
最终新记录里的 LTK 也是同一个值——这是这类廉价 BLE HID 的**固定
占位密钥**，不是随机生成的真密钥。看到这个值不要以为是文件损坏。

---

## 6. 无效的排查方向（记录以免重复走）

| 尝试 | 结果 | 说明 |
|---|---|---|
| raw MGMT `START_DISCOVERY` | 全部 BUSY | 固件层扫描状态残留，MGMT 无法绕过 |
| raw HCI `LE Set Scan` | **成功**，能收到广告 | USER channel 绕过内核 MGMT，是有效的诊断手段 |
| `bluetoothctl power off/on` | 无效 | 不清固件扫描状态，也不重发 SET_PRIVACY |
| `kill -9 bluetoothd` 后重启 | 无效 | 状态在固件里，不在 daemon 里 |
| `HCI_CHANNEL_RAW` 发 HCI 命令 | `bind` 成功但 `send` EINVAL | 该 channel 未在此配置启用；USER channel 可用 |
| MGMT 包头写成 `(opcode, len+2, 0)` | `send` EINVAL | 正确是 `(opcode, index=0, len(payload))`，见下 |

### MGMT 包头正确格式

内核 `net/bluetooth/hci_sock.c` 校验：

```c
if (len != skb->len - sizeof(*hdr))
        return -EINVAL;
```

`sizeof(struct mgmt_hdr)` = 6（`opcode:2 + index:2 + len:2`），所以
`len` 字段**只算 payload**，不含头：

```python
pkt = struct.pack("<HHH", opcode, index, len(payload)) + payload
```

加 `HCI_CHANNEL_CONTROL` 时需要 `index = MGMT_INDEX_NONE (0xffff)`
绑定 + `sockaddr_hci` 必须 `_pack_=1` + 必须用 `libc.send/recv`
（Python `os.write`/`os.read` 对该 fd 返回 EINVAL）。

---

## 7. 一次成功的完整流程（可复制）

```sh
ADAPTER=5C:E0:C4:02:6C:D8
NAME="BT5.2 Mouse"

# 0) 清掉可能存在的陈旧配对记录
for d in /var/lib/bluetooth/$ADAPTER/*/; do
    grep -q "Name=$NAME" "$d/info" 2>/dev/null && rm -rf "$d"
done

# 1) 让控制器 down（这一步决定 privacy 能否设置成功）
echo serial0-0 > /sys/bus/serial/drivers/hci_uart_qca/unbind
sleep 2
echo serial0-0 > /sys/bus/serial/drivers/hci_uart_qca/bind
sleep 8

# 2) 启动 bluetoothd，确认 privacy 设置成功
setsid /usr/lib/bluetooth/bluetoothd </dev/null >/tmp/btd.log 2>&1 &
sleep 8
grep -q 'Successfuly set privacy' /tmp/btd.log || echo "!! privacy 失败，重来"

# 3) 按名称扫描并配对（用 pty 驱动，避免管道缓冲吞掉交互提示）
python3 /tmp/bt_pair3.py      # 见下方要点
```

`bt_pair3.py` 的关键点：

- 用 `pty.fork()` 起 `bluetoothctl`，不要用管道（BusyBox 无 `stdbuf`，
  管道会缓冲，导致读不到 `(yes/no)` 提示）；
- 配对前 `agent NoInputNoOutput` + `default-agent`，避免
  Numeric Comparison（`KeyboardDisplay` 会导致 `status 5 Auth Failed`）；
- 扫描结果按 **Name** 匹配，取最后一个（最新）地址；
- 出现 `(yes/no)` 时回一次 `yes`（虽然 `NoInputNoOutput` 通常不需要，
  但 BlueZ 在 autopair 插件路径下偶尔会问）；
- 用 `Pairing successful` / `Authentication Failed` / `auth failed`
  三个关键词判定终止，超时 35s。

---

## 8. 待办 / 遗留

- ~~`bluetoothd` 目前是手工 `setsid` 起的，没有 rc-service~~
  **已解决**：见第 10 节。
- ~~`Failed to set privacy` 只在「hci 已 up 时启动 bluetoothd」出现。~~
  **已实测确认**：内核的 `hci_uart_qca` 一定会在用户态启动前把 `hci0`
  拉起来，所以默认开机路径**必然踩坑**，必须显式 reset。
- 未验证：休眠唤醒后重连（`WakeAllowed=true` 已置位）。
  **注**：系统睡眠已确认不可用（s2idle 变砖），见
  `POWER_SCREEN_2026-10-27.md`，此项实际失效。
- 未验证：键盘接口（`input3`）的实际按键上报 → **已在第 9 节验证**。

---

## 9. 键盘验证（DELUX KM87 BT3）

鼠标打通后，同一条链路对 BLE HOGP 键盘同样成立，无需任何额外改动。

```
Device 3C:C0:0B:92:E7:98 DELUX KM87 BT3
	Name: DELUX KM87 BT3
	Icon: input-keyboard
	Appearance: 0x03c1
	Paired: yes  Bonded: yes  Trusted: yes  Connected: yes
	UUID: 00001812  (HID over GATT)
	UUID: 0000180f  (Battery)
	UUID: 0000ae00 / ae30 / ae40   (厂商自定义)

input4 = DELUX KM87 BT3 Keyboard
  driver -> /sys/bus/hid/drivers/hid-generic
HID_ID=0005:00001A2C:0000A031   HID_NAME=DELUX KM87 BT3
```

配对记录 `AddressType=public`、`SupportedTechnologies=LE;`，与鼠标一致。
注意 IRK `0F0E0D0C0B0A090807063CC00B92E798` 后 6 字节正好是设备
BD_ADDR，这是廉价 BLE HID 的常见做法（IRK 不随机）。LTK 与
PeripheralLTK 都是真随机值，区别于鼠标那把固定占位 LTK。

### 实测按键上报

`timeout 12 cat /dev/input/event4` 抓包，解码 24 字节 `input_event`
（`<qqHHi`）后：

```
EV_KEY(type=1): 49 events, keycodes {14,30,31,32,33,34,48,57,58}
EV_MSC(type=4): 32 events   (MSC_SCAN 硬件扫描码)
EV_LED(type=17): 3 events   (CapsLock 指示灯同步)
```

按压顺序：`Space → B×6 → Backspace → CapsLock×3 → A S D F G`，
press(1)/release(0) 全部配对，无丢键、无粘键。

结论：`HID=y` + `HID_GENERIC=y` + `UHID=y` + `BT_HIDP=y` 这组配置
同时覆盖 BLE 鼠标与 BLE 键盘，两者共存互不干扰：
`input2/3`（鼠标）+ `input4`（键盘）各自独立绑定 `hid-generic`。

---

## 10. 开机自启（OpenRC service，已完成并实测）

`scripts/bt/bluetooth.initd` → `/etc/init.d/bluetooth`，
`rc-update add bluetooth default`。

### 10.1 为什么必须 reset 控制器

内核的 `hci_uart_qca` 在板级初始化时就完成 bind 并下载固件，`hci0` 在
用户态起来之前就已经是 up 状态。而 `net/bluetooth/mgmt.c:set_privacy()`
的开头是：

```c
if (hdev_is_powered(hdev))
	return mgmt_cmd_status(cmd, index, MGMT_OP_SET_PRIVACY,
			       MGMT_STATUS_REJECTED);   /* 0x0b */
```

于是 `bluetoothd` 拿不到控制器的 privacy 能力，不做 RPA 解析，LE 对端
配对握手结束后内核打 `disconnected reason 0`，`Pairing successful`
永远不出现。

**实测确认这个推论**：不加 reset 直接启动 `bluetoothd`，
`bluetoothctl` 能 show 出控制器，但配对必失败；加了
`unbind → sleep 2 → bind → 等 hci0 → sleep 5` 之后，`bluetoothd` 日志里
立刻出现：

```
src/adapter.c:set_privacy() sending set privacy command for index 0
src/adapter.c:set_privacy() setting privacy mode 0x00 for index 0
src/adapter.c:set_privacy_complete() Successfuly set privacy for index 0
```

一次性通过。

### 10.2 `start_pre()` 的另一半收益：清掉扫描残留

若 `hci_lescan.py`/`bt_pair_by_name.py` 被 `kill -9`，控制器会停在
「LE scan enabled」。此后 `StartDiscovery` 返回 `MGMT_STATUS_BUSY (0x0a)`，
`bluetoothctl` 只显示 `InProgress`（这个提示是**假的**，真实原因得开
`-d` 才看得到）。只有控制器 reset 才能清掉——而 reset 顺带重新下载
`qca/crbtfw21.tlv` + `qca/crnv21.bin`，等于把整个控制器状态机归零。

### 10.3 完整 service 内容

```sh
#!/sbin/openrc-run
name="Bluetooth"
description="Bluetooth subsystem (WCN3990 / hci_uart_qca)"

command="/usr/lib/bluetooth/bluetoothd"
pidfile="/run/bluetoothd.pid"
command_background=true

SERDEV=/sys/bus/serial/drivers/hci_uart_qca
SERDEV_DEV=serial0-0

depend() {
	after coldplug udev-postmount
	need dbus localmount hostname
	provide bluetooth
}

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

注意 `rfkill unblock`：开机时 `hci0` 经常是 `Soft blocked: yes`
（`rfkill list` 可见），不 unblock 的话即使 privacy 设置成功也无法广播。
另外 `depend()` 里必须有 `provide bluetooth`，否则 `rfkill` service
和其他依赖方看不到它。

### 10.4 重启实测结果

```
$ uptime
0 min

$ ps -A | grep -E "supervise-daemon bluetooth|/usr/lib/bluetooth/bluetoothd"
7103 root  supervise-daemon bluetooth --start --pidfile /run/bluetoothd.pid ...
7104 root  /usr/lib/bluetooth/bluetoothd

$ bluetoothctl show
Controller 5C:E0:C4:02:6C:D8 (public)
	Name: BlueZ 5.76
	Powered: yes

$ bluetoothctl devices
Device 13:08:AC:00:14:6C BT5.2 Mouse
Device 13:08:AC:00:14:2B BT5.2 Mouse
Device 13:08:AC:00:14:C8 BT5.2 Mouse
Device 3C:C0:0B:92:E7:98 DELUX KM87 BT3
```

`x8-screenctl` 的日志显示鼠标在开机后 6 秒自动重连：

```
1970-01-01 08:00:41 watched event0..3, started: idle=300s
1970-01-01 08:00:47 watching /dev/input/event4 (BT5.2 Mouse)
1970-01-01 08:00:47 watching /dev/input/event5 (BT5.2 Mouse Keyboard)
```

（`1970` 时间戳是因为开机瞬间 RTC 还没同步，属正常现象。）

### 10.5 遗留：旧的 btattach 方案必须保持禁用

`/root/bt/bt-up.sh` + `btattach-qca.py` + `set-bdaddr*.py` 是
**`hci_uart_qca` 驱动之前的遗留方案**：手动 `btattach` 到 tty，并硬编码
`BT_BDADDR=00:07:64:21:90:39`。现在 BD_ADDR 由 DTS 的
`local-bd-address`（`[d8 6c 02 c4 e0 5c]`）提供，两者不能共存——
同时启用会让同一个控制器被 attach 两次。

`/etc/local.d/21-bt.start.disabled` 保持禁用即可，**不要**改成 `.start`。
