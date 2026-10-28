# GPU debugfs 状态转储崩溃：离线分析（2026-10-28）

本文是对 `research/GPU_ADRENO_615_2026-10-27.md` §4.2.1 遗留缺陷的离线排查
记录。设备当时卡死（录音侧 LPI pinctrl 事故），全程只用本地 vmlinux
（7.1.3-sdm670，带符号）+ 源码 + 上游 master 单文件对照。

结论先行：**调用链已逐层坐实到 `dc ivac` 指令；渲染路径无关，问题局限在
crashdumper 这块 1MB MSM_BO_WC GEM 的 DMA unmap。** 还差一个关键证据——
oops 里的**故障虚拟地址**——才能最终定性（stale/UAF vs IOVA/phys 混用）。
离线可以先把低风险防御补丁和 boot.img 准备好，验证要等设备恢复。

## 1. 崩溃栈逐层核对（vmlinux 反汇编）

oops 栈（`cat /sys/kernel/debug/dri/*/gpu`，打开即崩）：

```
dcache_inval_poc_nosync+0x40/0x58 (P)
dma_direct_unmap_sg+0x158/0x258
dma_unmap_sg_attrs+0x3c/0x190
put_pages+0x8c/0x128
msm_gem_free_object+0x1a0/0x288
msm_gem_kernel_put+0xa4/0x118
a6xx_gpu_state_get+0x20c0/0x2b30
msm_gpu_open+0x9c/0x120
```

| 栈帧 | 地址（System.map 基址） | 对应指令 | 结论 |
| --- | --- | --- | --- |
| a6xx_gpu_state_get+0x20c0 | 0xffff800080b84ab0 | `bl msm_gem_kernel_put` @0xffff800080b84aac 的返回地址 | 就是 `msm_gem_kernel_put(dumper->bo, gpu->vm)`（a6xx 分支，源文件 L1655） |
| put_pages+0x8c | 0xffff800080b4a4cc | `bl dma_unmap_sg_attrs` @...a4c8 的返回地址 | 走过 `sgt != NULL` + `flags & MSM_BO_WC` 检查 → `sync_for_cpu()` |
| dma_direct_unmap_sg+0x158 | 0xffff80008012b770 | `bl arch_sync_dma_for_cpu` @...b76c | **dma-direct** 路径（不是 dma-iommu、不是 swiotlb 分支） |
| dcache_inval_poc_nosync+0x40 | 0xffff800080044f28 | `dc ivac, x0`（循环体） | 对 `phys_to_virt(dma_to_phys(sg->dma_address))` 做 cache invalidate 时 CPU 一级翻译错误 |

反汇编细节：

- `put_pages` 里：`ldr x8,[x19,#392]`（pages）、`ldr x0,[x19,#400]`（sgt）、
  `ldrb w8,[x19,#370]; tbz w8,#1`（MSM_BO_WC=bit1），置位才走
  `dma_unmap_sg_attrs(dev = obj->dev->dev, sgt->sgl, sgt->orig_nents,
  DMA_BIDIRECTIONAL)`。
- 7.1.3 的 `dma_unmap_sgtable()` 传的是 **`sgt->orig_nents`**（不是
  `nents`）；`dma_map_sgtable()` 映射的也是 `orig_nents` 并回写
  `sgt->nents`。dma-direct 的 `map_sg` 不合并条目（返回 nents==orig_nents），
  所以正常情况下 map/unmap 是对称的。
- `dma_direct_unmap_sg()` 对每个 entry 用 `sg_dma_len(sg)`（= `dma_length`），
  **长度 0 的 entry 不会执行 `dc ivac`**。因此能触发 fault 的必要条件是：
  entry 的 `dma_address + dma_length` 非空，且 `phys_to_virt()` 出来的 VA
  没映射。

## 2. 已确认的硬件/软件事实

