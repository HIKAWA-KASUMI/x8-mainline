# 传感器 mainline 路线（ADSP SSC over QRTR）— 2026-10-29 准备稿

状态：**未上机验证**。用户要求 GPS 之后做传感器；GPS 会话把设备带进 900e（见
`research/GPS_LOC_2026-10-29.md`），传感器实机测试要等设备恢复。本文把链路、证据、
工具和测试顺序先定下来。

## 1. 硬件与既有结论（不再重复劳动）

- 运动/光感/距感/磁力等**全部在 ADSP 的 SSC/SNS 框架**上（不是 SLPI，SDM710 没有 SLPI；
  4.9 vendor 路线 2026-10-15 已实测 11 个传感器在线，详见 `docs/sensor-bringup.md`）。
- AP 侧可见的传感器只有 **SX9310 SAR**（i2c8 0x28，TLMM 116 中断）。我们的 DTS 已挂好
  （`proximity@28`，含 vdd/svdd 与 pinctrl）。
- vendor 路线要点（可直接复用协议）：
  - QMI 服务 **SSC = 0x190, instance 1**；Control msg 0x20，Report Large 0x21 / Small 0x22。
  - Control 输入 TLV 0x01 Data = **u16 长度前缀 + protobuf**；输出 Data 同样带 u16 前缀。
  - protobuf：`sns_client_request_msg{suid=1, msg_id=2, susp_config=3, request=4}`，
    SUID 客户端 uid = 0xABABABABABABABAB；std sensor enable 513/on-change 514/event 1025；
    SUID 512/768；proximity 769；hall 770 等。
  - **就绪探针**：`SUID("registry")` 返回 1 uid = SNS 注册表已加载；0 uid = 文件服务没喂上。
  - vendor 文件服务 = `adsprpcd sensorspd`（bionic），读 `/vendor/etc/sensors/config/*.json`
    与 `/persist/sensors/registry`（p45，只读挂载即可）。
- 本机 `--list` 实测 UID 清单见 `docs/sensor-bringup.md`（accel=ICM206XX、gyro、mag=MMC5603、
  light/prox=STK3X1X、hall=ROHM BU52053 等）。

## 2. mainline 链路

```
用户态客户端 (libssc 或 tools/ssc-qrtr.py)
   │ QMI over QRTR (AF_QIPCRTR)，NS 查 service 0x190/inst 1 → (node,port)
   ▼
ADSP firmware SSC/SNS ──(fastrpc 反向文件请求)──► hexagonrpcd（pmOS 开源替代 adsprpcd）
   │                                               ├─ /vendor/etc/sensors/config/*.json
   │                                               └─ /persist/sensors/registry
   ▼
ICM206xx / MMC5603 / STK3X1X / BU52053 ...
```

mainline 侧已具备的条件：

- ADSP 已由 `qcom_q6v5_pas` 拉起（remoteproc running）。
- `CONFIG_QRTR=y` / `QRTR_SMD=y`；`CONFIG_QCOM_FASTRPC=m`（hexagonrpcd 需要）。
- **ADSP 的 QMI 栈在 QRTR 上可达**：2026-10-29 用 `qmicli -d qrtr://1 --loc-get-engine-lock`
  得到 QMI 协议错误 (3) "Internal"（说明远端 QMI 服务在应答，只是没有 LOC 服务）——
  与 modem（qrtr://0）区分开。SSC 服务应在同一节点上经 NS 发现。
- 参考设备：`device-google-sargo`（同代 SDM670）依赖 `hexagonrpcd`，配
  `hexagonrpcd_fw_dir=/usr/share/qcom/sdm670/Google/sargo` 与
  `81-libssc-*.rules`。`hexagonrpcd` 在 Alpine/pmOS 仓库有包（sargo 直接依赖）；
  `libssc` 若仓库里没有现成包，先用我们的 `ssc-qrtr.py` 验证链路，再考虑打包。
