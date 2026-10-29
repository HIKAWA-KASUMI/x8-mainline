# TFA9874 扬声器 bring-up（SEC MI2S）2026-10-29

## 现状（2026-10-29 深夜：已出声）

**扬声器已正常工作**：`aplay -D hw:0,1 music.wav` 实测出声，用户确认
无杂音。整条链路（真容器 + 驱动修复 + DSP init + SEC MI2S + LPI 引脚）
全部打通。

真正的卡点是 **LPI 引脚 keeper 的 10 分钟定时器到期**：旧 keeper
（`x8-lpi-fast5.ko`，`duration_ms=600000`）跑满 10 分钟后停止写引脚，
ADSP 在端口启动时把 gpio8-11 重新停车（写回 `0x44`/func1），
功放收不到 BCK/WS → AREF/CLKS=0 → 静音。手动重新加载永久版 keeper
（`x8-lpi-fast7.ko`，不设 duration）后立即出声。

另一个关键细节：**LPASS 空闲时 LPI TLMM 寄存器写不进去**
（cfg 读回 0/1，keeper 的写入被丢弃）；只有播放期间 LPASS 激活后
写入才生效。因此 keeper 必须在每次播放时都处于运行状态——
这也解释了为什么之前"keeper 跑过但仍静音"：它在播放时已经超时停了
（或写引脚时 LPASS 还没激活）。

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

### 5. 功放寄存器实测（**静音期间**，`/dev/i2c-1` addr 0x34）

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

### 6. LPI 引脚与 keeper（最终修复）

- TFA 相关 LPI 引脚由 `x8-lpi-fast7.ko`（2ms 周期、**永久运行**）保持：
  gpio8 func3 ds8 out（BCK）、gpio9 func3 ds8 out（WS）、
  gpio10 func4 ds8 out（SD0）、gpio11 func2 ds8 out（SD1），
  以及 PDM 引脚 18/19/20/21/23/25。
- 旧 keeper `x8-lpi-fast5.ko` 的 `duration_ms=600000`（10 分钟）到期即停，
  ADSP 端口启动时把引脚重新停车（CFG 被写成 `0x44`/func1/输入），
  功放从此收不到 BCK/WS —— 这是长时间静音的真正原因。
- **LPASS 空闲时 LPI TLMM 写不进去**：cfg 读回 0/1，keeper 写入被丢弃；
  播放期间 LPASS 激活后写入才生效且能顶住 ADSP 的停车。
- `pinmux-pins` 确认 gpio79 被 `sound` 以 `sec_mi2s` 占用。
- fast7 带 debugfs `/sys/kernel/debug/x8-lpi-fast7/state`：每个引脚的
  want/live CFG、VALUE 采样（trans/high 计数）、被抢次数（parks）。
  （VALUE 采样对 gpio8/9 读不到翻转，但对判定 ADSP 抢占有用。）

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
- keeper：`work/ksrc/x8-lpi-fast7/`（源码），设备
  `/home/user/audmod/x8-lpi-fast7.ko`（258392B）；`load.sh` 已内置加载，
  另有 `/etc/local.d/15-x8-audio.start` 开机自动跑 load.sh + 设路由。

## 复现步骤

```
# 刷 boot.tfa-sec3.img；音频栈已开机自启（/etc/local.d/15-x8-audio.start）
# 手动方式：
sudo sh /home/user/audmod/load.sh        # 内含 insmod x8-lpi-fast7.ko
amixer -c0 cset name="SEC_MI2S_RX Audio Mixer MultiMedia2" 1
aplay -D hw:0,1 /home/user/music.wav
sudo cat /sys/kernel/debug/x8-lpi-fast7/state   # parks 应停止增长
```

## 剩余可做项

1. 播放时读功放 0x10/0x11，确认 AREF/CLKS/PLL 位（出声后应全为 1）——
   留待下次用户在场时验证（避免无人时出声）。
2. keeper 依赖 LPASS 激活的写入；若 ADSP 在端口 start 后立即抢引脚，
   2ms 恢复是否造成起始爆音，需听感确认（目前无杂音）。
3. 听筒与扬声器同时出声的混音路由（现在只自动设了 SEC MI2S 扬声器）。
4. 录音（PDM TX）仍全零，未处理。

## 2026-10-30 复验（mainline 7.1.3，重启后）

- **扬声器 ✓**：重启后 autostart 的 amixer 在声卡就绪前执行（模块 ~161s 才加载，脚本只等
  20s），路由未设上 → aplay 报 `no backend DAIs enabled for MultiMedia2`。手动设
  `SEC_MI2S_RX Audio Mixer MultiMedia1/2 = 1` 后 `aplay -D hw:0,1` 正常出声
  （MM2 → SEC MI2S → TFA9874）。autostart 等待已改为最长 150s 并补 CIC1 设置。
- **听筒 ✗**：mainline 驱动没有 stock 的 `RX1 MIX1 INP1`/`RX2 MIX1 INP1`/`RDAC2 MUX`/
  `EAR PA Gain`；实际控件是 **`Analog RDAC2 MUX`**（RX1/RX2，回读恒 ZERO 属门控）和
  DAPM 级 **`EAR_S`**（Switch，`amixer` 找不到该 kcontrol）。播 MM1→INT0_MI2S_RX 时 DSP 报
  `adm_matrix_map ... DSP returned error[2]` / `ret=-22`（AFE port 0x1035 =
  INT0_MI2S_RX 无法被 ADM 映射）。**听筒被 ADM 映射阻塞，不是 mixer 设置问题。**
