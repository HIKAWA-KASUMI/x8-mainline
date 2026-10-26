# 电池与充电（2026-10-27）

## 1. 硬件事实

PM660（X8 的主 PMIC）内部集成三块与电池相关的 IP，全部在同一颗芯片上：

| 模块 | SPMI 地址 | mainline 驱动 | compatible |
| --- | --- | --- | --- |
| Fuel gauge（电量计） | `0x4000` | `drivers/power/supply/qcom_fg.c` | `qcom,pmi8998-fg` |
| Charger（SMB2 充电器） | `0x1000` | `drivers/power/supply/qcom_smbx.c` | `qcom,pm660-charger` |
| RRADC（充电电流/电压 ADC） | `0x4500` | `drivers/iio/adc/qcom-spmi-rradc.c` | `qcom,pm660-rradc` |

**没有独立的充电芯片**。stock DT 里也没有第二颗 charger/fg 节点。

## 2. 之前为什么 `power_supply` 类是空的

三个驱动在 fork 里**都写好了**，DTS 节点也**都配好了**（`pm660.dtsi`
里定义 + `sdm710-meizu-x8.dts` 里 `status = "okay"`），但 `.config` 里：

```
# CONFIG_BATTERY_QCOM_FG is not set
# CONFIG_CHARGER_QCOM_SMB2 is not set
# CONFIG_QCOM_SPMI_RRADC is not set
```

**驱动从来没被编译进内核**。所以 SPMI 总线上能看到
`charger@1000` / `fuel-gauge@4000` / `adc@4500` 三个设备，
但它们的 `driver` 链接指向自己（无人绑定），`/sys/class/power_supply/`
是空目录 —— 之前误判为「没有电池驱动」就是这个原因。

## 3. 修复

```sh
scripts/config -e BATTERY_QCOM_FG -e CHARGER_QCOM_SMB2 -e QCOM_SPMI_RRADC
make olddefconfig
```

三者依赖都已满足（`MFD_SPMI_PMIC=y`、`IIO=y`）。

DTS 无需改动，现有配置已经完整：

```dts
&pm660_charger {
	monitored-battery = <&battery>;
	status = "okay";
};

&pm660_fg {
	monitored-battery = <&battery>;
	power-supplies = <&pm660_charger>;
	status = "okay";
};

&pm660_rradc {
	status = "okay";
};
```

电池参数来自 stock `qcom,battery-data`（见 DTS 注释）：

```dts
battery: battery {
	compatible = "simple-battery";
	charge-full-design-microamp-hours = <3210000>;   /* huaqin ql1898 3210 mAh */
	charge-full-microamp-hours = <3050000>;
	voltage-min-design-microvolt = <3312000>;
	voltage-max-design-microvolt = <4400000>;        /* 4.40 V 满充 */
};
```

## 4. 供电不足（DPMS 压测导致重启）

**现象**：不插充电器做 DPMS 高频 off/on 压测，两次导致设备自行重启
（`up 0 min`，无 pstore/ramoops、无 panic、无 boot reason）。

**对照**：插上充电器后，5 轮 + 20 轮快速 off/on 全部稳定。

**判定：供电不足**。DPMS 开关会让 DSI PHY、DPU、面板 LCDB 同时上下电，
瞬时电流需求远高于稳态。电池电量低 + 内阻上升（老化）时，
电压跌落触发 PMIC 欠压复位。

**为什么当时无法从软件确认**：`power_supply` 类为空（原因见 §2），
没有任何电池电压/电流可读，只能靠「插电就稳」这个对照实验推断。

**本轮修复后**：`qcom_fg` + `qcom_smbx` + `rradc` 全部编进内核，
`/sys/class/power_supply/` 下应出现：

- `battery`（FG，提供 `capacity` / `voltage_now` / `current_now` / `temp`）
- `usb`（charger，提供 `online` / `status` / `input_current_limit`）

刷入后即可量化：读 `voltage_now` 与 `current_now` 在 DPMS 切换瞬间的跌落，
判断电池健康度和是否需要限制亮度/刷新率。

## 5. 验证清单（刷入 `boot.power-1.img` 后）

```sh
# 1. 三个驱动是否绑定
for d in charger@1000 fuel-gauge@4000 adc@4500; do
  ls -l /sys/bus/spmi/devices/0-00/c440000.spmi:pmic@0:$d/driver
done

# 2. power_supply 是否出现
ls /sys/class/power_supply/

# 3. 关键数值
cat /sys/class/power_supply/battery/capacity
cat /sys/class/power_supply/battery/voltage_now      # µV
cat /sys/class/power_supply/battery/current_now      # µA，负=放电
cat /sys/class/power_supply/battery/status
cat /sys/class/power_supply/usb/online

# 4. DPMS 压测时观察电压跌落（这是供电不足的量化证据）
while true; do cat /sys/class/power_supply/battery/voltage_now; sleep 1; done
# 同时在另一个终端反复 @off/@on
```

**如果 `battery` 没出现**：看 `dmesg | grep -iE "qcom_fg|smbx|rradc|fuel"`。
最可能的失败点是 `power_supply_get_battery_info()` 返回 `-ENODEV`
（`monitored-battery` 没解析到），或者 FG 的 SRAM 初始化失败。

## 6. 已知未做

- **FG 电池曲线校准**：`charge-full-microamp-hours` 是初始猜测值
  （DTS 注释里写明「FG5 learns ramp/abs; retune after burn-in」）。
  要用几轮完整充放电后 `qcom_fg` 学到的值回填。
- **温度保护**：`qcom_smbx` 有 thermal zone 注册，但 DTS 里没有
  `#cooling-cells` 的消费者（没有 thermal governor 绑定），
  高温降流不会自动生效。
- **USB PD/快充**：X8 是 Micro-USB，走 SMB2 的 USBIN，不支持 PD。
- **电池健康度（SOH）**：mainline FG 不暴露 SOH，stock 的
  `qcom,fg-esr-*` 参数未移植。

## 7. 镜像

### 7.1 `boot.power-1.img`（已被 power-2 取代）

sha256 `f139f4f6730d5478f52842f5134e426e741485ebe718ac67fadd12e6669ebb74`

首次打开电池三驱动。打包于 06:48，包含当时的 ESD 修复与日志清理。

### 7.2 `boot.power-2.img`（**推荐刷入**）

sha256 `e8b54ed37d25f87ee91e541a1a8cb8e517f94b03c30c411df645787943c19913`

在 power-1 基础上**追加清理了 `ath10k/qmi.c` 的打点**。这些打点是
WiFi 打通阶段留下的裸 `pr_emerg`：

```c
pr_emerg("X8PROBE: MODE-1 sending now (no delay) mode=%d\n", mode);
ret = qmi_send_request(...);
pr_emerg("X8PROBE: MODE-2 send returned ret=%d\n", ret);
```

它们绕过日志级别直接以 KERN_EMERG 打印，每次 WLAN 模式切换都会刷两行，
是 dmesg 噪音的主要来源之一（之前只清了 `snoc.c`，漏了 `qmi.c`）。
删除后 `dmesg | grep -c X8PROBE` 应为 0。

power-2 内容汇总：

- 电池三驱动：`qcom_fg` + `qcom_smbx` + `qcom_spmi_rradc`
- ESD 最终修复：`.enable` 补发 Sleep Out + Display On
- 日志清理：`MSM-DBG`（全部）、`X8PROBE`（`snoc.c` + `qmi.c` 全部）
- wled IRQ 平衡修复
- 14 项打包自检全 OK

**尚未刷入**。当前设备仍跑 drm-10。