- sargo firmware 包的做法（`firmware-google-sargo/APKBUILD` 可查）：
  - 用 `sscregistrygen -p OEM -s 336 <vendor>/etc/sensors/config <out>` 从 vendor 的
    传感器 JSON 生成注册表；
  - 装到 `<hexagonrpcd_fw_dir>/sensors/registry`（fw_dir 是 hexagonrpcd 的服务根；
    DSP 请求的 registry 就按这个布局提供，确切路径映射上机后用 hexagonrpcd 日志确认）。
  - X8 的 stock `/persist`（mmcblk0p45）里已有 Android 生成的 registry（4.9 路线
    只读挂载即让 11 个传感器就绪）——优先直接把它 bind/链接成
    `<fw_dir>/sensors/registry`，省掉 sscregistrygen；不行再从 vendor JSON 生成。

仍需解决（按顺序）：

1. **NS 查找 SSC(0x190/1) 的 node/port**（工具已写，未跑）。
2. **hexagonrpcd 的 fw_dir 内容**：需要一份 vendor 根目录树（至少
   `/vendor/etc/sensors/config/*.json`；设备上有 stock vendor 分区可挂载/复制）。
   sargo 用 firmware 包铺到 `/usr/share/qcom/...`；X8 可以把 vendor 分区只读挂到某处，
   把 `hexagonrpcd_fw_dir` 指过去。
3. **/persist 注册表**：`mmcblk0p45` 只读挂载（SNS registry 只读即可就绪）。
4. **客户端**：优先用现成 `libssc`（包）或先跑我们的 Python 工具验证链路；
   AP 侧 SX9310 走内核 iio（`sx9310` 驱动已编进内核？→ 上机 `ls /sys/bus/iio/devices` 验证；
   注意 i2c8 是 QUPv3 SE，曾有总线 hang 前科，先只 probe 不 streaming）。
5. 稳定性：SNS 是 ADSP 固件，异常同样可能 900e。**测试前先武装 PMIC 看门狗**
   （`artifacts/boot.wdt.img`，见 GPS 文档 §3）。

## 3. 工具

- `tools/ssc-qrtr.py`（新增）：`tools/ssc-probe.py` 的 QRTR 版——协议/编解码完全一致，
  只把传输从 AF_MSM_IPC 换成 AF_QIPCRTR（NS 查 0x190/1，QMI 帧不变）。
  用法：
  ```
  python3 ssc-qrtr.py --suid registry        # 就绪探针（0 uid = hexagonrpcd 没喂上）
  python3 ssc-qrtr.py --list                 # 枚举 data_type → UID
  python3 ssc-qrtr.py --accel --rate 10 --run 10
  python3 ssc-qrtr.py --node N --port P ...  # 跳过 NS，直连
  ```
  **主机侧自测已通过**（2026-10-29，QRTR loopback + `tools/ssc-qrtr-mock.py`）：
  传输、QMI 帧、protobuf 编解码、SUID 应答解析均正常；只剩真实 ADSP 行为未验证。
  上机先跑 `--suid registry`（最小风险，只读）。
- `tools/sns-proto-extract.py`：从 vendor libssc.so 提 protobuf schema（已有）。

## 4. 上机顺序（恢复设备后）

1. 长按电源恢复；确认 `uptime`、ADSP running、DNS/SSH 正常。
2. 刷 `artifacts/boot.wdt.img`（dd 到 boot 分区 + reboot），确认
   `/sys/class/watchdog/watchdog0/identity` = "QCOM PM8916 PON WDT"，做一次复位实测。
3. 武装看门狗：`/tmp/x8-wdt-pet 60 &`（守护喂狗）。
4. `python3 ssc-qrtr.py --suid registry`：预期 0 uid（无 hexagonrpcd）。若服务直接拒绝/超时，
   检查 QRTR 节点与 NS（`--node/--port` 手动指定）。
5. `apk add hexagonrpcd`；按 sargo 模式配置 fw_dir（指向 vendor 分区挂载点）+ /persist 只读挂载；
   重启 hexagonrpcd 后再探针，预期 1 uid。