- 崩溃对象只有一个：`a6xx_crashdumper_init()` 里的
  `msm_gem_kernel_new(gpu->dev, SZ_1M, MSM_BO_WC, gpu->vm, &dumper->bo,
  &dumper->iova)`；`a6xx_gpu_state_get()` 结束时 put 一次。
- `msm_gem_kernel_new()` 顺序：`msm_gem_new` → `get_and_pin_iova`
  （`msm_gem_pin_vma_locked` → `get_pages()`，WC 时 `sync_for_device()`
  = `dma_map_sgtable()`，然后 `msm_gem_vma_map()` 进 GPU SMMU）→
  `msm_gem_get_vaddr()`（vmap）。
- 释放顺序：`msm_gem_put_vaddr` → `msm_gem_unpin_iova`（拆 GPU SMMU 映射）
  → `drm_gem_object_put` → `msm_gem_free_object` → `put_pages` →
  `sync_for_cpu` → `sg_free_table`。
- 映射设备 = 解映射设备 = `msm_obj->base.dev->dev`，即 DRM 设备
  `ae01000.display-controller`（msm_dpu）。
- 该设备的 DMA ops 是 **dma-direct**：
  - DT 中 `iommus = <&apps_smmu 0x880 0x8>, <&apps_smmu 0xc80 0x8>` 在
    **mdss 父节点**上，`display-controller@ae01000`（mdp 子节点）**没有**
    iommus → of_dma_configure 给 mdp 设备的是 direct ops。
  - `soc@0` 的 `dma-ranges = <0 0 0 0 0x10 0>` 是恒等映射 → `dma_to_phys`
    不偏移。
  - `msm_drv.c:1087` `dma_set_mask_and_coherent(master_dev, ~0)`（64 位），
    `swiotlb=1` 只在强制 bounce/超 mask 时才会用到，crashdumper 是 shmem
    普通页且段长 ≥4K，不会 bounce。
- 上游对照：`raw.githubusercontent.com` 取 master 的
  `drivers/gpu/drm/msm/msm_gem.c`（2026-10-28），`sync_for_device` /
  `sync_for_cpu` / `get_pages` / `put_pages` 的这段逻辑**与 7.1.3 相同**
  （master 只改了 residency/pin 记账等），**即上游还没有针对该崩溃的修复**。
- 因此，一个“正常 map 过”的 entry（dma_address = RAM phys、dma_len 正常）
  在 unmap 时不可能 fault。能 fault 的只有三类：
  1. **sgt 已被释放/复用**（UAF）或 `msm_obj->sgt` 指针被踩；
  2. entry 是**别的设备/别的 ops** 映射留下的值（如 SMMU IOVA），现在用
     dma-direct 去 unmap；
  3. entry 的 dma_len 超过实际段长，且段尾跨出线性映射（概率低）。

文档 §4.2.1 里“对已经释放的 sg 页做 cache 维护”的说法方向对，但**未证实**
（缺故障地址）。

## 3. 需要补的关键证据（设备恢复后第一件事）

```sh
dmesg -w > /tmp/gpu-oops.txt &
cat /sys/kernel/debug/dri/*/gpu
```

重点看 oops 头部：

```
Unable to handle kernel paging request at virtual address <FAULT_VA>
...
FSC = 0x?? 
```

判读方法：
- `FAULT_VA` 在 `PAGE_OFFSET`（`0xffff000000000000`）附近、且等于
  `PAGE_OFFSET - PHYS_OFFSET`（≈ `0xffff000000000000 - 0x80000000`）→
  unmap 到了 `dma_address=0/dma_len=非0` 或 phys 0 附近 → 未映射/陈旧 sgt；
- `FAULT_VA` 在 vmalloc 区（`0xffff8000...`）→ 大概率是 IOVA 当 phys 用；
- `FAULT_VA` 在线性映射**末尾之外**（`PAGE_OFFSET + 内存大小` 以后）→
  段长越界。
同时抓 `sgt->orig_nents/nents`、`dumper->iova`（GPU SMMU 的 IOVA）、以及
`/sys/kernel/debug/regmap` 无关；若 oops 没打全，用 netconsole/pstore。

