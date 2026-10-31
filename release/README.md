# release 镜像

本目录保存已在 Meizu X8 上验证过的 `boot.img`，用于重建和回退。镜像较大，
不要用它们替代源码构建流程。

| 镜像 | 用途 |
| --- | --- |
| `boot.cpufreq-2.img` | 当前推荐：v24.06 initrd 修复 + CPU 调频；见 README 与 `docs/CPUFREQ_2026-10-30.md` |
| `boot.cpufreq-1.img` | CPU 调频上一版，保留作回退 |
| `boot.maincdc3.img` / `boot.maincdc3-fixed.img` | mainline msm8916-wcd codec / 音频路线 |
| `boot.gpu-4.img` / `boot.gpu-guard.img` | GPU 固件内嵌 / debugfs 崩溃保护补丁 |
| `boot.tfa-sec3.img` | TFA9874 扬声器阶段镜像 |
| `boot.wifi-staged5.img` | WiFi 固件分期加载阶段 |
| `boot.power-2.img` | 电池/电源阶段 |
| `boot.drm-2.img` / `boot.drm-5.img` / `boot.drm-6.img` | DRM/显示阶段 |
| `boot.screen-1.img` | 屏幕控制阶段 |

`SHA256SUMS.release` 是对应校验和。刷写前先核对；不要把未验证的本地构建
与这里的历史镜像混用。