6. `--list` 枚举 → `--accel --rate 10 --run 10` 验证物理量（z≈9.8）。
7. 全部通过后再考虑 libssc / iio 桥接给应用（Phosh/gnome-sensors 用 libssc）。

## 5. 风险与备注

- ADSP/SNS 操作与 GPS 一样可能触发 900e；所有会话实验都应在 PMIC 看门狗武装后进行。
- SSC 就绪依赖 vendor 配置文件；若 vendor 分区不可用，需要从备份提取
  `/vendor/etc/sensors/config`（`backup/` 里没有 userdata，但 vendor 分区在设备上）。
- `qrtr://1` 是否就是 ADSP、SSC 的 port 是多少，以 NS 查找结果为准（工具会打印）。

## 2026-10-30 进展

- **链路打通**：`fastrpc.ko`（`make M=drivers/misc` 构建，insmod →
  `/dev/fastrpc-adsp-secure`）+ `hexagonrpcd -f /dev/fastrpc-adsp-secure -d adsp -s
  -R /usr/share/qcom/meizu/x8`（`/persist/sensors` bind 过去）。registry 探针 1 uid 时
  `--list` 枚举 11 个传感器；加速度实测 z≈9.79 m/s² @9.85Hz 正常。
- **⚠ 危险教训**：ADSP remoteproc `stop`/`start` 三次里两次把整机打进 900e
  （USB `05c6:900e`，只能长按电源 15s）。`/etc/local.d/20-x8-sensors.start`
  （检测不到 registry 就重启 ADSP）已删除，**不要再加回**。
- **registry=0 的根因之一**：`/etc/fstab` 原本为空（`/persist`、`/vendor` 靠手动挂载，
  重启即失）；曾按 UUID 补条目（persist `57f8f4bc-…`、vendor `6d16bab1-…`，ro）。
  hexagonrpcd 必须在 /persist 挂好且文件服务就绪后再让 ADSP 初始化，否则 registry 不加载。
  （2026-10-30 复测：UUID 条目会挂错分区，最终改用块设备路径，见下节。）
- 已部署：`/etc/init.d/hexagonrpcd`（supervise-daemon + start_pre 挂载/insmod）；
  `fastrpc.ko` 放 `/lib/modules/7.1.3-sdm670/kernel/drivers/misc/`（depmod 报 short read，
  只能显式 insmod）。

## 2026-10-30（续）registry=0 根因修正与固化

- **复现**：重启后 `--suid registry` 又回到 0 uid，hexagonrpcd 日志报
  `Could not open /persist/sensors/registry/registry: No such file or directory`；
  此时 `/etc/fstab` 实际为空（UUID 修复未生效）。
- **真根因有两层**：
  1. **UUID 冲突**：`mmcblk0p45`（PARTLABEL=persist）与 `mmcblk0p61`
     （PARTLABEL=cache）共用同一 UUID `57f8f4bc-…`，`/dev/disk/by-uuid/…` 甚至指向
     `mmcblk0p63`。按 UUID 挂 `/persist` 会挂到 cache 分区（无 `sensors/registry`），
     registry 必然打不开。
  2. **开机竞态**：`/etc/local.d/40-sensors.start`（stock 4.9 route C 遗留：
     `/usr/local/bin/sensors-up.sh`，挂 `/persist`、`/vendor` 并起 vendor `adsprpcd`）
     在 local 服务阶段才挂分区；hexagonrpcd（`need localmount`）可能先启动，
     `start_pre` 的 `mount --bind /persist/sensors` 源尚未就绪 → 虚拟 FS 的
     `/persist/sensors/registry/registry` 打开 ENOENT。
