# 麦克风录音打通记录（2026-10-28 起草，2026-10-29 已打通：见 §10）

> 2026-10-29 更新：§9 的 "麦在 WCD9341" 结论**作废**（stock tavil 是
> disabled，实际声卡就是 PM660L internal codec）。真根因是 vendor 版
> msm-digital-cdc 驱动缺 LPASS PDM RX 采集路径；切换到 mainline
> msm8916-wcd codec 栈后录音打通（声学环回可录到 1kHz）。详见 §10。

魅族 X8（SDM710 / PM660L / mainline 7.1.3-sdm670）。播放链路此前已通
（见 `research/AUDIO_ROUTE_B.md`），本文记录**录音（capture）链路**的
本轮进展：DSP/时钟/偏置已全部打通，arecord 能稳定出 15 秒 wav，但**样本
全零**。根因高度指向 **PMIC↔LPASS 的 PDM 引脚未 mux**，设备因尝试加载
mainline LPI pinctrl 驱动而整机卡死，尚待电源键重启后验证。

## 1. 结果一览

| 项目 | 状态 | 证据 |
| --- | --- | --- |
| arecord 不再崩 ADSP | **修复** | 15s 采集全程无 ADSP crash |
| FE/BE 路由 / 端口 | **成功** | `routing_open fe=0 stream=1 port=144 path=2` |
| AFE 端口启动 | **成功** | `port_start hw=0x1035 token=144` |
| ADM 矩阵 | **成功** | `matrix_map done ret=999 status=0` |
| ASM session | **成功** | `asm_open fe=0 asm_session=1 ret=0` |
| DAPM 录音路径 | **成功** | AMIC1→ADC1_INP1→ADC1→ADC1_OUT→PDM Capture、DEC1 MUX→I2S TX1→AIF1 Capture 全 On |
| MIC BIAS | **成功** | Internal1 On（`0xf140=0x84`） |
| 数字 codec 时钟 | **成功** | `0x18=0x01`、`0x24=0x01`、`0x28=0x03`、`0x1A0=0x01` |
| 实际音频 | **失败（全零）** | `/tmp/rec.wav` 2880044B（15s 48k stereo）peak=0/rms=0 |
| PDM 引脚 mux | **未做** | gpio18/19/20/21/23/25 仍是默认功能 |
| 设备状态 | **卡死** | 见 §6，需按电源键 |

## 2. 链路结构（播放 vs 录音）

```
播放: FE MultiMedia1 → q6asm → q6adm 矩阵 → AFE LPI_MI2S_RX_0(137/0x102e)
      → LPI gpio? I2S → TFA9874（PA）

录音: FE MultiMedia1 → q6asm → q6adm 矩阵 → AFE LPI_MI2S_TX_3(144/0x1035)
      ← LPI I2S (来自 PMIC ADC/PDM)
      ← PM660L analog codec: AMIC1 → ADC1_INP1 → ADC1 → ADC1_OUT
      ← PM660L digital codec: DEC1 MUX=ADC1 → I2S TX1 → PDM clk/sync/data
      ← PMIC PDM 引脚 ↔ LPASS LPI TLMM 引脚（**未 mux，当前卡点**）
```

关键点：PMIC（PM660L）的 **PDM** 输出/输入要经过 **LPASS LPI TLMM** 的
引脚复用才能到 AFE；mainline 的 `lpi_tlmm` 节点虽然 status=okay，但没有
给 `msm_dig_codec` 应用任何 `cdc_pdm_*` pinctrl state，所以 PDM 时钟/同步/
数据在 SoC 边界上根本没接出去。

## 3. 本轮修复（三处，均已部署验证）

### 3.1 TX 链路补 INT_MCLK_0（修 ADSP fatal）

`work/ksrc/sound/soc/qcom/sm8250.c`，`sm8250_snd_startup()` 的
`LPI_MI2S_TX_3` case：在原有 `Q6AFE_LPASS_CLK_ID_INT3_MI2S_IBIT`（0x112）
之前补上 `Q6AFE_LPASS_CLK_ID_INT_MCLK_0`（0x305，9.6 MHz）：

