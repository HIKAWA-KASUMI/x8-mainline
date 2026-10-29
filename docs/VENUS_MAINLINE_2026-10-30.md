# Venus 视频硬解/硬编（2026-10-30）

## 结论

- `/dev/video0` = 解码器：`H264` / `VP80` / `VP90` / `HEVC` / `MPG2` →
  `NV12`（另有 `Q08C` 压缩捕获格式）。
- `/dev/video1` = 编码器：`NV12` → `H264`。
- 320x240 NV12 60 帧 → H.264 → 解码回 NV12 60 帧，往返通过，
  GStreamer 正常收到 EOS（exit 0）。
- 本机 stock 固件 `VIDEO.VE.5.0-00073-PROD-1.172920.1`（2018-11-13）存在
  EOS quirk：驱动对 V4 发 `device_addr=0` 的 empty EOS buffer 会被固件忽略，
  DPB 尾部帧不回传、STOP 永久等待。需要 `kernel/patches/24,25`
  （V4 改发 `0xdeadb000`）。

## 硬件与固件

- DTS：`&venus { status = "okay"; firmware-name =
  "qcom/sdm710/m1852/venus.mbn"; }`。stock p12 boot 镜像里的真实 X8 DTB
  同样使用 `compatible = "qcom,sdm845-venus-v2"`（AR50 / HFI 4xx），
  与 mainline `sdm670.dtsi` 一致。
- 固件在 **modem 分区**（vfat，initrd 挂到 `/firmware`）：
  `/firmware/image/venus.mdt` + `venus.b00..b04`（split MBN）。
- `qcom_mdt_load()` 按 basename 替换扩展名找分段，所以 DTB 里的
  `venus.mbn` 实际解析为 `venus.mdt` + `venus.b00..b04`。
- 根因目录 `/lib/firmware/qcom/sdm710/m1852/` 原本没有 venus 文件
  （initrd 的 staging 只作用于 initramfs，不落到 rootfs）。加载脚本创建
  指向 `/firmware/image/venus.*` 的符号链接即可。
- 固件版本字符串（`strings venus.b02`）：
  `QC_IMAGE_VERSION_STRING=VIDEO.VE.5.0-00073-PROD-1.172920.1`。

## 内核与模块

- 配置：`CONFIG_VIDEO_QCOM_VENUS=m`；依赖 `VIDEO_DEV`,
  `V4L2_MEM2MEM_DEV`, `VIDEOBUF2_*` 均为 `=m`；`QCOM_MDT_LOADER=y`,
  `SDM_VIDEOCC_845=y`（venus/vcodec GDSC 与时钟由内置 videocc 提供）。
- 模块栈（依赖顺序）：
  `mc` → `videodev` → `videobuf2-common` → `videobuf2-v4l2` →
  `videobuf2-memops` → `videobuf2-dma-contig` → `v4l2-mem2mem` →
  `venus-core` → `venus-dec` → `venus-enc`。
- 部署：`/home/user/venusmod/`（预构建包 `modules/venus/`），
  开机 `/etc/local.d/16-x8-venus.start` 调用 `load-venus.sh`。
- 探针日志：`qcom-venus aa00000.video-codec: non legacy binding`；
  重载模块时会打印 genpd `Error -2 creating of_node link`，仅重载路径出现，
  不影响功能。

## 验证

```
# 编码 60 帧
gst-launch-1.0 -q videotestsrc num-buffers=60 \
  ! video/x-raw,format=NV12,width=320,height=240,framerate=30/1 \
  ! v4l2h264enc ! h264parse ! filesink location=/tmp/venus.h264

# 解码
gst-launch-1.0 -q filesrc location=/tmp/venus.h264 \
  ! h264parse ! v4l2h264dec ! filesink location=/tmp/out.yuv
```

- H.264：编码输出 402,872 B；解码输出 8,847,360 B =
  60 × 147,456（NV12，stride 384、height 256 对齐）；GStreamer exit 0。
- HEVC：`v4l2h265enc` 编 30 帧到文件 → `h265parse ! v4l2h265dec`
  单独解码，exit 0。
- VP8：`v4l2vp8enc` 单独编码 exit 0；解码需要 IVF/WebM 样本，未验证。
- 编解码**并发**（同一 pipeline 里 `v4l2h264enc ! v4l2h264dec`）失败：
  第二个（解码）会话 setup 时报 `session error: event id:100e (2002)`，
  H.264/VP8/HEVC 都复现；单会话编或解正常。疑为 stock 5.0-00073 固件
  的多会话限制（或驱动 HFI 属性包兼容性），待查。
- VP9/MPEG2 解码未验证（格式已枚举）。
- `v4l2-ctl -d /dev/video0 --list-formats-out` 与 `--list-formats`
  输出与上面格式列表一致。
- 工具：`apk add v4l-utils gst-plugins-base gst-plugins-good
  gstreamer-tools`（`gst-launch-1.0` 在 `gstreamer-tools` 包，不在
  `gstreamer` 主包）。

## EOS quirk（本机固件特有）

现象（无补丁）：

- 解码 60 帧的流只写出 45 帧，GStreamer 停在
  `Waiting for decoder stop`（`VIDIOC_DECODER_CMD STOP` 后永远等不到
  `V4L2_BUF_FLAG_LAST`）。
- 编码 60 帧只产出 45 帧的流（尾部帧留在固件里）。

原因：`vdec.c` / `venc.c` 的 STOP 通过 empty input buffer +
`HFI_BUFFERFLAG_EOS` 通知固件。上游对 `IS_V4()` 一律发
`device_addr=0`；本机 5.0-00073 固件把 0 当作无效地址直接忽略，
既不 flush DPB 也不回 last buffer。

修复（`kernel/patches/24-drivers_media_platform_qcom_venus_vdec.c.patch`、
`25-..._venc.c.patch`）：V4 也发 `0xdeadb000` 哨兵；
Iris2 且固件 <= 1.0.87 的旧 quirk 仍然发 0。

修复后：编码 60 帧完整、解码 60 帧完整、GStreamer exit 0。

## 限制 / 未做

- 并发编+解会话不可用（见上）；单会话编/解已验证 H.264、HEVC。
- 未测高码率/4K/功耗；无桌面 compositor，未接 kmssink 播放。
- EOS 修复为本地补丁（未上报 upstream）；换用新版 venus 固件前不要删除。
- 与音频/传感器子系统无耦合；venus 固件走 SCM PAS（PAS id 9），
  不涉及 ADSP，崩溃自救路线不受影响。
