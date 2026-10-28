# 电池 / 充电实测 2026-10-29

## 结论

基础充电链路可用：插拔检测、SMB2 充电、FG 电压/电流/温度读数都随实际
状态正确响应。但**电量计容量模型未校准**（负载下电压掉到 3.67V 仍报 99%），
SMB1355 并联快充未启用，UPower/用户态与关机充电未接。

## 测试方法

- 设备跑 `boot.tfa-sec3.img`（PM660 SMB2 充电 + `qcom,pmi8998-fg` FG +
  `smb1355_charger` 节点在 i2c10 但驱动未加载）
- 每 2s 采样 `pm660-charger` 与 `qcom-battery` 的 online/status/usb_type/
  current/voltage/capacity/temp 到 `/tmp/batt-mon.log`
- 插着 USB 采 130s → **拔线 227s**（屏幕+WiFi 保持）→ **插回** 采 48s

## 数据

| 阶段 | 充电器 | 电池 | 电池电压 | 电池电流 | 容量 | 温度 |
|---|---|---|---|---|---|---|
| 插着（已满） | online=1 Full CDP，I=0，Imax=325mA | Charging | 4.22V 稳 | -6mA（终止后） | 99% | 31.8°C |
| 拔线 227s | online=0 Discharging Unknown，I=0 | Discharging | 4.22 → 3.67V（min） | avg -379mA（-6..-547） | 99% | 31.0°C |
| 插回 48s | online=1 Charging **SDP**，I=345→470mA，Imax=600mA，VBUS=5.0V | Charging | 4.04 → 4.33V | avg **+117mA**（净充） | 99% | 31.5°C |

## 解读

1. **插拔检测正常**：`online`、`status`、`usb_type`（CDP/SDP/Unknown）
   全部随实际插拔切换，说明 PM660 SMB2 的 USB 检测/中断链路通。
2. **充电电流正常**：SDP 口输入 470mA（`current_max` 600mA），电池净充
   +117mA，其余约 350mA 给系统（屏幕+WiFi），数值自洽。
3. **放电电流正常**：-379mA 平均，符合屏幕+WiFi 空闲负载；FG 电流读数
   在充放电两个方向都对。
4. **电压读数随负载大幅波动**：4.22V（静置）→ 3.67V（约 0.4A 负载）→
   4.33V（充电中）。这是端电压的 IR 压降 + 充电 CV，不是软件错误，但说明
   简单用电压推电量不可靠。
5. **容量卡 99%**：`simple-battery` 的 `charge-full-microamp-hours=3050mAh`
   是初始猜测（DTS 注释写明 "FG5 learns ramp/abs; retune after burn-in"），
   FG 还没做过完整循环，容量模型不可信。3.67V 时仍报 99% 即为此。
6. 温度 31~32°C 合理。

## 后续

1. 做一次完整放电（到 5% 以下）→ 满充，让 FG 学习容量曲线，再复测
   capacity/voltage 对应关系；届时按实测调 `charge-full-microamp-hours`。
2. SMB1355 双并联充电器（i2c10 0x08/0x0c）：驱动已有
   `drivers/power/supply/smb1355_charger.c`，但未打进 audmod、共享中断
   TLMM 54 的 per-chip demux 未做（DTS 注释 gap C）——是否需要取决于
   X8 快充是否走 SMB1355。
3. UPower / 用户态电量上报、低电关机策略、关机充电显示。
4. 充电终止电压实测 4.33V（设计上限 4.4V），确认 CV 目标与温控限流。
