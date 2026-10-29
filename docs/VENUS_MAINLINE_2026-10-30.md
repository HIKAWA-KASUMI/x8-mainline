# Venus 视频硬解/硬编（2026-10-30）

## 结论

- `/dev/video0` = 解码器：`H264` / `VP80` / `VP90` / `HEVC` / `MPG2` →
  `NV12`（另有 `Q08C` 压缩捕获格式）。
- `/dev/video1` = 编码器：`NV12` → `H264` / `VP80` / `HEVC`。
- 320x240 NV12 60 帧 → H.264 → 解码回 NV12 60 帧，往返通过，
  GStreamer 正常收到 EOS（exit 0）。
- 编+解**并发会话**（同一 pipeline 里 `v4l2h264enc ! v4l2h264dec`）
  已修复：H.264 / HEVC / VP8 并发均 exit 0（补丁 26）。
- VP9 硬解通过（软件 `vp9enc` → `v4l2vp9dec`，30 帧 exit 0）；
  VP8 硬解通过（`v4l2vp8enc ! v4l2vp8dec`）。
- MPEG2 硬解可用，但 stock 固件不支持 OPB（secondary output），
  必须用 `Q08C`（UBWC）单输出，且 GStreamer 的 `v4l2mpeg2dec`
  只暴露 NV12，无法直接使用（补丁 24 的 MPEG2 特例 + 自写 V4L2
  测试程序验证）。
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
- 固件里能看到 `MPEG2 Decode Session Created`，MPEG2 会话可建立；
  限制在输出路径（不支持 OPB），不是编解码器缺失。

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
- 补丁：
  - `24-..._vdec.c.patch`：EOS 哨兵 + MPEG2 单输出特例
  - `25-..._venc.c.patch`：EOS 哨兵
  - `26-..._pm_helpers.c.patch`：并发会话固定核心映射

## 验证

```
# H.264 编码 60 帧
gst-launch-1.0 -q videotestsrc num-buffers=60 \
  ! video/x-raw,format=NV12,width=320,height=240,framerate=30/1 \
  ! v4l2h264enc ! h264parse ! filesink location=/tmp/venus.h264

# H.264 解码
gst-launch-1.0 -q filesrc location=/tmp/venus.h264 \
  ! h264parse ! v4l2h264dec ! filesink location=/tmp/out.yuv

# 并发编+解（H.264；HEVC/VP8 同理换元素）
gst-launch-1.0 -q videotestsrc num-buffers=30 \
  ! video/x-raw,format=NV12,width=320,height=240,framerate=30/1 \
  ! v4l2h264enc ! v4l2h264dec ! fakesink sync=false

# VP9 硬解（软件编码器生成 VP9 流）
gst-launch-1.0 -q videotestsrc num-buffers=30 \
  ! video/x-raw,format=I420,width=320,height=240,framerate=30/1 \
  ! vp9enc ! v4l2vp9dec ! fakesink sync=false
```

- H.264：编码输出 402,872 B；解码输出 8,847,360 B =
  60 × 147,456（NV12，stride 384、height 256 对齐）；GStreamer exit 0。
- HEVC：`v4l2h265enc` 编 30 帧到文件 → `h265parse ! v4l2h265dec`
  单独解码，exit 0。
- VP8：`v4l2vp8enc` 编码 exit 0；`v4l2vp8enc ! v4l2vp8dec` 并发解码 exit 0。
- VP9：`vp9enc ! v4l2vp9dec`（30 帧）exit 0。
- 并发 H.264 / HEVC / VP8（enc+dec 同一 pipeline）exit 0，
  无 `session error`；单会话编码/解码回归通过。
- MPEG2：`ffmpeg -f lavfi -i testsrc2=size=320x240:rate=30 -t 1
  -pix_fmt yuv420p -c:v mpeg2video -f mpeg2video /tmp/test.m2v`
  生成 30 帧样本；自写 V4L2 m2m 程序（OUTPUT=MPG2，CAPTURE=Q08C）
  解码出 30 帧 + 1 个空 LAST 标记，exit 0，输出非零 UBWC 数据。