```c
case LPI_MI2S_TX_3:
	ret = snd_soc_dai_set_sysclk(cpu_dai,
		Q6AFE_LPASS_CLK_ID_INT_MCLK_0, CODEC_MCLK_RATE,
		SNDRV_PCM_STREAM_CAPTURE);
	...
```

修复前 arecord 一开就 ADSP crash；修复后 X8DBG 日志显示
`sysclk 0x305 ret=0` 与 `0x112 ret=0` 均成功。产物
`snd-soc-sm8250.ko` md5 `e5b3a06ccddf2def9430f8cbe9ac2987`。

### 3.2 补 MIC BIAS DAPM 路由

`work/ksrc/sound/soc/codecs/sdm660-cdc/msm-analog-cdc.c` 的 `audio_map`
增加：

```c
{"AMIC1", NULL, "MIC BIAS Internal1"},
{"AMIC2", NULL, "MIC BIAS Internal2"},
{"AMIC3", NULL, "MIC BIAS Internal2"},
```

上游 sdm660-cdc 没有这些路由（handset mic=AMIC1、headset=AMIC2、
secondary=AMIC3，来自 stock 研究笔记）。修复后 `MIC BIAS Internal1` 由
Off 变 On，`0xf140=0x84`（MICB_1_EN bit7）。

### 3.3 startup 里使能 PMIC 时钟块

`msm_anlg_cdc_mclk_enable()` 早已导出但**没有任何调用者**——录音时 PMIC
的 PDM/ADC 时钟块根本没开。在 `msm_anlg_cdc_startup()` 增加：

```c
if (!sdm660_cdc->int_mclk0_enabled)
	msm_anlg_cdc_mclk_enable(dai->component, 1, false);
```

该函数会做：MASTER_BIAS_CTL(0xf146) 上电、DIG_CDC_RST(0xf046) bit7 释放、
DIG_CDC_TOP_CLK_CTL(0xf048)=0x0C，并通过 notifier 打开数字 codec 的 PDM
时钟（`CLK_PDM_CTL 0x28=0x03`、`TOP_CTL 0xA4=0x01`、`CLK_MCLK_CTL 0x24=0x01`）。
`snd-soc-sdm660-cdc.ko` 最终 md5 `94dba462ec82e02a06aa14d725b972cf`（已部署）。

## 4. 录音时的实测寄存器

数字 codec（`/sys/kernel/debug/regmap/msm_digital_codec/registers`）：

| 寄存器 | 值 | 含义 |
| --- | --- | --- |
| 0x018 | 0x01 | CLK_TX_CLK_EN_B1_CTL：TX1 时钟开 |
| 0x024 | 0x01 | CLK_MCLK_CTL：MCLK 开 |
| 0x028 | 0x03 | CLK_PDM_CTL：PDM 时钟开 |
| 0x1A0 | 0x01 | CONN_TX_B1_CTL：DEC1 MUX=ADC1 |
| 0x284/0x288/0x28C | 0x1a/0x00/0x00 | DEC1 音量/静音 |

模拟 codec（`1-0034` 不对，是 `0-03` 或 pmic analog 节点；用
`/sys/kernel/debug/regmap/*/registers` 找）：

| 寄存器 | 值 | 含义 |
| --- | --- | --- |
| 0xf140 | 0x84 | MICB_1_EN（bit7=1，1.8V） |
| 0xf160 | 0xc3 | ADC1 使能/音量 |
| 0xf141 | 0x20 | MICB_1 控制 |

DAPM 全链路 On（`/sys/kernel/debug/asoc/Meizu-X8/.../dapm/`）：
`AMIC1`、`ADC1_INP1`、`ADC1`、`ADC1_OUT`、`PDM Capture`、`ADC1 IN`、
`DEC1 MUX`、`I2S TX1`、`AIF1 Capture`。

