# TFA9874 扬声器 bring-up（SEC MI2S）2026-10-29

## 现状

功放容器、驱动、DSP 初始化、SEC MI2S 端口全部跑通且稳定（不再 900e 崩溃），
但功放状态寄存器仍显示 **AREF/CLKS=0、PLL 未锁**（收不到音频参考时钟），
扬声器保持静音。听筒（PM660L PDM）路径不受影响。

## 已验证事实

### 1. 容器：stock 真容器 `mono.cnt`（关键）

- 之前 `/lib/firmware/tfa98xx.cnt` 是 **644B 假容器**
  （`9871_dummy.patch`、`Alpha6.0`、`TFA9871`；与 stock
  `/vendor/firmware/tfa98xx.cnt` 同 md5 `e43a76ce9460f239413c6f0e6813af37`）。
- stock vendor 分区里有真容器 `/vendor/firmware/mono.cnt`
  （9862B，md5 `4edb085d02818f7d422d9bc78fee97f0`，
  内含 `SP3_00`、`SetHWConfig.msg`、`SetLsModel_mono.speaker`、
  profile `music.48000`），另有 `audio_tfa9874.ko`(528KB)、
  `audio_smartpa.ko`、`etc/acdbdata/MTP/TFA_BYPASS`。
- 替换后 dmesg：`Active_profile:NONE, next_profile:music.48000`、
  `Startup of device [Q] is a coldstart/warmstart`；
  debugfs `dsp-state` = `Init complete`，`fw-state` = `Ok`。

### 2. 驱动 bug：混音器控件枚举导致内核 oops、声卡锁死

`work/tfa98xx/src/tfa98xx.c` 的 `tfa98xx_info_vstep` / `get_vstep` /
`set_vstep`（4 处）用 `snd_soc_dapm_kcontrol_to_component(kcontrol)` 取
component。这些控件是 `snd_soc_add_component_controls()` 注册的普通
MIXER 控件（private_data=component），不是 DAPM kcontrol，函数内部把
component 当 widget 解引用 → `NULL+8` oops；任务卡在 D 状态并持声卡
control 锁 → 之后所有 `amixer` 调用全部挂死（表现为 SSH 命令无输出）。

修复：改用 `snd_kcontrol_chip(kcontrol)`（本树普通控件惯例，见
`sound/soc/soc-ops.c`）。修后 `amixer -c0 scontrols` 正常枚举。

### 3. 正确的物理链路是 SECONDARY_MI2S（0x1002），不是 INT1

- 主line `LPI_MI2S_RX_1` = AFE 端口 0x1030（*内部* MI2S），端口能 start
  但 **不驱动 gpio8-11**，TFA 永远收不到信号。
- stock 用的是 `SECONDARY_MI2S_RX`（端口 0x1002，SD1 线）。引脚对应：
  gpio8/9 = LPI i2s1 clk/ws（func3）、gpio10 = data0（func4）、
  gpio11 = data1（func2）、gpio79 = 主 TLMM `sec_mi2s`（MCLK，func sec_mi2s）。
  与 vendor `sec_mi2s_*` pinctrl 完全一致。
- 之前 SEC 链路一播放就 900e 的原因：机器驱动 SECONDARY 分支没有投票
  MCLK_1/MCLK_2（SEC 块时钟计划缺 MCLK）。补上后端口 start 成功：
  `port_start hw=0x1002 cmode=2 ws=1`，ADM matrix map 正常，无崩溃。

### 4. 时钟

- `snd_soc_dai_set_sysclk(cpu_dai, Q6AFE_LPASS_CLK_ID_MCLK_1/MCLK_2, 9.6MHz)`
  （q6afe-dai 的 v2 per-port AFE_CLK_SET）ret=0；
  `SEC_MI2S_IBIT`(0x102) 1.536MHz、`INT1_MI2S_IBIT`(0x110) 1.536MHz 同理。
- 又通过 q6afecc 时钟框架走 **v1 全局 AFE_CLK_SET**
  （`clk_get(dev,"mclk2") + clk_set_rate(9.6M) + clk_prepare_enable`），
  `/sys/kernel/debug/clk/clk_summary` 确认：
  `LPASS_CLK_ID_MCLK_2  enable=1 rate=9600000 consumer=sound mclk2`。
- 两种方式都未能让功放看到时钟。

### 5. 功放寄存器实测（播放中，`/dev/i2c-1` addr 0x34）