- **修复**：
  - `/etc/fstab` 改用唯一 PARTUUID（同时绕开 UUID 冲突与 mmcblk0/1 枚举漂移）：
    `PARTUUID=a6481b45-… /persist ext4 ro`、`PARTUUID=ca398aed-… /vendor ext4 ro`。
    localmount 在 hexagonrpcd 之前挂好，`start_pre` 的 bind 源就绪。
    （曾用过 `/dev/mmcblk0p45`，但 eMMC 有时枚举成 mmcblk1，写死节点会挂载失败。）
  - 禁用 `/etc/local.d/40-sensors.start`（→ `.disabled`）并停掉 vendor `adsprpcd`；
    mainline 路线不需要 stock 4.9 的 sensorspd。
  - 固化文件：`rootfs/overlay/fstab`、`rootfs/overlay/init.d-hexagonrpcd`。
- **验证（重启后）**：日志无 registry ENOENT；`--suid registry` = 1 uid；
  `--list` 枚举 9 个传感器（accel/gyro/mag/ambient_light/proximity/hall/
  device_orient/pedometer/sensor_temperature；无 pressure/ambient_temperature/humidity）；
  `--accel --rate 10` → x≈0.11 y≈0.38 z≈9.79 m/s² @9.81Hz。
- **残留非致命日志**：`Could not open /persist/sensors/registry/sns_reg_config`、
  `/sys/devices/soc0/*`（虚拟 FS 映射缺省项），不影响 registry 与取数。
- **教训**：SNS registry 只在 ADSP 初始化时读取一次；主机端重启 hexagonrpcd
  不会重载。必须保证开机时序（/persist 早挂载 + 文件服务先就绪），
  **绝不能靠 ADSP remoteproc 重启来补救（900e）**。

### 文件名与部署

```bash
sudo install -m 644 rootfs/overlay/fstab             /etc/fstab
sudo install -m 755 rootfs/overlay/init.d-hexagonrpcd /etc/init.d/hexagonrpcd
sudo rc-update add hexagonrpcd default   # 已存在则跳过
mv /etc/local.d/40-sensors.start /etc/local.d/40-sensors.start.disabled
killall adsprpcd 2>/dev/null
```

## 2026-10-30 传感器逐项验证（7/9 通过；prox/light 致 900e）

| 传感器 | 状态 | 实测 |
|---|---|---|
| accel | ✅ | x≈0.11 y≈0.38 z≈9.79 m/s² @9.81Hz |
| gyro | ✅ | 静态 x≈-0.002 y≈0.004 z≈0.003 rad/s @9.5Hz |
| mag | ✅ | x≈65 y≈65 z≈-79（未校准）@10Hz |
| sensor_temperature | ✅ | ≈34.5 °C @1Hz |
| device_orient | ✅ | state=-1 |
| hall | ✅ | state=0 |
| pedometer | ✅ | config resp=0（静止，步数 0） |
| ambient_light | ⛔ | 使能（on-change）即整机重启 |
| proximity | ⛔ | 使能（on-change）即 ADSP 崩溃 → **05c6:900e crashdump** |
| pressure / ambient_temperature / humidity | — | registry 无 SUID（本机无此传感器） |

- **事故**：先试 `--stream ambient_light --onchange` → 设备在使能时内核挂死/重启（自动恢复）；
  再试 `--stream proximity --onchange` → 直接进 900e（USB `05c6:900e`，只能长按电源 15–20s）。
- **推测**：hexagonrpcd 虚拟 FS 只提供 `/persist/sensors/registry/registry` 一个文件，
  `/vendor/etc/sensors/config` 为空目录、无 `/sys/devices/soc0`，ADSP 在使能这两类传感器时
  缺 per-sensor JSON/校准数据而崩溃。已把 `start_pre` 改为：
  bind `/persist/sensors/registry`、bind `/vendor/etc/sensors/config`、
  `sns_reg.conf → /vendor/etc/sensors/sns_reg_config`、`socinfo/soc0 → /sys/devices/soc0`。
- **规则**：**在 vendor config 生效并有人在场可物理恢复之前，不要再使能 proximity /
  ambient_light**。仅启用这两类传感器就可能触发 900e，与“不要重启 ADSP”同级的风险。

## 2026-10-30（续 2）prox/light 结论：vendor config 不是原因

