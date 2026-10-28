# x8-lpi-fast7 — LPI 引脚 keeper（扬声器出声的关键）

Meizu X8 的 SEC MI2S 走 LPI TLMM gpio8-11，ADSP 在端口启动/空闲时会把这些
引脚写回停车状态（func1/输入），功放 TFA9874 就收不到 BCK/WS。本模块每 2ms
把以下引脚重新 mux 回 stock 配置（并写 VALUE ack）：

| pin | 功能 | 配置 |
|-----|------|------|
| 8 | i2s1_clk（SEC BCK） | func3 ds8 out |
| 9 | i2s1_ws（SEC WS） | func3 ds8 out |
| 10 | i2s1_d0（SD0） | func4 ds8 out |
| 11 | i2s1_d1（SD1） | func2 ds8 out |
| 18/19/20 | PDM clk/sync/tx | func2/func3/func2 |
| 21/23/25 | PDM rx | func2/func1，输入 |

**与旧版 (`x8-lpi-fast5`) 的唯一关键区别：不设 duration，永久运行。**
旧版 `duration_ms=600000` 到期后停止 → 下一次播放时引脚被 ADSP 停车 →
功放 AREF/CLKS=0 → 静音（本次无声问题的真正根因）。

注意：LPASS 空闲时 LPI TLMM 的寄存器写入会被丢弃（cfg 读回 0/1）；
只有播放期间 LPASS 激活后才写得进去。所以 keeper 必须全程在跑。

debugfs：`/sys/kernel/debug/x8-lpi-fast7/state`，每引脚给出
`cfg_want/cfg_live`、VALUE 采样（`trans`/`high`）、被抢次数 `parks`。

```
insmod x8-lpi-fast7.ko
cat /sys/kernel/debug/x8-lpi-fast7/state
```

`x8-lpi-fast7.ko` 即预编译模块（258392B）；`load.sh` 已内置加载，
`/etc/local.d/15-x8-audio.start` 开机自动执行 load.sh。