## 5. 为什么还是全零：PDM 引脚没 mux

### 5.1 需要的 mux（LPASS LPI TLMM）

| GPIO | 功能 | 用途 |
| --- | --- | --- |
| gpio18 | func2 | PDM clk（`slimbus_clk`? stock 用 cdc_pdm_clk） |
| gpio19 | func3 | PDM sync |
| gpio20 | func2 | PDM tx |
| gpio21 | func2 | PDM rx0 |
| gpio23 | func1 | pdm rx1_2 |
| gpio25 | func1 | pdm rx1_2 |

寄存器编码（`pinctrl-lpass-lpi` / stock `audio_pinctrl_lpi`）：
- LPI TLMM 基址 `0x62b40000`，每 pin 步长 `0x1000`
- CFG 寄存器：bits5:2 = function，bits8:6 = drive-strength，
  bits1:0 = pull，bit9 = output-enable
- 即写入值 = `(func << 2) | (ds << 6)`（按需加 pull/OE）

### 5.2 上游 DTS 其实已经有 state

`work/ksrc/arch/arm64/boot/dts/qcom/sdm670.dtsi` 的 `lpi_tlmm` 自带
`cdc_pdm_default`（gpio18/19/20/21/23/25 全部已按 PDM 写好）、
`cdc_comp_default`、`cdc_dmic_default`。`sound/soc/soc-core.c:812` 会在
component bind 时应用其 default pinctrl。所以最省事的候选修复是给
`msm_dig_codec` 节点加：

```dts
pinctrl-names = "default";
pinctrl-0 = <&cdc_pdm_default>;
```

但这需要重新出 boot.img（DTB 在 boot 里），且没验证过该 state 在 X8 上
是否与 stock 的 5 个 active state 完全等价。

### 5.3 stock 的做法（对照）

- `cdc_pdm_pinctrl`（compatible `qcom,msm-cdc-pinctrl`，pinctrl-0 为 5 个
  active state：cdc_pdm_clk/sync/tx/rx0/rx1_2）由 AFE 启动时应用
- 另有 `audio_pinctrl_lpi`（"qcom,lpi-pinctrl"，直接 MMIO，无 clocks，
  带音频 notifier）
- stock 的 analog codec 使用 micbias1-mv=0x708（1.8V）+ ext cap 模式

## 6. 事故：insmod mainline LPI pinctrl 导致整机卡死

尝试 `insmod pinctrl-lpass-lpi.ko pinctrl-sdm670-lpass-lpi.ko`（mainline，
带 clocks "core"/"audio"、slew rate 配置）后：

- 用户态卡死：USB NCM 网卡还在（能 ping 通一段时间），但 sshd/telnetd
  无响应，`lsusb -v` 挂起
- 随后整机无响应，ping 也不通 → **需要按电源键重启**
- 已停止该路线；原因未定位（怀疑 LPI TLMM MMIO 访问、clock 依赖或
  gpiochip 注册与 stock 固件状态冲突）

### 6.1 备选：一次性写寄存器模块（已构建，未验证）

`work/ksrc/x8-lpi-mux/x8-lpi-mux.c` + `Makefile` →

```
make ARCH=arm64 LLVM=1 M=x8-lpi-mux modules
```

产物 `x8-lpi-mux.ko`（已放在 `work/ksrc/x8-lpi-mux/`，待 scp 到设备
`/home/user/audmod/`）。行为：

- 模块 init 时对 gpio18/19/20/21/23/25 依次写 CFG 寄存器
  （`base + pin*0x1000`，值 `func<<2 | ds<<6`）
- 默认只写不读回（`verify=0`）；`insmod x8-lpi-mux.ko verify=1` 才读回
- 写之前建议先备份原值（`devmem` 读 6 个地址），失败可写回

**风险**：如果 LPI TLMM 的 MMIO 在 mainline 下本身不可访问（未上电/
clock 未开），可能再次卡死；所以恢复后要**先**跑一次
`devmem 0x62b41000`（gpio18）确认能读，再 insmod。