- 接入 `/vendor/etc/sensors/config`（101 个 JSON）与 `socinfo/soc0` 后重试：
  `ambient_light` 连续 1Hz 使能 **仍然整机重启**（用户在场，未触发 900e）；
  随后一次正常 `reboot` 被引导器捕获进 900e（上次 ADSP 崩溃的 crashdump 状态残留）。
- 结论：**proximity / ambient_light 的使能崩溃不是缺 vendor config**，更可能是 ADSP
  SSC 固件对这两类传感器的驱动/请求不兼容（本机这些 SUID 可能对应实际不存在的
  STK3x1x，而 proximity 实际是 AP 侧 SX9310）。
- 对策：**SSC 的 prox/light 永久禁用，不再使能**。proximity 改走 AP 侧 SX9310
  （DTS 已有节点，IIO 驱动）；ambient_light 视硬件实际型号另行处理。
- 另：mmcblk 枚举会漂移（mmcblk0↔mmcblk1），fstab 已改 PARTUUID；
  ADSP 崩溃后下一次重启可能进 900e，属预期，长按电源 15–20s 即可。

## 2026-10-30（续 3）proximity 硬件核查（SX9310）

- 从 stock boot 分区备份（`backup/2026-10-25-stock-test/p12.img`）解出真实 X8 DTB：
  - `proximity@28`（`semtech,sx9310`）挂在 **GENI SE8 `i2c@a80000`**
    （TLMM GPIO 65/66，function qup8，400kHz），与 smartpa `@0x34` 同总线；
  - `vdd-supply` = PM660L **LDO3**（2.8–3.008V），IRQ = TLMM 116；
  - stock dtbo（fragment@60/61）再把该节点补上 `vdd1 = PM660 L13`。
- 主线上 `i2c-smartpa` 用 i2c-gpio 位操作同一对引脚（GPIO65/66），TFA9874@0x34
  正常；但 SX9310@0x28 始终 NACK：
  - 驱动上电后 1ms / 50ms 两种延时都试过，均 `error -ENXIO: error reading WHOAMI`；
  - `i2ctransfer w2@0x28` 同样 NACK；总线扫描仅 0x34(UU) 与 0x0e。
- 结论：供电轨/总线/地址均与 stock 一致，芯片仍不应答 → 该 SAR 芯片在本机
  很可能未贴片，或需要 stock 私有驱动里的额外使能（stock 源码未包含
  CONFIG_INPUT_SX9310 的驱动文件）。**proximity 暂无可用路径**。
- 已回滚 sx_common.c 的 50ms 实验延时（恢复 upstream 1ms）。

## 2026-10-30 最终回归（900e 恢复 + PARTUUID 修复后）

- `ssc-qrtr.py` 已安装到 `/usr/local/bin/ssc-qrtr.py`。
- 全部 7 个可用传感器复测通过：accel（z≈9.78）、gyro（静态≈0）、mag（未校准）、
  sensor_temperature（≈32.7°C）、device_orient（-1）、hall（0）、pedometer（config 0）。
- registry = 1 uid；`/persist`、`/vendor` 经 PARTUUID 挂载，hexagonrpcd bind
  registry/config 正常，日志无 registry ENOENT。
- prox/light 不再测试（SSC 使能崩溃；AP 侧 SX9310 0x28 无 ACK）。

## 应用侧：libssc / ssccli

- Alpine 仓库已有 `libssc 0.1.4`（`apk add libssc`），提供 `liblibssc.so.0` 与
  `/usr/bin/ssccli`；实测 `ssccli --sensor accelerometer` 正常输出（z≈9.78 m/s²）。
- `ssccli` 支持的传感器名：proximity / light / accelerometer / magnetometer / compass；
  其中 proximity/light 仍禁测（SSC 使能会崩 ADSP）。
- 设备当前无桌面会话（只有 dbus + seatd），暂不需要 D-Bus SensorProxy 桥；
  后续上 Phosh/Wayland 时可直接用 libssc（或自写 net.hadess.SensorProxy 服务）。