- **3.5mm 耳机 ✓**（2026-10-30 实测出声）：走同一 INT0 线路（q6routing 里叫
  `LPI_MI2S_RX_0`，q6afe 里 = INT0_MI2S_RX = 0x102e）。可用路由：
  `LPI_MI2S_RX_0 Audio Mixer MultiMedia1=1`（注意 mainline 名是 `LPI_MI2S_RX_0`，
  不是 stock 的 `INT0_MI2S_RX`）、`Digital RX1 MIX1 INP1=RX1`、
  `Digital RX2 MIX1 INP1=RX2`、`Analog RDAC2 MUX=RX2`、`Analog HPHL=Switch`、
  `Analog HPHR=Switch`，然后 `aplay -D hw:0,0`（MM1 → INT0 → HPHL/HPHR）。
  听筒（EAR）仍未通：`EAR_S` 是 DAPM 控件、无独立 kcontrol，且 ADM 映射需再查。
  插孔检测未实现（mainline 无 Headset Jack input 设备、无 `HPHL/HPHR Impedance` 控件），
  当前需手动切路由，插拔自动切换待做。

## 音量键（2026-10-30）

- 按键：`gpio-keys`（event3，KEY_VOLUMEUP/KEY_VOLUMEDOWN）+ `pm8941_resin`（event1，
  KEY_VOLUMEDOWN）。
- ALSA：`/etc/asound.conf` 把 default PCM 包成 softvol（`SoftMaster` 0-255 = -51..0 dB），
  `aplay -D default` 走软件音量；守护 `/usr/local/sbin/x8-volume-keys` 把音量键映射到
  `SoftMaster`（每步 16）和耳机 `Digital RX1/RX2 Digital Volume`（每步 4，0-124）。
  开机自启 `/etc/local.d/17-x8-volume.start`；状态存档 `/run/x8-volume.state{,.hw}`。
- 实测：`SoftMaster` 64/250 下 `aplay -D default` 均正常播放；daemon 运行中。

## 2026-10-30 补丁

- 音量上限：耳机 `Digital RX1/RX2 Digital Volume` 实测 56（14 步×4）以上开始爆音，
  daemon 上限已钳到 56（初始 56）；长按音量键支持内核重复事件（value=2）。
- 耳机/外放手动切换：`x8-headphone on|off`（on 关 SEC MI2S 路由、开 LPI_MI2S_RX_0；
  off 反之）。MBHC 自动插拔检测仍未接线，先用该脚本过渡。

## 2026-10-30 收尾

- 插孔检测根因：SPMI codec 二次 probe 导致 ASoC 卡 unbind/rebind，ALSA 卡重建时
  jack input 被释放，而 `sm8250_snd_data.jack_setup` 仍为 true，MBHC 持悬空指针
  （插拔时 snd_jack_report refcount WARN/UAF）。
  修复：`sm8250_snd_exit()` 在卡 unbind 时对 LPI_MI2S_RX_0 / TX_CODEC_DMA_TX_* 的
  codec 调 `snd_soc_component_set_jack(NULL)` 并清 `jack_setup`，rebind 时重建。
  已重编 snd-soc-sm8250.ko 并部署。
- 插孔自动切换：`x8-jackd` 读 evdev `Meizu-X8 Headset Jack` 的 SW_HEADPHONE_INSERT
  事件（EVIOCGSW 取初值），插/拔自动跑 `x8-headphone on|off`；开机自启
  `18-x8-jack.start`。实测开机插着耳机自动走耳机路由。
- 默认 PCM 改为 hw:0,0（MultiMedia1）：MM1 同时可驱动 SEC MI2S（外放，DAPM 验证
  TFA OUTL On）与 LPI MI2S RX0（耳机），`aplay -D default` 在外放/耳机两种模式下
  都可用。
- 音量键优化：步进 SoftMaster 8 / Digital RX 2；长按连发由 daemon 实现（RESIN 无
  EV_REP），0.4s 后每 0.1s 一步；音量状态持久化到 /var/lib/x8-volume（重启保留）；
  修复输入设备消失时 select 空转。

## 2026-10-30 插拔热切换修复

- 现象：播放中插拔耳机，jackd 切换了 mixer、AFE 端口也启动，但无声（两边都静音）。
- 根因：q6routing 只在 FE 流打开时发一次 ADM matrix map
  （`q6routing_stream_open()`），中途改 mixer 只更新 `session->port_id`，
  不重新映射 → DSP 仍指向旧后端。
- 修复：`msm_routing_put_audio_mixer()` 在 `session->fedai_id != -1`（流已打开）时，
  关闭旧 COPP、按新 port_id 重开 COPP 并重发 `q6adm_matrix_map()`；
  `q6routing_stream_open()` 补充保存 `session->perf_mode`。
  补丁：tools/patches/q6routing-midstream-remap.patch，已重编 q6routing.ko 部署。
- 验证：播放中拔耳机自动切外放、插回自动切耳机，均连续出声；开机时耳机已插着也能
  自动走耳机路由。

## 2026-10-30 音频剩余项（归档）

已完成：外放、3.5mm 播放、插拔自动切换（含播放中热切换）、音量键（含长按、
持久化）、开机自动路由。

未完成：
- 麦克风：录音全零/无数据；DAPM 里 Analog ADC1/Digital DEC1/CIC1/PDM_TX 不上电，
  需继续查 LPI MI2S TX3 → digital codec → analog ADC 的跨组件连接。
- 听筒：未实测；mainline 无 stock 的 EAR PA 音量/开关 kcontrol，只能走
  Analog RDAC2 MUX + EAR_S DAPM 路径。
- 耳机线控：MBHC 已上报 KEY_MEDIA/音量，但无用户态处理。
- 耳机麦克风：插孔能报 Mic Jack，录音路由未做（依赖麦克风问题）。
- 应用层：无 UCM/PipeWire/混音（多应用同时播放未验证）；外放只有 softvol；
  耳机 Digital RX 上限 56 为实测爆音点，换耳机需重测。