```
0x00=0x0018  SYS_CONTROL0: PWDN=0, AMPE=1, DCA=1
0x01=0x0004  0x02=0x22c8  0x03=0x0c74 (DEVICE_REVISION)
0x04=0x0000  CLOCK_CONTROL: REFCKEXT=0, REFCKSEL=0（内部 OSC 参考）
0x05=0x1000  0x06=0x0000 (unmute)  0x08=0x0002
0x10=0x0096  STATUS_FLAGS0: AREFs(bit13)=0, CLKS(bit5)=0
0x11=0x0000  STATUS_FLAGS1: PLLS=0
0x12=0x0000  0x13=0x110f  0x14=0x0008
0x20=0x0890 0x21=0xc0f1 0x22=0x043c 0x23=0x0019
0x40=0x00c1
```

容器里 REFCKSEL=0 → 内部 OSC 模式（`tfa_container.c` 会在
`REFCKSEL==0` 时置 SBSL=1 进操作模式），所以 PLL 不锁本身不算异常；
但 AREF=0 说明 **I2S 的 BCK/WS 没有到达功放**（或 MCLK 仍缺失）。

### 6. LPI 引脚与 keeper

- TFA 相关 LPI 引脚由 `x8-lpi-fast5.ko`（2ms 周期）保持：
  gpio8=x8-lpi-fast5 中 func3 ds8 out、gpio9 func3 ds8 out、
  gpio10 func4 ds8 out、gpio11 func2 ds8 out。
- ADSP 会周期性把 LPI pin 写回 `0x44`（func1、OE=0），keeper 2ms 内抢回；
  dmesg 可见 `x8-lpi-fast5: gpio8 was=00000044 want=000002cc at ...`。
- `pinmux-pins` 确认 gpio79 被 `sound` 以 `sec_mi2s` 占用。

## 关键文件与工具

- 当前设备 boot：`artifacts/boot.tfa-sec3.img`
  （sha256 `9209f81069107e313bdd481182f235316c30748f992f23aae0c116fc0fd99785`）。
- 机器驱动 patch：`kernel/patches/23-sound_soc_qcom_sm8250.c.patch`
  （SECONDARY 分支加 MCLK_1/MCLK_2 投票 + sound 节点 clocks mclk2）。
- DTS patch：`kernel/patches/01-arch_arm64_boot_dts_qcom_sdm710-meizu-x8.dts.patch`
  （SEC 链路、`dai@12`、sound clocks、gpio79 pinctrl）。
- 驱动修复：`modules/tfa98xx/`（`.ko` md5 `ffc9e80bd161671e978e843dd6be8b96`）。
- 寄存器工具：`tools/tfareg.c`（8 个寄存器）/ `tools/tfareg2.c`（39 个寄存器），
  raw syscall 静态 aarch64，读 `/dev/i2c-1` 0x34。
- 容器：stock `/vendor/firmware/mono.cnt` → `/lib/firmware/tfa98xx.cnt`。

## 复现步骤

```
# 刷 boot.tfa-sec3.img 后
sudo sh /home/user/audmod/load.sh
sudo insmod /home/user/audmod/x8-lpi-fast5.ko
amixer -c0 cset name="SEC_MI2S_RX Audio Mixer MultiMedia2" 1
aplay -D hw:0,1 /home/user/music.wav
# 播放中读功放状态
sudo /home/user/tfareg
sudo cat /sys/kernel/debug/tfa9874-34/dsp-state
```

## 下一步方向

1. 确认 BCK/WS/MCLK 是否真的到功放引脚：给 keeper 加 debugfs 实时读
   LPI TLMM 状态（播放时 ADSP 抢占情况）；用示波器最直接。
2. 试 SD0（gpio10）数据线变体（stock rx-lines=0x02 指向 SD1，但需排除）。
3. 试 gpio19 = lpi_mclk0（LPI i2s1 的 MCLK 输出；与 PDM sync 冲突，需分时）。
4. 核对 gpio79 的 MCLK 源：MCLK_2（AFE 外部时钟）vs SEC 块内部 MCLK 分频，
   stock 机器驱动无 ext-mclk 属性、靠端口 start 的默认时钟计划。
5. 若信号确认存在，检查容器 SetHWConfig 的音频接口模式（I2S vs TDM/PDM，
   0x20-0x29 TDM_CONFIG 非零）。