## 4. 候选修复（离线可做，按风险排序）

### 方案 A（推荐，低风险）：给 msm_gem_object 记 DMA 映射状态

> **2026-10-28 已实现并出镜像**：见 §6.1。实现比下面的草案多了两点——
> 只对 non-IOMMU（dma-direct）设备做地址校验；校验覆盖 `orig_nents`
> （7.1.3 的 `dma_unmap_sgtable` 走 orig_nents），坏 entry 整表跳过并打印。

在 `include/linux/dma-buf.h`? 不——在 `msm_gem.h` 的 `struct msm_gem_object`
加 `bool dma_mapped;`，然后：

```c
static int sync_for_device(struct msm_gem_object *msm_obj)
{
	struct device *dev = msm_obj->base.dev->dev;
	int ret;

	ret = dma_map_sgtable(dev, msm_obj->sgt, DMA_BIDIRECTIONAL, 0);
	if (ret) {
		DRM_DEV_ERROR(dev, "dma_map_sgtable failed: %d\n", ret);
		return ret;              /* 不再忽略返回值 */
	}
	msm_obj->dma_mapped = true;
	return 0;
}

static void sync_for_cpu(struct msm_gem_object *msm_obj)
{
	struct device *dev = msm_obj->base.dev->dev;

	if (!msm_obj->dma_mapped)
		return;
	dma_unmap_sgtable(dev, msm_obj->sgt, DMA_BIDIRECTIONAL, 0);
	msm_obj->dma_mapped = false;
}
```

`get_pages()` 里 `if (flags & MSM_BO_WC) sync_for_device(...)` 改为检查
返回值（失败则回滚 `sgt`/pages 并返回错误）；`put_pages()` 不变（内部
判断标志）。这样：
- map 失败/被跳过 → 不会再拿未映射的 sgt 去 unmap；
- 不会重复 unmap；
- 对正常路径零行为变化。
**不能修复**真正的 sgt UAF，所以若 A 无效，说明是方案 2 类问题，需要
进一步抓内存破坏。

### 方案 B（绕过）：crashdumper 换分配标志

`a6xx_crashdumper_init()` 改 `MSM_BO_WC` → `MSM_BO_CACHED_COHERENT`
（CPU cached + GPU IOMMU_CACHE）。这样 `sync_for_device/cpu` 完全不执行，
崩溃路径消失。风险：GPU 可见性语义改变（脚本由 CPU 写、GPU 读），需要在
设备上验证 crashdump 数据是否仍然正确；且这是 debugfs 调试设施，不影响
渲染。

### 方案 C（仅取证，不建议合入）

临时把 `a6xx_gpu_state_get()` 里 crashdumper 的 `msm_gem_kernel_put()`
换成 `msm_gem_object_set_name` + 泄漏（不 put），确认崩溃是否只来自
unmap；仅用于定位，不留在树上。

### 方案 D：等上游

已确认 master 未修；若要等，跟踪 dri-devel 的 `msm_gem`/`crashdumper`
相关补丁。

## 5. 次要问题：`cx gdsc didn't collapse`

- 该消息出现在 hangcheck → `a6xx_recover()` 强制下电流程（GMU force
  off / cxpd 关闭）里，属于 recovery 的电源域检查超时。
- 但目前已知 **hangcheck 是读 debugfs 转储自己触发的**（§4.2.1），所以
  recovery 路径上的这个错误很可能是**次生现象**：先把 debugfs 崩溃修掉，
  再跑 60s 渲染 + 10 次启停，如果 `cx gdsc` 不再出现，就不必单独处理。
- 若仍出现，再查 `a6xx_gmu.c` 的 cxpd 关断时序（需要设备实测寄存器，
  纯离线只能读代码，无法确认 GDSC 硬件行为）。

## 6. 离线构建计划（设备恢复前可完成）

