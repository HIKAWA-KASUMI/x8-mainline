# tfa98xx（NXP TFA9874 驱动，X8 适配）

源码：NXP TFA98xx 驱动 v6.7.14（`src/`、`inc/`），out-of-tree 编译：

```
make -C <kernel-tree> ARCH=arm64 LLVM=1 M=$PWD modules
```

## 本仓库内的修改

`snd_soc_add_component_controls()` 注册的普通 MIXER 控件（vstep/stop/
calibration）在 `tfa98xx_info_vstep`、`tfa98xx_get_vstep`、
`tfa98xx_set_vstep`、以及 stop/cal 控件里用
`snd_soc_dapm_kcontrol_to_component(kcontrol)` 取 component —— 该函数只适用
DAPM kcontrol（private_data=widget），对这些控件会把 component 当 widget
解引用，`NULL+8` 内核 oops 并卡死声卡 control 锁（之后所有 amixer 调用挂起）。

已改为 `snd_kcontrol_chip(kcontrol)`（见 `src/tfa98xx.c`）。

## 固件容器（重要）

`/lib/firmware/tfa98xx.cnt` 必须是 **stock vendor 的真容器**
`/vendor/firmware/mono.cnt`（9862B，
md5 `4edb085d02818f7d422d9bc78fee97f0`，profile `music.48000`）。
主线仓库常见的 `tfa98xx.cnt` 是 644B 的 dummy（`9871_dummy.patch`），
加载后功放不会真正工作。

```
# 从 stock vendor 分区取出并安装
mount -o ro /dev/disk/by-partlabel/vendor /mnt/v
cp /mnt/v/firmware/mono.cnt /lib/firmware/tfa98xx.cnt
sync && reboot     # 驱动在 probe 时加载容器
```

## 预编译模块

`snd-soc-tfa98xx.ko`（md5 `ffc9e80bd161671e978e843dd6be8b96`），
加载顺序见 `rootfs`/audmod 的 load.sh（TFA 在 q6afe/q6routing/sm8250 之后）。