## 7. 设备恢复后的操作顺序

1. 按电源键重启，等 sshd（约 35–60s）
2. `echo x1 | sudo -S -p "" sh /home/user/audmod/load.sh`
   （不要 rmmod；load.sh 不在时手动 insmod `/home/user/audmod/*.ko`）
3. 录音 mixer：

```sh
amixer -c 0 cset numid=745 on      # MultiMedia1 Mixer LPI_MI2S_TX_3
amixer -c 0 cset numid=82 ADC1     # DEC1 MUX
amixer -c 0 cset numid=101 on      # ADC1_INP1 Switch
amixer -c 0 cset numid=61 8        # ADC1 Volume
amixer -c 0 cset numid=3 110       # DEC1 Volume
```

4. 先验证 LPASS LPI TLMM 可读：`devmem 0x62b41000`（应有值）
5. `insmod /home/user/audmod/x8-lpi-mux.ko verify=1`，dmesg 看读回值
6. `arecord -D hw:0,0 -f S16_LE -r 48000 -c 2 -d 15 /tmp/rec.wav`
7. `scp` 回主机，`python3` 算 peak/rms；若仍全零：
   - 复核 PDM clk 是否有波形（示波器不可用，只能看寄存器/OE）
   - 试 DT `pinctrl-0=<&cdc_pdm_default>`（重出 boot.img）
   - 试把 DEC1 MUX 换成 ADC2/ADC3 排除模拟前端
8. 卡死应急：电源键长按；pstore 只会留下重启前最后一段（`/sys/fs/pstore`），
   重要 dmesg 先 `dmesg > /tmp/dmesg-$(date +%s).txt` 再操作

## 8. 构建与部署命令

模块（在 `work/ksrc`）：

```sh
sudo env PATH=/usr/lib/llvm-15/bin:/usr/bin:/bin make ARCH=arm64 LLVM=1 \
  M=sound/soc/qcom/qdsp6 modules
sudo env PATH=/usr/lib/llvm-15/bin:/usr/bin:/bin make ARCH=arm64 LLVM=1 \
  M=sound/soc/codecs/sdm660-cdc modules
sudo env PATH=/usr/lib/llvm-15/bin:/usr/bin:/bin make ARCH=arm64 LLVM=1 \
  M=sound/soc/qcom modules
```

boot.img（当前已刷 `artifacts/boot.pdm-route.img`，sha256
`14b3545cb700d618ca8edb6abf9475dceeeb85f53b8b287bbb1d40ea86ba9b5b`）：

```sh
export CMDLINE='console=tty0 clk_ignore_unused pd_ignore_unused panic=0 msm_rtb.filter=0x237 lpm_levels.sleep_disabled=1 swiotlb=1 cpuidle.off=1 arm_smmu.disable_bypass=0 pmos_root_uuid=9ad433f1-d3e8-40b0-9825-d8033ae9ff21 earlycon=ramcon,0x17df00000,64K console=ramcon0'
scripts/build-boot-fast.sh --img work/ksrc/arch/arm64/boot/Image.gz \
  --initrd /tmp/opencode/initrd-adsp.img \
  --dts work/ksrc/arch/arm64/boot/dts/qcom/sdm710-meizu-x8.dts \
  --cmdline "$CMDLINE" --out artifacts/boot.<name>.img
```

刷机：`dd if=... of=/dev/disk/by-partlabel/boot bs=1M conv=fsync`。
**禁止 fastboot oem edl、禁止刷 stock boot。**

## 9. 文件/常量备忘

- 端口：`LPI_MI2S_RX_0=137`(0x102e)、`LPI_MI2S_TX_3=144`(0x1035)
- clock id：`INT_MCLK_0=0x305`、`INT0_MI2S_IBIT=0x10f`、
  `INT3_MI2S_IBIT=0x112`；`MI2S_BCLK_RATE=1536000`、`CODEC_MCLK_RATE=9600000`