1. **已完成**：方案 A 补丁已打进 `work/ksrc`：
   - `drivers/gpu/drm/msm/msm_gem.h`：`struct msm_gem_object` 增加
     `bool dma_mapped;`
   - `drivers/gpu/drm/msm/msm_gem.c`：
     - `sync_for_device()` 改为返回 int，检查 `dma_map_sgtable()` 返回值，
       成功才置 `dma_mapped`；
     - 新增 `sg_dma_range_valid()`：对 `sgt->orig_nents` 每个非零长度
       entry，用 `dma_to_phys()` + `virt_addr_valid()` 校验首/末地址落在
       线性映射内；不合法就打印 `invalid dma sg[i]: dma=... phys=... len=...
       flags=...`；
     - `sync_for_cpu()`：未映射直接返回；`device_iommu_mapped()` 为假
       （dma-direct）时先校验，坏表打印 `skipping dma unmap of invalid sgt`
       并跳过 unmap；正常表照旧 unmap。
   - `make ARCH=arm64 LLVM=1 Image.gz` 已通过（vmlinux 仅 +3KB）。
2. **已完成**：`artifacts/boot.gpu-guard.img`
   （sha256 `e384ee638362ab0d8d25b92228b698a0f3f8123d19b8f6c4e3e54d53e3f5779c`，
   23,687,168B；Image.gz 13,897,449B + DTB tail 469,886B；CMDLine 与
   `boot.pdm-route.img` 完全一致；DTB 取自当前工作区 DTS，音频改动完整保留）。
   - 备注：已刷 `boot.pdm-route.img` 的 kernel section 是 15,411,224B
     （来自一棵更旧的 Image.gz，14,941,338B），与当前树的 vmlinux
     （371,519,240B，和旧的 371,516,000B 只差 3KB）对不上；新镜像改为
     由当前树完整重建，音频模块（=m，无 MODVERSIONS）与该内核同源，
     兼容性只会更好。新镜像里 kernel/DTS/initrd 三者自洽。
3. 设备恢复后：
   - 先刷回 `boot.pdm-route.img` 复现一次 oops（记录 FAULT_VA）；
   - 再刷 `artifacts/boot.gpu-guard.img`，验证 `cat gpu`：
     - 若不再崩且 dmesg 出现 `skipping dma unmap of invalid sgt` →
       根因坐实为坏/陈旧 sgt，日志里的 dma/phys/len 即证据；
     - 若不再崩且无日志 → 说明原崩溃是“未映射/映射失败”路径；
     - 若仍崩 → 不是 map 状态问题，换方案 B；
   - 跑 kmscube 60s + 10 次启停，确认渲染无回归；
   - 若 A 无效，改用方案 B 出 `boot.gpu-fix2.img`。

## 7. 相关文件

- `work/ksrc/drivers/gpu/drm/msm/msm_gem.c`：`sync_for_device` L130、
  `sync_for_cpu` L137、`get_pages` L184、`put_pages` L231、
  `msm_gem_free_object` L1042、`msm_gem_kernel_new` L1338、
  `msm_gem_kernel_put` L1368。
- `work/ksrc/drivers/gpu/drm/msm/msm_gem.h`：`struct msm_gem_object`。
- `work/ksrc/drivers/gpu/drm/msm/adreno/a6xx_gpu_state.c`：
  `a6xx_crashdumper_init` L131、`a6xx_gpu_state_get` L1582、
  dumper put L1643/L1655。
- `work/ksrc/arch/arm64/boot/dts/qcom/sdm670.dtsi`：
  mdss 节点 iommus L2747、`display-controller@ae01000` L2756、
  soc dma-ranges L761。
- `work/ksrc/drivers/gpu/drm/msm/msm_drv.c:1087`（dma mask）。
- `include/linux/dma-mapping.h:562`（unmap 用 orig_nents）、
  `kernel/dma/mapping.c:333`（map_sgtable）、
  `kernel/dma/direct.c:442`（dma_direct_unmap_sg）、
  `arch/arm64/mm/dma-mapping.c:23`（arch_sync_dma_for_cpu）。