- `v4l2-ctl -d /dev/video0 --list-formats-out` 与 `--list-formats`
  输出与上面格式列表一致。
- 工具：`apk add v4l-utils gst-plugins-base gst-plugins-good
  gstreamer-tools`（`gst-launch-1.0` 在 `gstreamer-tools` 包，不在
  `gstreamer` 主包）。VP9 用 gst 的 `vp9enc`（`vpx` 插件），
  不需要 `vpx-tools`（Alpine 无此包）。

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

## 并发会话（补丁 26）

现象：第二个会话 setup 时报
`session error: event id:100e (2002)`；0x100e =
`HFI_ERR_SESSION_CMDSIZE`，data2 0x2002 =
`HFI_PROPERTY_CONFIG_VIDEOCORES_USAGE`。H.264/VP8/HEVC 都复现；
单会话正常。

根因：stock 5.0-00073 固件在已有活跃会话时拒绝
`VIDEOCORES_USAGE`（驱动按负载动态选核的 HFI 属性）。

修复（`pm_helpers.c` `decide_core()`）：固定硬件映射
（decoder → `VIDC_CORE_ID_1`，encoder → `VIDC_CORE_ID_2`），
直接 `return 0`，不再发 `VIDEOCORES_USAGE`，让固件走默认核。

验证：H.264 / HEVC / VP8 的 `v4l2enc ! v4l2dec` 并发 pipeline
均 exit 0；单会话编/解回归通过。代价是失去基于负载的动态选核
（本机固件本来也不接受该属性）。

## MPEG2 输出特例（补丁 24）

现象：MPEG2 会话能建立，固件也报 sufficient resources
（320x256），但不回帧；开调试后固件报
`OPB is not supported in MPEG2 Decoder`（session error 0x1008）。
即 stock 固件的 MPEG2 解码器不支持 OPB（`HFI_BUFFER_OUTPUT2`），
只支持单个 `HFI_BUFFER_OUTPUT`。

上游驱动对 V4 强制走 UBWC DPB + 线性 OPB 的分层路径，MPEG2 必失败。
修复：`vdec_output_conf()` 对 `HFI_VIDEO_CODEC_MPEG2` 走单输出：

```
opb_buftype = HFI_BUFFER_OUTPUT;
opb_fmt     = HFI_COLOR_FORMAT_NV12_UBWC;
dpb_fmt     = 0;
```

因此捕获端必须是 `Q08C`（UBWC）。GStreamer 的 `v4l2mpeg2dec`
src caps 只有 NV12（插件不认 Q08C），走标准 NV12 播放路径不可用；
验证用自写 V4L2 m2m 程序（OUTPUT=MPG2，CAPTURE=Q08C，
处理 V4L2_EVENT_SOURCE_CHANGE，`VIDIOC_DECODER_CMD STOP` 触发 EOS）。
30 帧样本解出 30 帧 + 1 个空 LAST 标记，UBWC 数据非零。

注意：`v4l2-ctl --set-fmt-video=...Q08C` 的流式路径会在
source-change 事件前做 `VIDIOC_G_FMT(capture)`，被驱动的
`vdec_check_src_change()` 以 EINVAL 拒绝（工具时序问题），
不要拿它当 MPEG2 验证工具。

## 限制 / 未做

- MPEG2 只有 Q08C 单输出路径；标准 NV12/GStreamer 播放器用不了，
  需要应用侧支持 UBWC 或自行转换。
- 并发为固定核映射（补丁 26）；固件拒绝 `VIDEOCORES_USAGE`，
  无法按负载动态选核。
- 未测高码率/4K/功耗；无桌面 compositor，未接 kmssink 播放。
- EOS/并发/MPEG2 修复均为本地补丁（未上报 upstream）；
  换用新版 venus 固件前不要删除。
- 与音频/传感器子系统无耦合；venus 固件走 SCM PAS（PAS id 9），
  不涉及 ADSP，崩溃自救路线不受影响。