- 数字 codec：`CLK_TX_CLK_EN_B1_CTL=0x18`、`CLK_MCLK_CTL=0x24`、
  `CLK_PDM_CTL=0x28`、`TOP_CTL=0xA4`、`CONN_TX_B1_CTL=0x1A0`
- 模拟 codec：`MASTER_BIAS_CTL=0xf146`、`MICB_1_EN=0xf140`、
  `DIG_CDC_RST=0xf046`、`DIG_CDC_TOP_CLK_CTL=0xf048`、`ADC1=0xf160`
- changed files：
  - `work/ksrc/sound/soc/qcom/sm8250.c`（TX MCLK）
  - `work/ksrc/sound/soc/codecs/sdm660-cdc/msm-analog-cdc.c`
    （audio_map + startup mclk enable）
  - `work/ksrc/x8-lpi-mux/`（新模块）
- 部署位置：`/home/user/audmod/`（load.sh + 模块）、
  `/lib/modules/7.1.3-sdm670/sound/soc/{qcom/qdsp6,codecs}/`
- X8DBG 打点：`q6afe.c`、`q6afe-dai.c`、`q6adm.c`、`q6routing.c`、
  `q6asm-dai.c` 里的 `dev_err`，**勿删**（后续还要用）

## 10. 待办

- [ ] 设备重启后按 §7 验证 x8-lpi-mux
- [ ] 若无效：DT 给 `msm_dig_codec` 加 `pinctrl-0=<&cdc_pdm_default>`
- [ ] 若仍无效：核对 PM660L PDM 侧的 OE/pull 与 stock 差异（用 stock
      `audio_pinctrl_lpi` 的寄存器 dump 对照）
- [ ] 播放侧遗留：TFA 无 I2S 时钟（NOCLK=1、PLLS/CLKS/SWS=0），怀疑同为
      LPI 引脚 mux 问题，可在 PDM mux 验证时顺带观察 INT0 gpio8-11
- [ ] 听筒（analog EAR）无声仍未解决

## 9. 2026-10-29 实测：PDM mux 已生效但仍全零 → 根因改判为「麦不在 PM660L」

### 9.1 LPI TLMM 写入的关键条件

- `/dev/mem` 读被内核拒绝（`dd: /dev/mem: Bad address`），设备无 `devmem`。
- `x8-lpi-mux.ko`（v1，写 6 个 pin）insmod 成功但读回全是 `0x1`：
  **没有音频会话时 LPI TLMM 不可写**（写被硬件丢弃）。
- 在 `arecord` 会话激活时加载 v3 模块（正确编码：
  `func<<2 | (mA/2-1)<<6 | BIT(9)`，output-low），6 个 pin 全部
  `readback OK`，pre 值 `0x401`（下拉+bit10）：
  - gpio18 cfg=0x248 (func2)，gpio19=0x24c (func3)，gpio20=0x2c8
    (func2,ds8)，gpio21=0x248，gpio23/25=0x244 (func1)。
  - 与 mainline `pinctrl-lpass-lpi` 对 `cdc_pdm_default` 的写法逐位一致
    （驱动的硬件 function = 组内 funcs[] 下标，非 functions[] 枚举）。
- **教训**：v2 模块全 32 pin dump 时读未实现寄存器会挂死总线
  （整机无响应，需电源键）。只允许碰目标 6 个 pin。
- 副作用：杀掉 `x8-kmsg-console`（它解绑了 fbcon）会黑屏，恢复用
  `sh /etc/local.d/05-kmsg-console.start`。

### 9.2 mux 生效后仍全零

- 录 15s：`peak=0 rms=0`（2880044B，48k stereo）。
- DAPM 全链路 On：AMIC1→ADC1_INP1→ADC1→ADC1_OUT→PDM Capture（模拟侧）、
  ADC1_IN→DEC1 MUX→I2S TX1→AIF1 Capture（数字侧）。