- 上游对照：`https://raw.githubusercontent.com/torvalds/linux/master/drivers/gpu/drm/msm/msm_gem.c`
  （2026-10-28 拉取，与本地同步逻辑一致）。
- 构建产物：`work/ksrc/vmlinux`、`work/ksrc/System.map`（2026-10-27 14:44，
  与当前已刷 boot 对应）。

## 8. 2026-10-29 复现尝试与 guard 镜像验证（实测）

### 8.1 原崩溃不是“一次 cat 必崩”

设备重启到 `boot.pdm-route.img`（未打补丁内核）后：

- 冷启动空闲态单次 `cat /sys/kernel/debug/dri/128/gpu`：**正常**，
  5321 行 YAML，含 `registers:`/`indexed-registers:`/`shader-blocks:`/
  `debugbus:`。`shader-blocks` 存在说明 crashdumper 已成功分配并走完
  `msm_gem_kernel_put`，未崩。
- 跑 kmscube（atomic）期间再 cat：同样正常，无 oops。
- 按原采样方式（kmscube + 每 1~1.5s cat，共 45 次）：复现出
  **hangcheck 风暴**（`gpu fault ring 0 ... status 00800005` +
  `hangcheck recover!` 连续 10+ 次），但 45 次 cat 全部 rc=0，
  **没有出现 oops**。

结论：`dcache_inval_poc_nosync` 崩溃依赖 10-27 日志里的那种**恢复失败态**
（`cx gdsc didn't collapse` 前后的窗口），不是任意时刻读 debugfs 都触发。
文档此前“这条路径一定会触发”的表述不准确，已由本节修正。要稳定复现，
需要在 `a6xx_recover` 超时失败期间并发 cat；本次未刻意制造该状态。

### 8.2 guard 内核实测（boot.gpu-guard.img）

已 dd 刷入并启动（sha256 `e384ee63…`，cmdline 一致）：

| 测试 | 结果 |
| --- | --- |
| 单次 `cat gpu` | rc=0，5321 行，无 `invalid dma sg`/`skipping` 日志 |
| kmscube 干净 60s | 进程在 5/30/60s 均存活，无 hangcheck/fault |
| 渲染中连续 10 次 cat | 10/10 rc=0；复现 hangcheck 风暴（gpu fault 00800005 ×10）但**无 oops** |
| 风暴后再次 cat | rc=0，系统存活 |
| guard 日志 | 全程无 `invalid dma sg`/`skipping dma unmap`（sgt 均有效，符合预期） |

即：补丁在当前无法复现的竞态下没有机会打印 guard 日志；但它把
“map 未成功/表已失效”与 unmap 解耦，最坏情况从 oops 降级为跳过+报错。
渲染无回归。

### 8.3 操作提醒

- `x8-kmsg-console` 启动时会 `echo 0 > /sys/class/vtconsole/vtcon1/bind`
  解绑 fbcon；**杀掉它会导致黑屏**（没有任何 client 向 CRTC 提交画面）。
  恢复：`sh /etc/local.d/05-kmsg-console.start`（会重新 setsid 拉起）。
- 跑 kmscube 前必须先杀掉 `x8-kmsg-console` 释放 DRM master，否则
  kmscube 报 `failed to set mode: Permission denied`；测完务必按上面命令
  把控制台拉回来，否则用户看到的就是黑屏。
- busybox `pkill -x`/`pgrep -x` 对 `x8-kmsg-console` 匹配不可靠，
  按 PID `kill -9` 更稳。

### 8.4 下一步

原崩溃未复现，guard 补丁保留（防御性、无回归）。若后续在恢复失败态
再次 oops，dmesg 里应出现 `invalid dma sg[...]` 或
`skipping dma unmap of invalid sgt`，届时按日志里的 dma/phys/len 定根因；
若仍直接崩，则说明坏的不是 sgt 内容而是别的路径，转方案 B
（crashdumper 改 `MSM_BO_CACHED_COHERENT`，绕开 dma-direct 同步）。