- 模拟 codec 数字 CDC：`0xf046=0x80`、`0xf048=0x0c`、`0xf049=0x20`、
  `0xf04a=0x10`、`0xf050=0x00`（CONN_TX1 已使能）；数字 codec：
  `0x18=0x01`、`0x1c=0x04`、`0x24=0x01`、`0x28=0x03`。
  即 PM660L ADC→PDM→LPASS 的软件链路全部打开，但样本仍为 0。

### 9.3 根因改判：手持麦接在 WCD9341（Tavil）上

对照 stock DTS（`research/dts-extracted/m1852-stock.dts`）：

```
tavil_codec (qcom,tavil-slim-pgd = WCD9341, SLIMbus)
  AMIC5 ← MIC BIAS3 = "Handset Mic"
  AMIC2/3/4 ← MIC BIAS2 = 耳机/ANC
  DMIC0..5 ← MIC BIAS1/3/4 = 数字麦
```

即 **X8 的麦克风全部接在 WCD9341 上，PM660L 的 AMIC1/2/3 没有接麦**。
此前一直调试的 PM660L→PDM→LPASS 录音链路在硬件上就是无源的，
**mux 做得再对也不可能出信号**。§2/§5 的链路假设需要修正。

X8 的 mainline DTS 其实已经预置了 SLIMbus NGD + WCD9341 节点
（`slimbam@62d84000`、`slim-ngd@62dc0000`、`slim217,250`、
reset-gpios=&lpi_tlmm 29、interrupts=&tlmm 80），但：

| 项 | 状态 |
| --- | --- |
| `CONFIG_SLIMBUS=y` / `QCOM_BAM_DMA=y` | 已开 |
| `CONFIG_SLIMBUS_QCOM_NGD_CTRL` | **.config 未开**（但树里已有旧 `slim-qcom-ngd-ctrl.ko`） |
| `CONFIG_MFD_WCD934X=m`、`SND_SOC_WCD934X=m`、`REGMAP_SLIMBUS=m`、`GPIO_WCD934X=m` | 已开，模块已构建 |
| 设备当前 | `/sys/bus/slimbus/devices` 为空，slim/wcd 模块未加载 |
| 机器驱动 `sm8250.c` | **无 SLIMBUS_* 后端 case**（DTS 注释早已指出，需从 apq8096.c 移植约 50 行） |

结论：录音要出真数据，必须走 **WCD9341 SLIMbus bring-up**，
PM660L 录音路线到此为止（保留代码不删，仅记录为不可用）。

### 9.4 下一步（WCD9341 路线）

1. 开 `CONFIG_SLIMBUS_QCOM_NGD_CTRL=m`，仅编 `drivers/slimbus` 模块
   （内核镜像不用重刷，slimbus 核心已 builtin）。
2. insmod `slim-qcom-ngd-ctrl.ko`，看 `/sys/bus/slimbus/devices` 是否
   枚举出 `217:250`（WCD9341）；DTS 里 BAM 通道号/iommu sid 是猜的，
   枚举失败要先修 DTS（`slimbam` dmas、iommus 0x1826/0x182d）。
3. 加载 `mfd/wcd934x.ko`、`snd-soc-wcd934x.ko`、`regmap-slimbus.ko`、
   `gpio-wcd934x.ko`，确认 codec regmap 可读。
4. `sm8250.c` 增加 SLIMBUS_0_TX/RX 后端与 mclk 设置（参考 apq8096.c /
   sdm670-google-common.dtsi），X8 sound 节点加对应 dai-link；
5. mixer 走 AMIC5 + MIC BIAS3（或 DMIC 路线），arecord 验证。

## 10. 2026-10-29 晚：根因确认 + mainline codec 栈切换，录音打通

### 10.1 §9 结论撤销与真根因

- stock DT 中 `tavil_codec`（WCD9341）`status = "disabled"`；实际启用的声卡是
  `qcom,sdm670-asoc-snd` / model `sdm660-asoc-snd`，codec = `msm-dig-codec` +
  `analog-codec`（PM660L SPMI USID 3 的 `analog-codec@f000`）。§9.3 的
  "麦在 WCD9341" 判断错误，麦就在 PM660L。
- vendor 栈（`sound/soc/codecs/sdm660-cdc/`）的 `msm-digital-cdc.c` **没有实现
  LPASS PDM RX（采集）路径**：驱动里只有 `PDM_OUT_RX*`（播放）和
  DEC1..5→I2S TX（DMIC）链，没有 mainline 驱动里的 `LPASS_PDM_TX` 输入、
  `ADC1/2/3 ← LPASS_PDM_TX` 路由，也没有 PDM RX 的寄存器/时钟使能。
  AFE INT3 MI2S TX 因此只能收到数字零。这与 vendor 栈上"偏置/ADC/DAPM 全 On、
  PDM_CTL=0x03、TX_I2S_CTL=0x13、样本仍全零"完全吻合。

### 10.2 切换方案（sargo 同款 mainline 栈）

- PM660L codec 在 SPMI **USID 3**（stock `pm660l@3`），而 mainline
  `pm660l.dtsi` 的 `pm660l_codec` 挂在 USID 2（另一颗 PM660L），不能直接用。
  在 X8 DTS 的 `&spmi_bus / pmic@3` 下新增 `pm660l_codec3: audio-codec@f000`：
  compatible `"qcom,pm660l-wcd-analog-codec","qcom,pm8953-wcd-analog-codec"`，
  供电 L10A 1.8 / L1B 0.925 / L7B 3.125，micbias1/2-ext-cap，
  `qcom,micbias-lvl = <2500>`。
- 启用 mainline `&lpass_codec`（62ec0000，msm8916-wcd-digital）。它要求
  `"ahbix-clk"`（ADSP 常开，vendor 栈从不 gate）和 `"mclk"`：补一个 19.2MHz
  fixed-clock 当 ahbix，并 `assigned-clock-rates = <9600000>`（否则 probe 的
  prepare 会拿 19.2MHz 去调 AFE CLOCK_SET，返回 -22）。
- sound 卡（`qcom,sdm660-sndcard`，sm8250.c）INT0/INT3 link 的 codec 改为
  `<&pm660l_codec3 N>, <&lpass_codec N>`；routing 用 sargo 风格：
  `"Analog PDM_RX1" ← "Digital PDM_RX1"` 等，采集关键
  **`"Digital LPASS_PDM_TX" ← "Analog PDM_TX"`**，
  `"Analog AMIC1" ← "Analog MIC BIAS External1"`、AMIC2←External2、
  AMIC3←External1。
- 新模块 `snd-soc-msm8916-analog.ko` / `-digital.ko`
  （`CONFIG_SND_SOC_MSM8916_WCD_ANALOG=m`，DIGITAL 原本已 =m），
  `load.sh` 在 snd-soc-sm8250 之前 insmod。
- vendor 栈的 SEC MI2S + TFA9874 扬声器 link 保留不动；kernel Image 不变，
  只改 DTB。

### 10.3 结果

- 启动：`card0 = Meizu-X8 [sdm660]`；analog codec
  `PMIC REV: 0 CODEC Version: 4`；`Meizu-X8 Headset Jack` input 注册
  （MBHC 已工作）。
- 听筒：`LPI_MI2S_RX_0 Audio Mixer MultiMedia1=1`、`Digital RX1 MIX1 INP1=RX1`、
  `Analog RDAC2 MUX=RX1`、`Analog EAR_S=Switch`，aplay hw:0,0 出声。
- 麦克风：`MultiMedia1 Mixer LPI_MI2S_TX_3=1`、`Digital DEC1 MUX=ADC1`、
  `Analog ADC1 Volume=8`；扬声器放 1kHz（hw:0,1）同时 arecord：
  **peak=1490 rms=695 g1k=348**（增益 0 时安静房间 peak=4）。声学环回成功，
  录音打通。
- 关键控件名（mainline 有 Analog/Digital 前缀）：`Digital DEC1 MUX`(ADC1)、
  `Analog ADC1 Volume`(0..8, 6dB/step)、`Analog RDAC2 MUX`、`Analog EAR_S`、
  `Digital RX1 MIX1 INP1`。
- artifacts：`boot.maincdc3.img`
  （sha256 `2e6a9183b194f33ad82a01692dfc6e63bf2a5dc5140003f9f3b8011bb3381a08`）；
  模块在 `/home/user/audmod/snd-soc-msm8916-{analog,digital}.ko`。

### 10.4 稳定性事件（2026-10-29 下午）

- 环回声学测试（扬声器 1kHz + 麦克风采集）结束约 5–10 分钟后，设备**自重启**
  （用户远程确认非手动操作；设备无 RTC，时钟停在 1970，无法精确对时）。
- 当前 boot 干净：无 panic/oops、pstore 为空、声卡开机自动恢复。
- **PON 寄存器实测**（读法：临时模块 `x8_pon_reason.ko` 经 pon@800 父设备的
  spmi regmap 读 PM660 GEN2 PON，base 0x800）：
  - `PON_OFF_REASON`(0x8C7)=0x80：本次走 **POFF 正常序列**，非 FAULT/S3 序列
  - `POFF_REASON1`(0x8C5)=0x02：**PS_HOLD（MSM/APSS 控制的关机/复位）**
  - `PON_REASON`(0x8C0)=0x11：本次上电 = Hard Reset(bit0) + USB 插入(bit4)，
    无电源键位 → 不是用户按键、是硬复位后自动上电
  - `FAULT_REASON1`(0x8C8)=0x40：UVLO(bit22) 是**历史粘滞位**（此前测试可能
    触发过真实 UVLO），本次复位未走 fault 序列，不能归因于它
  - 电池 4.22V / 99% / Good，充电器 Full → **排除电池欠压/PMIC UVLO**
- 判断：**SoC 侧主动拉低 PS_HOLD 的硬复位**（类似子系统 fatal → SCM 系统
  复位），不是电池/PMIC 供电不足（唯一不能排除的是 SoC 自身轨道瞬跌，
  该情形 PMIC 不记 UVLO）。APSS 看门狗 watchdog0 与 PMIC 狗 watchdog1
  当时均未武装（bootstatus=0、nowayout=0、无喂狗进程），排除看门狗。
- 复现测试（用户在场 + 先武装 PMIC PON WDT + `x8-wdt-pet 60 &`）时重点看：
  采集结束后的 teardown 阶段 ADSP/LPASS 是否报错、LPI keeper 是否在
  重停靠引脚，以及 `/sys/kernel/debug/remoteproc/*/...` 状态。
- 下次测试前：先按 `research/GPS_LOC_2026-10-29.md` §3 武装 PMIC PON WDT
  （`x8-wdt-pet 60 &`），并保持用户在场。未复现前不要无人值守跑长时间
  播放/采集组合。

### 10.5 遗留

- 听筒/耳机主观确认；3.5mm 插拔（MBHC 阈值先用 sargo 的
  75/150/237/437/437）。
- TFA 0x10/0x11 播放中读取（tools/tfareg2 在 /tmp 已丢，需重建）。
- UCM/默认路由：把 DEC1 MUX/ADC1 Volume/MM1 采集路由写进 autostart 或 UCM。
- AMIC2/AMIC3（耳机麦/副麦）验证。

## 2026-10-30 复验

- 控件全对（`MultiMedia1 Mixer LPI_MI2S_TX_3=1`、`Digital CIC1 MUX=AMIC`、
  `Digital DEC1 MUX=ADC1`、`Analog ADC1 Volume=6dB`）时 `arecord` 仍全零
  （240000 帧 peak=0/rms=0）；autostart 还漏设 `Digital CIC1 MUX`。
- 下一步：查 DAPM 里 AMIC1/ADC1 是否上电（debugfs 实际路径
  `/sys/kernel/debug/asoc/<card>/dapm/`），以及 LPI TX3 时钟/PDM 路径。
