# P1-a-17: 用户态 AF_QIPCRTR 第二 client（KNEN）成功

日期: 2026-10-25
状态: **突破** — 推翻"第二 client 必须在内核实现"的假设

## 1. 核心发现

**mainline 内核的 AF_QIPCRTR 用户态 socket 完全可用**，可以从用户态以独立
QMI client 身份连接 WLFW service，实现 stock cnss-daemon 的 KNEN 角色。

此前 `wlfw-daemon.py` 在 4.9 上失败（`sendto` ENODEV），误判为"7.1 也不可用"。
根因是 4.9 用的是旧的 `AF_MSM_IPC`，而 mainline 7.1 用标准 `AF_QIPCRTR`。
**该结论作废。**

## 2. 环境事实（设备实测）

```
lsmod: qrtr 49152 23 qrtr_smd ; qrtr_smd 16384 0
PF_QIPCRTR 已注册（dmesg: NET: Registered PF_QIPCRTR protocol family）
AF_QIPCRTR = 42 (python 3.12.13)
/sys/bus/rpmsg/devices/...glink-edge.IPCRTR.-1.-1/driver -> qcom_smd_qrtr   ✓ 已绑定
/sys/kernel/debug/qrtr/ 不存在（该内核 qrtr 无 debugfs 接口）
```

## 3. Python AF_QIPCRTR 地址格式（关键，踩坑记录）

- `socket.bind()` **不可用**：`getsockaddrarg() takes exactly 2 arguments`
  或 `EINVAL`——`qrtr_bind()` 要求 `sq_node == qrtr_local_nid(1)`。
- **`sendto()` 用二元组 `(node, port)`**，内核自动 autobind。
  首次 sendto 后 `getsockname()` 返回 `(1, <分配端口>)`。
- QMI 头是 **7 字节**：`type(1) | txn_id(2 LE) | msg_id(2 LE) | msg_len(2 LE)`。
  最初误写成 `type + msg_id + txn` 导致响应无法解析。

## 4. QRTR NS 查找 WLFW

CTRL 端口 `0xfffffffe`，cmd `QRTR_TYPE_NEW_LOOKUP = 10`：

```python
pkt = struct.pack("<I", 10) + struct.pack("<II", 0x45, 1|(0<<8))
s.sendto(pkt, (1, 0xfffffffe))
# RX: cmd=4 (NEW_SERVER) service=0x45 instance=0x1 node=0 port=71
```

**WLFW 服务位置：node=0, port=71**（每次 modem 启动后端口可能变化，需动态查）。

## 5. 关键实验结果

对 node=0 port=71 发送 ind_register (0x20)：

| client_id | 名称 | QMI result | TLV 0x10 回显 |
|---|---|---|---|
| `0x4b4e454e` | KNEN | **0 (成功)** | `05 00 00 00 00 00 00 00` |
| `0x4b4e454c` | KNEL | **0 (成功)** | `04 00 00 00 00 00 00 00` |

**结论：FW 接受任意数量的并行 QMI client，包括与内核 KNEL 同时存在的 KNEN。**
这彻底推翻 P1-a-16 中"`daemon_id=Y` 崩溃 = KNEN 必须第二个连接"的推测——
真实原因应是 `daemon_id=Y` 让 KNEL 连接本身消失，而 FW 强制要求 KNEL 存在。

TLV 0x10 回显值 5 vs 4 的含义未解（可能是 fw_ready_enable 的 FW 侧状态位）。

## 6. 对架构选择的影响

**放弃在内核 ath10k_snoc 里实现第二个 qmi_handle（改动 30+ 处 send 函数）。**
改为用户态 daemon：

1. 内核 ath10k_snoc 保持现状（KNEL 单连接，负责 ind_register→msa→cap→vbatt）
2. `skip_bdf=Y`，内核不再发 BDF
3. 用户态 daemon 以 KNEN 连接，发 ind_register→cap→BDF→MAC→CAL_REPORT

这**完全对齐 stock 架构**，且无需改内核代码、无需重编、失败也不影响内核稳定性。

## 7. 待验证

- [ ] KNEN cap + BDF(19152B, 4 段) 是否成功
- [ ] KNEN MAC_ADDR 是否成功
- [ ] KNEN CAL_REPORT 是否仍导致硬复位（关键分歧点！）
- [ ] FW_READY 是否随 KNEN 流程出现

如果 CAL_REPORT 在 KNEN 上不崩，则 stock 双 client 架构的正确性得到证明，
问题收敛为"mainline 单 client 模型下 cal 路径不完整"。

## 8. 复现脚本

`work/wlfw-daemon-qrtr.py`（本会话编写，需按 §3 修正 sendto 格式与 7 字节头）
`/home/user/knen3.py`（设备端最小验证脚本）

## 9. 决定性实验记录（2026-10-25 08:0x）

### 实验 A：内核 KNEN + 用户态 KNEN（client_id 撞车）

配置：`daemon_id=Y skip_cal_report=Y power_on_late=Y`（内核发 BDF，不发 cal）
用户态：`knen_full.py` 发 ind_register→cap→BDF→MAC→CAL_REPORT

结果：
```
KNEN ind_register      -> result=0 error=0
KNEN cap               -> result=0 error=0
KNEN BDF seg0          -> result=1 error=1   (malformed)
KNEN BDF seg1          -> result=1 error=19  (NO_NETWORK_FOUND?)
KNEN MAC               -> result=1 error=58  (INVALID_ARG?)
KNEN CAL_REPORT        -> result=0 error=0
IND 0x2c PIN_CONNECT_RESULT
IND 0x21 FW_READY      <-- *** 收到，系统存活 ***
```

**这是本项目首次在 mainline 上观测到 FW_READY。** 没有任何 EDL/复位。

### 实验 B：内核 KNEL + skip_bdf + 用户态 KNEN

配置：`skip_bdf=Y skip_cal_report=Y`（内核完全不发 BDF/cal，client_id=KNEL）
用户态：`wlfw-daemon.py`

结果：**KNEN 的 BDF 被拒（result=1 error=1），且 BDF 永远失败。**

## 10. 由此得到的架构约束（重要）

1. **CAL_REPORT 只有从「发起 BDF 的那个 client」或至少「与 BDF 同一 client」发出才被接受**，
   而且不会崩。实验 A 中 BDF 虽然报 malformed，FW 仍记为已收到（CRC 失败也接受，
   与内核代码注释一致：`end=1` 时 CRC 校验失败返回 MALFORMED 但 FW 仍使用 BDF）。
2. **BDF 必须由内核 client 发**（实验 B 证明 KNEN 单独发无效）。
   这与 stock 矛盾——stock 是 cnss-daemon 发 BDF。差异可能在于 stock 内核 icnss
   **不发** ind_register 的 msa_info 之外还做了别的（如 smmu map / msa 权限设置）。
3. **`daemon_id=Y` 不崩**。P1-a-16 的 EDL #14 归因错误（当时还有 cal_ind_enable 等因素）。
4. **FW_READY 只发给发 CAL_REPORT 的那个 client**（实验 A 中内核没收到，我的 socket 收到）。

## 11. 下一步（收敛后的两条路）

### 路线 1（推荐）：保持内核单一 client，但按 stock 顺序发 cal
内核（client KNEL 或 KNEN）：
  ind_register → msa_info → msa_ready → cap → feature_mask → vbatt
  → BDF（已经能成功）→ **MAC** → **CAL_REPORT**
当前卡点：cal 在**同一个** client 上发会崩。
但实验 A 说明 cal 本身不崩，缺的是别的东西。
**待验证假设**：崩的原因是内核在 cal 之后立刻进入 `ath10k_core_probe`，
而 FW 还没真正 ready（FW_READY 未到）。即 cal_report 的同步响应返回成功时，
FW 仍在做 cold-boot-cal，此时 host 若做 CE/寄存器操作就会触发 XPU 复位。
→ 验证方法：内核发 cal 后 **不** 返回，sleep 数秒观察 FW_READY indication 是否到达。

### 路线 2：内核只发 BDF，用户态 KNEN 只发 cal（不需要 BDF）
实验 A 已证明这个组合收到 FW_READY 且存活。
但实验 A 中内核（KNEN）也发了 BDF 才让 KNEN 的 BDF 生效——
需确认：内核 KNEL 发 BDF（成功），用户态 KNEN 发 cal，是否也能 FW_READY。

路线 2 改动最小：内核保持现状（发 BDF），只是把 cal_report 交出去。
把 `skip_cal_report=Y` 保留，用户态 daemon 加 `--skip-bdf`，只发
ind_register → cap → MAC → CAL_REPORT。

**立即执行路线 2**：配置已经是 `skip_bdf=Y`，改回 `skip_bdf=N skip_cal_report=Y`，
内核发 BDF，然后用户态 KNEN 只发 cal。

## 12. P1-a-18：首次走通完整 FW_READY，崩溃点定位到 WLAN_CFG 之后（2026-10-25 08:0x-23:4x）

### 12.1 决定性日志（crash_persist.log，逐行 fsync 落盘，见 §13 的落盘脚本）

配置：`daemon_id=Y skip_cal_report=N skip_bdf=N power_on_late=Y`

```
71.152  qmi: using client_id 0x4b4e454e (KNEN/daemon)
71.152  qmi ind_register: fw_status_valid=1 fw_status=0x0 fw_ready=0
71.152  qmi msa_info: sending msa_addr=0x93300000 size=0x100000
71.177  qmi EVENT: MSA_READY_IND received from FW
71.220  qmi cap: chip_id 0x140 fw WLAN.HL.2.0.1.c10-00085
71.221  qmi vbatt: 3899802 uV
71.224  qmi bdf download completed (19152 bytes)
71.225  qmi: sending cal_report
71.225  QMITRACE type=2 msg_id=0x26 txn=10 len=14
71.225  qmi cal report request completed
73.544  QMITRACE type=0 msg_id=0x21 txn=5 len=19        <- PDR SERVREG_GET_DOMAIN_LIST
73.667  QMITRACE type=4 msg_id=0x2c txn=2 len=21        <- PIN_CONNECT_RESULT
73.667  ath10k_qmi: PIN_CONNECT ind (pwr=0x1 phy_io=0xff rf_io=0x822b)
73.716  QMITRACE type=4 msg_id=0x21 txn=3 len=7         <- FW_READY_IND !!
73.716  qmi EVENT: FW_READY_IND received from FW
73.717  QMITRACE type=2 msg_id=0x23 txn=11 len=14        <- WLAN_CFG (最后一条)
<<< 硬复位 900e >>>
```

### 12.2 关键结论

**CAL_REPORT 不是崩溃原因。** 单 client（KNEN）完整走完
ind_register→msa→cap→vbatt→BDF→**cal_report**→PIN_CONNECT→**FW_READY**，
全程无异常。此前 P1-a-16 §"cal_report 是崩溃源"的结论**作废**——
当时是 `skip_bdf` 或缺 BDF 导致的组合问题，不是 cal 本身。

**崩溃点在 `WLAN_CFG (0x23)` 之后。** 调用链：

```
ath10k_qmi_fw_ready_ind
 -> ath10k_snoc_fw_indication(FW_READY)
     -> ath10k_core_register()
         -> ath10k_core_start()
             -> ath10k_snoc_hif_power_up()
                 -> ath10k_snoc_wlan_enable()  -> QMI WLAN_CFG(0x23)  <- 成功
                 -> ath10k_ce_alloc_rri()
                 -> ath10k_snoc_init_pipes()   -> CE 寄存器写 + DMA  <- 崩在这
                 -> ath10k_ce_enable_interrupts()
```

`ath10k_snoc_init_pipes()` 对 12 个 CE pipe 调 `ath10k_ce_init_pipe()`
（写 `0x18800000` MMIO 基址的 CE 寄存器 + 设置 DMA 描述符环地址）。
**WiFi 节点 `iommus` 指向 `apps_smmu 0x40`，但 `CONFIG_ARM_SMMU=m` 而
`arm_smmu.ko` 从未部署/加载，`/sys/class/iommu/` 为空**——CE DMA 描述符
直接落到物理地址（MSA 0x93300000），触发 XPU 保护 → 整机硬复位。

### 12.3 arm_smmu 加载 = 立即 900e（重要反证）

部署 private-patched `arm_smmu.ko`（含 `skip_reset` + `bypass_sids="0x140"`）
并 `modprobe arm_smmu`：**立即 900e**。该补丁的 `bypass_sids` 默认值 0x140
会 bypass 一个非 eMMC 的 SID 集合，破坏系统其他 SMMU 主设备的映射
（注释说是 eMMC SID，与实测不符）。**不能用这个补丁版 arm_smmu。**

更糟：`depmod -a` 把它注册进 modules.dep 后，udev 每次启动都自动加载它，
导致**刷 boot 也救不回来**，必须靠 initramfs 层删除。已构建
`/tmp/opencode/boot.ml-smmufix2.img`（复用 kern.bin + 注入 init 钩子：
remount rw / rm arm_smmu.ko / 清 modules.dep / 写 blacklist）并成功恢复。

### 12.4 受影响的既往结论（需修正）

- ~~cal_report 是崩溃源~~ → **作废**，cal 完全正常
- ~~BDF 必须由内核 client 发~~ → 未证实；KNEN 发 BDF 报 malformed 但 FW 接受
- ~~daemon_id=Y 必崩~~ → **作废**；`daemon_id=Y + skip_cal_report=N` 走到了 FW_READY

### 12.5 下一步（收敛到 SMMU）

1. **确认 CE 是否真的需要 SMMU**：查 `sdm710-meizu-x8.dts` 的 wifi 节点是否有
   `iommus`，以及 ATH10K 是否用 `dma_alloc_coherent`（走 iommu）还是
   `phys_to_virt`（直连）。
2. 若需要 SMMU：**用不带私有补丁的干净 arm_smmu**（重新编译，去掉
   `skip_reset`/`bypass_sids`），或用 DT 里给 wifi 加 `iommu-addresses`
   的 static mapping / `qcom,smmu-s1-bypass`（stock DT 有 `qcom,smmu-s1-bypass`，
   mainline 缺失）。**stock dtsi 第 2603 行：`qcom,smmu-s1-bypass;`**
3. 若不需要 SMMU：检查 `swiotlb=1`（cmdline 已有）与 `dma-ranges`，让
   ATH10K 的 DMA 走 identity map 而不进 SMMU。

**最有希望的一条：mainline wifi 节点缺少 `qcom,smmu-s1-bypass`。**
stock 有，mainline 没有。这正是 CE DMA 是否经 SMMU 转换的开关。

## 13. 恢复资产（重要，勿丢）

因为 private-patched `arm_smmu.ko` 被 `depmod -a` 注册后会让每次启动都进 900e，
**刷 boot 分区救不回来**（模块在 rootfs 上）。恢复手段是 initramfs 钩子：

- `artifacts/boot.ml-smmufix2.img`（sha256 `483ab07f03a089a8fc66f5464d67e5399d13fd3dedb2768b2b895e9c47ef8970`）
  - 复用 `boot.ml-rebuild.img` 的 kern.bin（gzip 内核 + DT tail，逐字节相同）
  - initrd 换成 `artifacts/initrd-smmufix.img`，在 `mount_root_partition` 之后注入：
    ```
    mount -o remount,rw /sysroot
    rm -f .../arm-smmu/arm_smmu.ko
    rm -f modules.{dep,dep.bin,alias,alias.bin,softdep,symbols,symbols.bin,builtin.bin}
    printf 'blacklist arm_smmu\ninstall arm_smmu /bin/true\n' > /sysroot/etc/modprobe.d/x8-block-smmu.conf
    cp /pmOS_init.log /sysroot/pmOS_init.log
    ```
  - **已验证有效**（2026-10-25 23:4x 恢复成功，约 70s 后 SSH 可达）
- 刷入命令：`fastboot flash boot artifacts/boot.ml-smmufix2.img && fastboot reboot`
- 恢复后必须 `depmod -a` 重建 `modules.dep`（否则 udev 无法自动加载 ath10k_snoc），
  重建后 `grep -c smmu modules.dep` 应为 0。

**教训：绝不要 `modprobe` 私有补丁版 arm_smmu，也绝不要在设备上 `depmod -a`
之后再部署它——那会变成不可刷机恢复的启动死锁。**

## 14. 崩溃归因收敛（当前最佳解释）

日志（§12.1）显示 cal_report 完全正常，FW_READY 正常到达，崩溃发生在
`ath10k_snoc_hif_power_up()` 里 `ath10k_snoc_wlan_enable()`（WLAN_CFG 0x23，成功）
之后的 `ath10k_ce_alloc_rri()` / `ath10k_snoc_init_pipes()`。

stock 对应路径 `icnss_smmu_init()` 的行为很关键（icnss.c:3495-3545）：

- DT 有 `qcom,smmu-s1-bypass`（stock dtsi:2603）→
  `iommu_domain_set_attr(DOMAIN_ATTR_S1_BYPASS, 1)` → **CE DMA 不做 stage-1 转换**
- 否则设置 `DOMAIN_ATTR_ATOMIC` + `DOMAIN_ATTR_FAST`

stock 还额外把 `smmu_iova_base`(0xa0000000, 256MB) 和 `smmu_iova_ipa`(0xb0000000)
作为 `reg` 传给 icnss，并用 `arm_iommu_create_mapping()` 建立 IOVA 窗口。
mainline 的 `ath10k_snoc` 没有这一整套：它只有 `iommus = <&apps_smmu 0x40 0x1>`，
依赖 generic IOMMU DMA ops + CMA 分配。

**因此下一步要验证的是**：`ath10k_ce_alloc_rri()` / `init_pipes()` 分配的
DMA 描述符物理地址是否落在 XPU 保护范围。方法：

1. 给 `ath10k_snoc_hif_power_up()` 的每个子步骤加 `pr_info`（不改 QMI 逻辑），
   重编 snoc，重跑，看最后一条 pr_info 落在哪一步。
2. 或先给 wifi 节点加 `qcom,smmu-s1-bypass`（ath10k 不读，需改驱动）/
   或给 apps_smmu 的 0x40 SID 建 identity domain。

**推荐先做 (1)**：3 行 pr_info 就能精确定位到函数级，成本最低。

## 15. P1-a-19：函数级精确定位 + Pixel 3a 对照（2026-10-25 深夜）

### 15.1 崩溃点已精确到函数（决定性）

在 `ath10k_snoc_hif_power_up()` 各步骤插 `pr_info` 后，逐行 fsync 落盘得：

```
63.583281  qmi EVENT: FW_READY_IND received from FW
63.583318  wifi fw ready event received
63.583339  ath10k_snoc_hif_power_up: WCN3990 driver state = 0
63.583347  X8PROBE: hif_power_up: before wlan_enable
63.583353  qmi mode 0 config 00000000a7474248
63.583784  QMITRACE type=2 msg_id=0x23 txn=11 len=14   <- WLAN_CFG 响应成功
63.583816  qmi config request completed
63.631214  QMITRACE type=2 msg_id=0x22 txn=12 len=14   <- WLAN_MODE 响应成功
63.631279  qmi wlan mode req completed: 0
63.631295  X8PROBE: hif_power_up: after wlan_enable
63.631320  X8PROBE: hif_power_up: before ce_alloc_rri
63.631354  X8PROBE: hif_power_up: after ce_alloc_rri
63.631358  X8PROBE: hif_power_up: before init_pipes
<<< 硬复位 >>>
```

**结论：崩溃在 `ath10k_snoc_init_pipes()` 内。**
`wlan_enable`（QMI 0x23+0x22）和 `ath10k_ce_alloc_rri()` 都成功，
这是 host **第一次访问 CE 寄存器窗口（MMIO 0x18800000）**：

```
ath10k_snoc_init_pipes() -> ath10k_ce_init_pipe(i)
  -> ath10k_ce_init_src_ring()
      -> ath10k_ce_src_ring_read_index_get()      <- 第一次 ioread32
      -> ath10k_ce_src_ring_base_addr_set()       <- 第一次 iowrite32
```

`ath10k_snoc_read32()` 就是 `ioread32(ar_snoc->mem + offset)`，
`ar_snoc->mem = ioremap(0x18800000, 0x800000)`。

### 15.2 Pixel 3a（sargo/bonito）对照 —— 最重要的新证据

同 SoC 的 Google Pixel 3a 在 mainline 上 WiFi 正常工作，其 DT 与 X8 **完全等价**：

| 项 | Pixel 3a (`sdm670-google-common.dtsi:1572`) | X8 (`sdm710-meizu-x8.dts:677`) |
|---|---|---|
| vdd-0.8-cx-mx | `vreg_l5a_0p848` | `vreg_l5a_0p848` |
| vdd-1.8-xo | `vreg_l9a_1p8` | `vreg_l9a_1p8` |
| vdd-1.3-rfa | `vreg_l6a_1p3` | `vreg_l6a_1p3` |
| vdd-3.3-ch0 | `vreg_l19a_3p3` | `vreg_l19a_3p3` |
| host-cap quirk | `qcom,snoc-host-cap-8bit-quirk` | 同 |
| `iommus` | 继承 `sdm670.dtsi` 的 `0x40 0x1` | 同 |
| `qcom,smmu-s1-bypass` | **无** | **无** |

**所以 DT 不是问题，SMMU DT 属性也不是问题。** 也就是说，
Pixel 3a 在没有 `qcom,smmu-s1-bypass` 的情况下 CE 访问完全正常。

**唯一剩下的差异**：Pixel 3a 的 MSA 在 `0x94d00000`
（`sdm670-google-common.dtsi:25` `/delete-node/ &wlan_msa_mem;` + :107 重定义），
X8 用 sdm670.dtsi 默认的 `0x93300000`。

**待查**：0x93300000 是否与 X8 上某些 TZ/XPU 保护的区间重叠。
`/proc/iomem` 中该段若被 TZ 或别的 carveout 占用，CE 一访问就硬复位。
这是目前**唯一未被排除的差异**，优先级最高。

### 15.3 arm_smmu 私有补丁的教训（复核）

补丁逻辑（arm-smmu.c）：
- `skip_reset=1` 时**原本**仍会调 `arm_smmu_rmr_install_bypass_smr()`
  先拉 `CLIENTPD` 停掉所有 SMMU 客户端，再"重新启用"端口。
  **对正在跑 DMA 的 eMMC/display/USB 是致命的** → 900e。
- `bypass_sids` 默认 `"0x140"`（eMMC SID）→ 只影响 skip_reset 分支。
- **本次已修**：`skip_reset` 时完全跳过 `rmr_install_bypass_smr()`，
  `bypass_sids` 默认改为空串，即"什么都不碰"，保留 bootloader 状态。
  新 ko sha256 `ebbc001bd2c5d282e23fc291cf588dd81cde7fd14b5d86fecb638fd61cd2e797`。
  **但实测 `modprobe arm_smmu` 仍然立即 900e**——说明问题不在补丁分支，
  而在 arm-smmu 的 probe 本身（可能是 5040000.iommu 与
  gcc-sdm845/sdm845-gpucc 的 `sync_state() pending due to 5040000.iommu`
  相关：一 probe 就触发 clock controller 重配，破坏 display/eMMC 供电）。
- **结论：不要加载 arm_smmu。** Pixel 3a 也不需要它（它的 DT 虽声明 iommus，
  但 mainline 允许 IOMMU 缺失时走 direct DMA）。

### 15.4 恢复与环境状态（截至本次）

- 设备当前：**已恢复，SSH 可用，安全基线**
  `skip_cal_report=Y power_on_late=Y`（无 daemon_id）
- `arm_smmu.ko` 已从模块树**删除**，`/etc/modprobe.d/x8-block-smmu.conf` 保留
  （`blacklist arm_smmu` + `install arm_smmu /bin/true`）
- `/etc/modprobe.d/arm-smmu.conf`（skip_reset=1）**已删除**
- `modules.dep` 已重建，`grep -c smmu` = 0
- 恢复镜像 `artifacts/boot.ml-smmufix2.img` 仍然有效（本次又用它救回一次）

### 15.5 建议的下一步（**不要再盲试**）

按信息量从高到低：

1. **查 `/proc/iomem` 与 TZ 保护表里 0x93300000 的状态**（纯读取，零风险）
   - 若该段被 TZ/XPU 占用 → 换 MSA 地址（学 Pixel 3a 挪到 0x94d00000），
     在 dts `reserved-memory` 里改 `wlan_msa_mem` 的 reg 即可，不动内核代码。
   - 这是目前**唯一未被排除、且与 Pixel 3a 有实质差异**的项。
2. 若 (1) 正常，则在 `ath10k_snoc_read32()` 前后加探针（已加，待跑），
   确认是**第一个 ioread32 就挂**还是写寄存器时挂。
3. 对比 Pixel 3a 实际运行的 `dmesg`（若手头有镜像可静态看其 cmdline/DT）。

**明确不再做**：加载 arm_smmu（两次 900e）、`/dev/mem`/`athdiag` 读 MSA（XPU 封死）。

## 16. P1-a-20：电源全绿 + arm_smmu 彻底排除（2026-10-26 凌晨）

### 16.1 arm_smmu probe 在硬件探测阶段就崩，与补丁无关（决定性）

崩溃前最后一行：
```
[232.203958] arm-smmu 5040000.iommu: MSM-SMMU-DBG: probe begin, num_irqs=10 global=2
<<< 900e >>>
```
这是 `arm_smmu_device_probe()` 的最开头，**在 `arm_smmu_device_cfg_probe()`
读硬件能力寄存器阶段就复位了**，根本没走到 `skip_reset` / `rmr_install_bypass_smr`
分支。所以：
- `skip_reset=1` 补丁分支无效（已修正为完全跳过 rmr，但用不上）
- 崩溃原因是 **arm-smmu 访问 5040000.iommu 的 GR0 寄存器本身**触发 SoC 复位
  （很可能是 bootloader 已把该 SMMU 交给 TZ/XPU 管控，AP 侧无权访问）
- `gcc-sdm845`/`sdm845-gpucc` 的 `sync_state() pending due to 5040000.iommu`
  说明一旦 arm-smmu probe 成功，还会引发 clock controller 重配

**结论：永不再加载 arm_smmu。Pixel 3a 同理——Cortex-A 侧 IOMMU 不是 WiFi 必需。**

### 16.2 iommus 依赖已彻底排除

- `deferred probe timeout, ignoring dependency` 后 probe 继续
- `/sys/devices/platform/soc@0/18800000.wifi/iommu` **不存在**
- `waiting_for_supplier = 0`
- `/sys/kernel/debug/devices_deferred` 里只有 `a80000.i2c`，没有 wifi

即：wifi 设备**没有绑定任何 IOMMU domain**，走 direct DMA。
与 Pixel 3a 行为一致（它的 IOMMU 也没起来，但 WiFi 能用）。

### 16.3 电源 5 轨全部正确（零崩溃实测）

用 `power_on_late=N` 让 probe 立即上电（不启 modem，不碰 CE），
`modprobe ath10k_snoc` 成功，dmesg：

```
snoc: enable vdd-0.8-cx-mx ret=0
snoc: enable vdd-1.8-xo ret=0
snoc: enable vdd-1.3-rfa ret=0
snoc: enable vdd-3.3-ch0 ret=0
snoc: enable vdd-3.3-ch1 ret=0     <- DT 只声明 4 路，驱动自动补 ch1
PROBE: done
```

`regulator_summary` 实测：
| 轨道 | 目标 | 实测 | users |
|---|---|---|---|
| vdd-0.8-cx-mx (ldo5) | 800000 | 800000 enabled | 1 |
| vdd-1.8-xo (ldo9) | 1800000 | 1800000 enabled | 1 |
| vdd-1.3-rfa (ldo6) | 1304000 | 1304000 enabled | 1 |
| vdd-3.3-ch0 (ldo19) | 3312000 | 3312000 enabled | 1 |
| vdd-3.3-ch1 (ldo19) | 3312000 | 3312000 enabled | 1 |

**电源被彻底排除。**

### 16.4 modules.dep 缺失事故（已修复，重要）

`smmufix2` initrd 每次都删 `/lib/modules/*/modules.*`，
导致本次启动 **udev 无法加载任何模块 → ath10k_snoc 根本不存在**。
修复：`depmod -a`（rc=1 但正常，ath10k 已在 dep 中，smmu 为 0）。
**注意：每次用 smmufix2 启动后都必须 depmod。**

### 16.5 已彻底排除的怀疑项（累计）

| 项 | 结论 | 依据 |
|---|---|---|
| DT wifi 节点差异 | 无差异 | Pixel 3a 逐字段比对相同 |
| wlan_msa_mem 0x93300000 | 已正确保留 | iomem 显示在 `8ab00000-95c16fff reserved` 内 |
| membase ioremap 方式 | 与 stock 相同 | 都是 `devm_ioremap` |
| 电源 5 轨 | 全部正确使能 | regulator_summary 实测 |
| 时钟 rf_clk2 | 38400000Hz 可用 | clk debugfs |
| arm_smmu / IOMMU | 非必需且必崩 | probe 首行即复位 |
| 4 路 regulator DT | 正确 | probe 全 ret=0 |

**唯一剩下的 suspect：0x18800000 CE 窗口在 modem 未完全上电时被访问。
需要在 `wlan_enable` 之后、`init_pipes` 之前插入延时并确认 FW 已真正配好 CE。**

### 16.6 下一步（一次崩溃预算内的最优实验）

关键洞察：`WLAN_CFG(0x23)` + `WLAN_MODE(0x22)` 的 QMI 响应返回了，
但 **FW 收到 WLAN_MODE 后需要时间把 CE 硬件配好**。
stock 里 `icnss_wlan_enable` → 返回后 **有 msleep** 才继续。
mainline 立刻 `init_pipes` 读 CE 寄存器 → 时序不够 → AHB 从设备无响应 → XPU 复位。

**实验**：在 `ath10k_snoc_wlan_enable()` 返回后加 `msleep(200~500)`，
或更精确地对齐 stock 的等待。这是**唯一符合所有已知证据的假设**：
- 电源对、时钟对、映射对、QMI 全成功
- 偏偏在 WLAN_MODE 之后第一次碰 CE 就死
- stock 一定有额外等待

## 17. P1-a-21：根因锁定 —— WCSS AXI 窗口未 bring-up（决定性突破）

### 17.1 源码注释自己揭露了根因

`work/ksrc/.../snoc.c` 的 `reg_dump` 实现上方，我们自己早期写下并验证过的注释：

```c
/*
 * Single-register peek.  A previous version read 64 consecutive words, which
 * wedged the whole SoC bus the moment the offset left the powered CE region:
 * the firmware only brings the WCSS AXI window up late in plat_hw_reset, so
 * most of the 0x18800000 BAR is an unclocked black hole at this point.
 * Restrict to one word per invocation and only allow the region that is
 * always clocked (CE descriptor/status block at the bottom of the BAR).
 */
#define ATH10K_SNOC_PEEK_MAX_OFF	0x4000
```

即：**0x18800000 BAR 里，只有 0x0–0x4000 是"always clocked"，
其上是 FW 在 `plat_hw_reset` 后期才打开的 AXI 窗口；
提前访问 = NoC 卡死 = 整机 900e。**

### 17.2 CE 寄存器正好落在黑洞里

```
wcn3990_regs.ce0_base_address = 0x00240000        (hw.c:195)
CE0 绝对地址 = 0x18800000 + 0x240000 = 0x18a40000  ← 黑洞
ath10k_ce_src_ring_read_index_get()
  -> ath10k_snoc_read32(0x240000 + ...)           ← 崩在这里
```

`ath10k_snoc_init_pipes()` 第一次访问 CE 就正好是 0x240000 区域，
**所以"第一次 CE 寄存器访问就 900e"完全自洽**：
不是 XPU 权限、不是电源、不是 SMMU、不是 DT，
而是**这条路径上的 AXI 窗口尚未被 FW 打开**。

### 17.3 实测确认（代价：一次 900e）

在 WCN3990 已上电（5 轨 vreg enabled）、驱动已 probe 的状态下，
用 `reg_dump` 依次写 0x000 / 0x100 / ... 0x3000，
**读到偏移 0（安全区最底部！）就整机复位**。

这比之前所有证据都强：
- 说明**连 0x0 都不在"always clocked"区**
- 即 **WCN3990 在只上电、未跑 FW 的状态下，整个 0x18800000 窗口都不可访问**
- 所以"上电 → 读 CE"这条路必然崩，与读哪个偏移无关

### 17.4 与 stock 的差异终于明确

stock 的 icnss 从不直接读 CE；qcacld 的 `hif_snoc` 在访问 CE 之前，
会通过 **WCSS 的 QMI/寄存器握手**确认 AXI 窗口已 up
（`plat_hw_reset` 完成 → `WCSS_SR_SW_SCRATCH` 等标志）。
mainline `ath10k_snoc` **假设 FW_READY 之后窗口已就绪**，
但 X8 的 WLFW 显然没有在这个时间点把 AXI 窗口打开。

**FW_READY_IND ≠ AXI 窗口就绪。** 这是本次最重要的认知。

### 17.5 下一步方向（收敛后的最短路径）

A. **确认 mainline upstream 是否有 `ath10k_snoc` 的 AXI 窗口等待逻辑**
   上游 WCN3990 在 Pixel 3a 能工作，说明它的 FW 在 FW_READY 时窗口已开。
   那 X8 用的 WLFW 版本（board.bin + 内置 fw）可能行为不同。
   → 检查 `ath10k_qmi_fw_ready_ind` 之后上游是否还有额外 QMI（如 `MSA_READY` 后
     的 `WLAN_ENABLE` 返回码、`REJUVENATE` ack）需要等待。

B. **尝试在 `init_pipes` 前插入长时间等待（500ms~2s）**
   若 FW 只是慢，等待就能跨过去。这是**最便宜的一次验证**，
   且如果失败也只是再崩一次（已在预算内）。

C. **对比 `firmware-5.bin` / board.bin 版本**
   Pixel 3a 用 upstream `ath10k-firmware` 里的 WCN3990 文件；
   我们用的是 X8 stock 提取的 board.bin（19152B）+ 60B firmware-5.bin。
   → 可尝试换成 upstream 的 `firmware-5.bin`（仅 60B API 表，风险低）。

D. **检查 `ath10k_snoc_wlan_enable` 的 `host_version`**
   stock 传了 `host_version` 字符串，mainline 传 NULL。
   FW 可能依据 host_version 决定是否 bring up AXI 窗口。
   → 传一个合理版本串（如 "WLAN.HL.3.2.0"）成本极低。

### 17.6 本轮状态

- 崩溃计入：**#21**（reg_dump 0x0）
- 设备：`18d1:d001` NCM gadget，`fastboot devices` 为空，
  **需物理恢复**（长按电源 15-20s → 音量下+电源 → fastboot flash boot）
- 恢复镜像：`artifacts/boot.ml-smmufix2.img`
- **每次用 smmufix2 启动后必须 `depmod -a`**

## 18. P1-a-22：stock 固件目录全貌 + cal 假设被推翻 + KNEL 路径实测（2026-10-26）

### 18.1 重大发现：设备上有完整的 stock WLAN 固件树

`/lib/firmware/image/` 是 stock `/firmware` 分区（p21）的镜像目录，
里面有 **31 个 bdwlan 变体**，全部 **19152 字节**：

```
/lib/firmware/wlan/qca_cld/
  bdwlan.bin      md5 5d9f4016badeea2cea2461a12d6b8b2b   <= 我们正在用的 board.bin
  bdwlan.102      md5 2ac101ee61f30866debbe98300f578ec
  bdwlan.104      md5 645981b47c5a54db1a2f46925563f6de
  bdwlan.105      md5 567868df35811ef0eff9e08a41a8f600
  bdwlan.106      md5 16081e0f3a4dd69b5b3aa93c4376c053
  bdwlan.107/109  md5 a31bee9ff9b35390bfe55d0babf3a3ab  (同)
  bdwlan.108      md5 206a4273e4a7df1754a9b09c3290954f
  bdwlan.10c      md5 f6188d975421b7ab182886b5b254d32d
  bdwlan.b04      md5 b20a5bbb00502243d9477b09aeab6754
  bdwlan.b07/b30  md5 ee2cbf234abc29fdfe8cdf80fcf588b3  (同)
  bdwlan.b09/b33  md5 ad5a310186e83c6228e41171379ee4a3  (同)
  bdwlan.b0a      md5 aa922d4500d06c0914cc67199fdeaf78
  bdwlan.b0b      md5 b0523a037055bed263e86923696f7c03
  bdwlan.b0d/b31  md5 870db2df490d1cb04e9e7d08fff1532d  (同)
  bdwlan.b0e/b32  md5 52dd29a64cc953410dfe17913899ad1a  (同)
  bdwlan.b0f      md5 d7fe724578aaa78c660dbc347044835d
  bdwlan.b14      md5 600376f33532665d41ef83a1ad7aed36
  bdwlan.b15      md5 4a1b6634272fdbe0c47cb5266d93f3d5
  bdwlan.b34      md5 881c31ef33d7bb087bfb77967ab87464
  bdwlan.b35/b37  md5 5ae490097e639b074a71782415425302  (同)
  bdwlan.b36      md5 5d9295bfc7aa4934e453a9a670f933ea
  bdwlan.b38      md5 e496916972e31c8f1a0d303c2541fb0c
  bdwlan.b3a      md5 7a89a6dd66b666fcf2f08c6eaeedb5a5
  bdwlan.b3f      md5 c579f9553c45ca5ff0dc318cde81db6c
  bdwlan.b70      md5 37e752819bc61693de474fb9557e9649
```

**注意 `bdwlan.bin` 正是我们当前 `board.bin` 的 md5。**
stock dmesg 报 `Board version is unknown!`，说明 stock 也是用默认 `bdwlan.bin`。
→ **BDF 选择没有错，31 个变体只是给别的 board-id 用的。**

另有 `/lib/firmware/image/WCNSS_qcom_cfg.ini`（stock qcacld 配置）：
```
Intf0MacAddress=000AF50524FF
gEnableImps=1
gEnableBmps=1
gDot11Mode=0
```
（这只是 qcacld 的 MAC/省电配置，与 ath10k 路径无关；
 stock 日志说 icnss 平台驱动不提供 MAC，最终用 wlan_mac.bin，
 而 wlan_mac.bin **不存在**，因此用 ini 里这个默认 MAC。）

### 18.2 cal 假设被推翻（重要）

- `INITIATE_CAL_DOWNLOAD_IND (0x28)` **从头到尾从未发出过**
  （P1A9_DIAG.md:88 早已记录，本次复核确认）。
- `ath10k_qmi_cal_download_ind()` 里 `if (!qmi->cal_blob) return;`
  只有在 FW 主动发 0x28 时才起作用；FW 不发，这段永远不执行。
- `cal_report_req` 的 `meta_data_len` 来自 `qmi->cal_data[]`，
  而 `cal_data[]` 只有走过 `cal_download -> cal_update` 才会被填充。
  所以 **`meta_data_len=0` 是必然的**，FW 仍回 `result=0`
  并打印 "cal report request completed"（归档 §12 已见）。
→ **"cal 不完整导致 AXI 窗口不开" 的假设作废。**

### 18.3 stock 与 mainline 的 CE 访问时机（架构层面对比）

stock `icnss.c`：
- `devm_ioremap` 拿到 membase（0x18800000, 8MB）后 **只存起来**
  （`priv->mem_base_va`），**icnss 自己从不 ioread/iowrite**
  （grep `ioread|iowrite|readl|writel|__raw` 在 icnss.c 中零命中）。
- 它通过 `icnss_get_soc_info()` 把 `v_addr/p_addr` 交给 **qcacld**。
- **真正碰 CE 的是 qcacld 的 `hif_snoc`**，它在自己认为合适的时机访问。

mainline `ath10k_snoc`：
- `devm_ioremap` 后，**在 `ath10k_snoc_init_pipes()` 里立刻读 CE0**。
- 触发链：`fw_ready_ind` → `ath10k_core_register` → `hif_power_up`
  → `wlan_enable`(QMI 0x23/0x22) → `init_pipes` → 读 0x240000 → 900e。

**结论：mainline 假设"WLAN_MODE 响应 = CE 窗口已就绪"。
X8 的 WLFW（build 20130055）不满足这个假设。**

### 18.4 FW 版本证据（stock dmesg）

```
wma_rx_service_ready_event: Firmware build version : 20130055
wma_rx_service_ready_event: Board version is unknown!
target uses HTT version 3.53; host uses 3.52
```
- FW build **20130055**
- stock 自己都报 `Board version is unknown!`
- HTT 3.53 vs host 3.52（qcacld 语境，非 ath10k）

对照 `firmware-5.bin`（60B）解析：
```
"QCA-ATH10K" + version 0x0177 = 375   (WCN3990 firmware API 375)
04 00 00 00 | a4 e4 be 5b | 02 00 00 00 | 03 00 00 00
40 00 0c 77 | 05 00 00 00 | 04 00 00 00 | 04 00 00 00
06 00 00 00 | 04 00 00 00 | 03 00 00 00
```
这是 mainline ath10k-firmware 里 WCN3990 的标准 API-375 描述符。
→ **API 表本身没问题，但 X8 的 FW 未必按 API-375 的时序实现。**

### 18.5 实测：KNEL 内核单连接发 BDF+CAL 一样崩（新增 EDL 记录）

**这是 `daemon_id=N` + `skip_cal_report=N` 组合的首次测试**
（之前 #16 是 `daemon_id=Y`，即 KNEN）。

配置：
```
options ath10k_snoc mode_probe=N cal_ind_enable=N fw_init_done_ind=Y \
  req_mem_ind=Y skip_cal_report=N power_on_late=Y
options ath10k_core debug_mask=0x300020
```
（`daemon_id`、`skip_bdf` 均不设 → 默认 KNEL、走完整 BDF）

流程：
1. 配置写入 → reboot → 确认 `skip_cal_report=N power_on_late=Y daemon_id=N`
2. `setsid /home/user/crashcatch.sh &`（pid 7249/7251/7252）
3. `sh /home/user/start_modem.sh`
4. **→ 900e，`05c6:900e` QUSB_BULK（EDL/crashdump）**

**结论：KNEL 内核自做 BDF+CAL 与 KNEN daemon_id=Y 一样，
都能走到 CE 初始化然后崩溃。client_id 不是变量。**

### 18.6 EDL 台账（累计）

| # | 场景 |
|---|---|
| 15 | 路线2 KNEL BDF + KNEN cal |
| 16 | daemon_id=Y + skip_cal_report=N（内核 KNEN 自做 BDF+cal） |
| 17/18 | modprobe arm_smmu 及后续每次启动 |
| 19/20 | X8PROBE 探针测试 |
| 21 | reg_dump 读 WCSS 偏移 0x0 |
| **22** | **daemon_id=N + skip_cal_report=N（KNEL 标准路径）** |

崩溃前日志（`/home/user/crash_persist.log`）**本次未能读取**
（设备在 900e，无 SSH）；恢复后第一时间取。

### 18.7 目前的完整因果链（已排除项清单）

| 环节 | 状态 | 证据 |
|---|---|---|
| DT wifi 节点 | ✅ 与 Pixel 3a 完全一致 | 逐字段比对 |
| wlan_msa_mem 0x93300000 | ✅ 在 reserved 内 | /proc/iomem `8ab00000-95c16fff reserved` |
| MSA 权限转移 | ✅ 实现且执行 | `qcom_scm_assign_mem` + WLAN/WLAN_CE VMID |
| 电源 5 轨 | ✅ 全部正确 | ldo5=800mV ldo9=1800 ldo6=1304 ldo19=3312 |
| cxo/rf_clk2 38.4MHz | ✅ | clk debugfs |
| IOMMU / arm_smmu | ✅ 非必需（且 probe 必崩） | 无 iommu 绑定、无 deferred |
| membase ioremap | ✅ 与 stock 相同 | 都是 devm_ioremap |
| BDF 文件 | ✅ 就是 stock 默认 bdwlan.bin | md5 5d9f4016 |
| BDF 下载 | ✅ 19152B 4 段 OK | 归档 §12 |
| cal | ✅ FW 自己完成，不需 host 下载 | 0x28 从未发出 |
| QMI 全序列 | ✅ 到 FW_READY_IND | 归档 §12 |
| **CE 窗口访问（0x240000）** | ❌ **900e** | 每次都在这里 |
| **WCSS 任何偏移（0x0）** | ❌ **900e（FW 未跑时）** | 实验 21 |

**唯一未解释的环节：FW 声明 FW_READY 之后，WCSS AXI 窗口仍未打开。**
**→ 这是下一个要攻的点，方向见 §19。**

## 19. P1-a-23：FW 是 WLAN.HL.2.x 老固件 + 崩溃点前移到 WLAN_CFG（突破性）

### 19.1 完整日志（EDL #22，daemon_id=N + skip_cal_report=N）

```
54.387565  qmi EVENT: MSA_READY_IND received from FW
54.387610  qmi msa mem ready request completed
54.430868  qmi cap: chip_info_valid=1 board_info_valid=0 soc_info_valid=1 num_macs_valid=0
54.430884  qmi chip_id 0x140 chip_family 0x4002 board_id 0xff soc_id 0x40030001
54.430892  qmi fw_version 0x20130055 fw_build_timestamp 2018-08-06 22:09
           fw_build_id QC_IMAGE_VERSION_STRING=WLAN.HL.2.0.1.c10-00085-QCAHLSWMTPLZ-1.163536.1
54.431115  qmi feature mask: prev=0x0(curr_valid=0) curr=0x0(curr_valid=0)
54.431772  qmi: VPH_PWR from IIO = 3892593 uV
54.431939  qmi vbatt: reported 3892593 uV
54.431962  DT bdf variant name not set.
54.431981  boot using board name 'bus=snoc,qmi-board-id=ff,qmi-chip-id=140'
54.433937  boot fw request 'ath10k/WCN3990/hw1.0/board-2.bin': -2
54.434025  boot fw request 'ath10k/WCN3990/hw1.0/board-snoc-18800000.wifi.bin': -2
54.434462  boot fw request 'ath10k/WCN3990/hw1.0/board.bin': 0
54.434472  using board api 1
54.434480  qmi: board 19152 bytes, starting BDF download
54.435535  qmi bdf download completed (19152 bytes)
54.435550  qmi: sending cal_report
54.435658  qmi cal report request completed
55.761466  QMITRACE type=0 msg_id=0x21 txn=5 len=19     <- FW_READY 请求(FW->host 的 type=0? 实为 REQUEST)
56.650278  QMITRACE type=4 msg_id=0x2c txn=2 len=21     <- PIN_CONNECT ind
56.650306  ath10k_qmi: PIN_CONNECT ind (pwr=0x1 phy_io=0xff rf_io=0x822b)
56.699360  QMITRACE type=4 msg_id=0x21 txn=3 len=7      <- FW_READY ind
56.699396  qmi EVENT: FW_READY_IND received from FW
56.699417  wifi fw ready event received
56.699432  ath10k_snoc_hif_power_up: WCN3990 driver state = 0
56.699440  X8PROBE: hif_power_up: before wlan_enable
56.699447  qmi mode 0 config 0000000009c4eed0
56.699885  QMITRACE type=2 msg_id=0x23 txn=11 len=14     <- WLAN_CFG 响应
56.699941  qmi config request completed
<<< 日志到此结束，900e >>>
```

### 19.2 两个决定性新事实

**事实 1：FW 版本是 WLAN.HL.2.0.1.c10（2018-08-06）**

```
fw_build_id = QC_IMAGE_VERSION_STRING=WLAN.HL.2.0.1.c10-00085-QCAHLSWMTPLZ-1.163536.1
```

对照我们自己早期写下的注释（`snoc.c:182`）：

> **"Old WLAN.HL.2.x firmware runs a cold-boot calibration that asks the
> host for calibration data via INITIATE_CAL_DOWNLOAD_IND(0x28) and blocks
> until the host answers with CAL_DOWNLOAD_REQ(0x27). Upstream never
> implements that reply because newer firmware carries its own calibration."**

→ **X8 用的正是需要 host 提供 cal 数据的 WLAN.HL.2.x！**

**事实 2：崩溃点前移到 WLAN_CFG 之后（比 §12 更早）**

§12（`daemon_id=Y` / KNEN）的日志是：
```
QMITRACE type=2 msg_id=0x23 txn=11 len=14   WLAN_CFG 响应
qmi config request completed
QMITRACE type=2 msg_id=0x22 txn=12 len=14   WLAN_MODE 响应   <- 有
qmi wlan mode req completed: 0                              <- 有
after wlan_enable                                           <- 有
before ce_alloc_rri / after ce_alloc_rri
before init_pipes
<<< 崩 >>>
```

本次（`daemon_id=N` / KNEL）：
```
QMITRACE type=2 msg_id=0x23 txn=11 len=14   WLAN_CFG 响应
qmi config request completed
<<< 崩，没有 WLAN_MODE 的任何痕迹 >>>
```

`crashcatch.sh` 每行 `sync`，且 §12 中 cfg→mode 相隔 47ms，
足够多次 sync。**所以本次确实崩在 WLAN_CFG 之后、WLAN_MODE 响应之前。**

**这说明：崩溃不是 host 读 CE 造成的（host 此时还没碰 CE），
而是 FW 自己在处理 WLAN_CFG 时挂掉 → SoC 复位。**

### 19.3 因果链重构（推翻 §17 的部分结论）

| 旧假设（§17） | 新证据 | 修正 |
|---|---|---|
| host 读 CE 导致 XPU 违规 | 本次 host 还没读 CE 就崩 | **FW 侧先崩** |
| FW_READY 后 AXI 窗口未开 | 本次连 CE 访问都没到 | **窗口问题可能是 FW 崩溃的后果，不是原因** |
| cal 假设作废（§18.2） | FW 是 WLAN.HL.2.x，**需要 host cal** | **cal 假设重新成立！** |

**新的因果链（最符合所有证据）：**

1. FW 是 **WLAN.HL.2.0.1.c10**（2018），属 `snoc.c:182` 注释描述的
   "Old WLAN.HL.2.x" 一类
2. 这类 FW 的 cold-boot calibration **需要 host 提供 cal 数据**
3. 我们的 `ind_register` 里 **`initiate_cal_download_enable = 0`**
   （`cal_ind_enable=N`），所以 FW **收不到 host 的 cal**
4. FW 带着不完整的 cal 继续跑，能发出 MSA_READY / FW_READY / PIN_CONNECT
5. 但 `WLAN_CFG(0x23)` 让 FW 开始配置 CE 硬件时，
   因 cal 未完成 → **FW 内部崩溃 → WDT / SoC 复位**

**这完美解释了为什么 `cal_ind_enable=Y` 会立刻复位**（P1A11）：
FW 发 `INITIATE_CAL_DOWNLOAD_IND(0x28)`，而
`ath10k_qmi_cal_download_ind()` 里 `if (!qmi->cal_blob) return;`
**host 完全不响应**，FW 一直等 → 看门狗复位。

### 19.4 下一步：必须提供真实的 cal 数据

**cal 数据从哪来？候选：**

1. `/lib/firmware/image/` 或 `/lib/firmware/wlan/qca_cld/` 里除 bdwlan 外的文件
2. `/persist` 分区（高通校准数据传统位置）
3. `bdwlan.bin` 内部（部分 BDF 打包了 cal）
4. stock qcacld 的 `wlan_mac.bin`（但 stock 日志说它不存在）

**关键：`cal_file` 参数已经实现好了**
（`ath10k_snoc_cal_file`，`request_firmware()` 加载后按
`QMI_WLFW_MAX_DATA_SIZE_V01` 分片，`end=1` 结束）。
**只要找到正确的 cal 文件并设置 `cal_file=...` + `cal_ind_enable=Y` 即可。**

**下一轮实验（一次崩溃预算）：**
- 先零风险扫描 `/lib/firmware/image/`、`/persist`、`/firmware`
  找 cal 相关文件（文件名可能含 `cal`、`temp_bin`、`nv`）
- 找到后：`cal_ind_enable=Y cal_file=<path>` + `skip_cal_report=N`
- 若 cal 被 FW 接受，WLAN_CFG 就不再让 FW 崩，有望走到 CE

### 19.5 本轮状态
- 崩溃计入：EDL #22（`daemon_id=N skip_cal_report=N`）
- 设备已恢复，SSH 可用
- 当前配置仍是危险组合，**需改回安全基线**

## 20. P1-a-24：stock CE 配置逐字节核对 + host_version 唯一差异（关键）

### 20.1 修正 §19 的错误结论

**§19 说 "FW 是 HL.2 老固件、与 mainline HL.3 不兼容" —— 错误。**

实测三份固件版本：

| 文件 | 大小 | 版本 |
|---|---|---|
| `work/fw-analysis/wlanmdsp.mbn`（stock X8，运行中） | 3651800 | `WLAN.HL.2.0.1.c10-00085-QCAHLSWMTPLZ-1.163536.1` |
| `work/wifi-stage/.../wlanmdsp.mbn`（upstream ath10k-firmware） | 3725044 | `WLAN.HL.2.0-01387-QCAHLSWMTPLZ-1` |

**两者都是 HL.2.0**。upstream ath10k 的 WCN3990 支持本来就是 HL.2.0。
设备实际加载 `/firmware/image/wlanmdsp.mbn`（vendor 3651800B，md5 `89f5616e2857527eab7a9b233a2b5b62`），
与运行时 FW build id 完全吻合 → 固件来源已确认，版本不是问题。

### 20.2 stock `qca_cld3_wlan.ko` 的 CE 配置表逐字节核对

从 `logs/wlan_re_stock_2026-10-14/bin/qca_cld3_wlan.ko`（7.8MB，符号完整）提取：

```python
target_ce_cfg_wcn3990   @ .data 0x3f678, 288B = 12 × 24B
host_ce_cfg_wcn3990     @ .data 0x3f4f8, 384B = 12 × 32B
target_shadow_reg_cfg_map @ .data 0x3fbb8, 48B = 12 × 4B
target_service_to_ce_map_wlan @ .data 0x3ebc0, 252B = 21 × 12B
shadow_cfg_sz   = 48   (= 12 条)
target_service_to_ce_map_sz = 252 (= 21 条)
```

**stock `target_ce_cfg_wcn3990`（12 条全部）：**

| CE | dir | nentries | nbytes_max | flags |
|---|---|---|---|---|
| 0 | OUT(2) | 32 | 2048 | 0 |
| 1 | IN(1) | 32 | 2048 | 0 |
| 2 | IN(1) | 64 | 2048 | 0 |
| 3 | OUT(2) | 32 | 2048 | 0 |
| 4 | OUT(2) | 256 | 256 | DIS_INTR(8) |
| 5 | OUT(2) | 1024 | 64 | DIS_INTR(8) |
| 6 | INOUT(3) | 32 | 16384 | 0 |
| 7 | 4 | 0 | 0 | DIS_INTR(8) |
| 8 | IN(1) | 32 | 2048 | 0 |
| 9-11 | IN(1) | 32 | 2048 | 0 |

**与 mainline `snoc.c:600-705` 的 `target_ce_config_wlan` 完全一致（逐字段）。**

**stock `target_shadow_reg_cfg_map`（12 条）：**
`(0,0x3c) (3,0x3c) (4,0x3c) (5,0x3c) (7,0x3c) (1,0x40) (2,0x40) (7,0x40) (8,0x40) (9,0x40) (10,0x40) (11,0x40)`
**与 mainline `snoc.c:424` 完全一致**（`SRC_WR_IDX_OFFSET=0x3C`、`DST_WR_IDX_OFFSET=0x40`）。

**stock `target_service_to_ce_map_wlan`（21 条）：**
`0104/OUT/3, 0104/IN/2, 0102/OUT/3, 0102/IN/2, 0101/OUT/3, 0101/IN/2, 0103/OUT/3, 0103/IN/2, 0100/OUT/3, 0100/IN/2, 0001/OUT/0, 0001/IN/2, fe00/OUT/0, fe00/IN/2, 0300/OUT/4, 0300/IN/1, 0500/OUT/5, 0301/IN/9, 0302/IN/10, 0600/IN/11, 0000/0/0`
**与 mainline `snoc.c:718-830` 完全一致**（含未用占位条目）。

**结论：CE 配置、shadow_reg、svc_map 三张表全部与 stock 逐字节相同 → WLAN_CFG 内容不是问题。**

### 20.3 MSA 权限映射核对

stock `icnss.c:239` 非 secure 列表 = `{VMID_MSS_MSA, VMID_WLAN, VMID_WLAN_CE}` 全部 RW；
secure 列表 = `{VMID_MSS_MSA, VMID_WLAN}`。
mainline `qmi.c:61` 非 secure = 3 个 VMID（含 WLAN_CE），secure = 2 个 → **完全等价**。

FW 实际报告的 mem_region（#22 日志）：
```
region 0: addr 0x93300000 size 0x4000  flag 1 (secure)
region 1: addr 0x93304000 size 0xfc000 flag 0 (non-secure)
```
mainline 两个都正确 map（§18 已证 BDF 下载成功说明 MSA 可写）。

### 20.4 唯一剩余的实质性差异：host_version

**stock `icnss.c:3248` `icnss_wlan_enable()`：**
```c
if (!config || !host_version) {           // ← host_version 为 NULL 直接 EINVAL
    icnss_pr_err("Invalid cfg pointer...");
    return -EINVAL;
}
...
req.host_version_valid = 1;               // ← 必发
strlcpy(req.host_version, host_version, QMI_WLFW_MAX_STR_LEN_V01 + 1);
```

**mainline `qmi.c:470` `ath10k_qmi_cfg_send_sync_msg()`：**
```c
req->host_version_valid = 0;              // ← 完全不发
...
ath10k_qmi_wlan_enable(ar, &cfg, mode, NULL);   // snoc.c:1378 传 NULL
```

**对比其余字段：** tgt_cfg/svc_cfg/shadow_reg 全部逐字节一致，
**`host_version` 是 WLAN_CFG 里唯一与 stock 不同的字段。**

stock 传入的实际字符串（`qca_cld3_wlan.ko` 内含）：`5.1.1.50S`
（stock dmesg: `Host SW:5.1.1.50S, FW:2.0.1.85.1, HW:HW_VERSION=40030001`）

**FW 侧证据：** X8 `wlanmdsp.mbn` 含字符串 `host version :   %s` →
FW 确实解析并使用该字段。

### 20.5 FW 硬件初始化路径（新证据，解释 WLAN_MODE 阶段崩溃）

X8 `wlanmdsp.mbn` 中 `platform_helium.c` 的真实寄存器操作：

```
plat_hw_axi_bridge_reset: HWIO_GCC_WCSS_AXI_M_CBCR_IN 0x%x
plat_hw_reset:            HWIO_GCC_WCSS_AXI_M_CBCR_IN 0x%x
plat_hw_reset:            GCC_WCSS_RESTART 0x%x
plat_hw_reset:            HWIO_GCC_WCSS_AHB_S0_CBCR_IN 0x%x
plat_hw_reset:            HWIO_GCC_WCSS_RESTART_IN 0x%x
plat_reset_sr:            HWIO_GCC_WCSS_MISC_ADDR read = 0x%x
plat_reset_sr:            HWIO_GCC_WCSS_MISC_ADDR after write = 0x%x
plat_reset_sr:            Non-zero value found in shadow value addr 0x%x after SR reset
CCPM SR wake-sleep state polling successful; HW is out of reset 0x%x
CCPM SR wake-sleep state polling pending; HW is still in reset 0x%x
CCPM SR wake-sleep state polling failed!
Shadow register initialization failed; corrupted config
wlfw_handle_wlan_cfg_req: error - plat_set_one_ce_service_map_cfg
platform_common.c:plat_set_one_ce_service_map_cfg: ERROR - idx %d > PIPE_TO_CE_MAP_CNT %d
wlfw_handle_wlan_cfg_req: svc_cfg_len - %d
```

→ **WLAN_MODE 阶段 FW 会直接 MMIO 写 GCC 的 WCSS AXI/AHB 时钟使能与复位寄存器，
然后轮询 CCPM SR wake-sleep 状态，再复位 shadow register。**
若这些访问失败或轮询超时 → WDT/XPU → 900e。

**mainline `gcc-sdm670.c` 与 stock 内核都没有注册 WCSS 时钟**
（stock 只有 `gcc-sdm845.c`；mainline `grep -nE "WCSS" gcc-sdm670.c` 无命中）
→ 这些 GCC 门控由 XBL 预设，Linux 不管理，**两侧等价，不是差异**。
`clk_summary` 证实 `rf_clk2` 38400000Hz、hardware enable=Y，consumer=`18800000.wifi/cxo_ref_clk_pin`。

### 20.6 下一次实验设计（一次崩溃预算）

**假设 H：** FW 的 `wlfw_handle_wlan_cfg_req` 会解析 `host_version`；
缺失时走默认/异常路径，导致 WLAN_MODE 阶段 `plat_hw_reset` 时序错误 → 900e。

**实验：** 给 `ath10k_qmi_cfg_send_sync_msg` 填 `host_version_valid=1` +
`host_version="5.1.1.50S"`（stock qcacld 原值），其余全部保持安全基线。

**信息量：**
- 若不再崩 / 走到 init_pipes 之后 → 直接打开 wlan0 路径，突破
- 若仍崩在同一处 → 排除 host_version，锁定 FW 侧 GCC WCSS / XPU 初始化，
  下一步转向「mainline 显式使能 GCC WCSS 门控」或「检查 XBL 是否留门控关闭」

**风险：** 和 #22 相同的 900e 单次崩溃，需物理恢复。

### 20.7 实测结果：host_version="5.1.1.50S" 仍然 900e（EDL #23）

**实验配置：**
```
options ath10k_snoc mode_probe=N cal_ind_enable=N fw_init_done_ind=Y req_mem_ind=Y \
  skip_cal_report=N power_on_late=Y host_version=5.1.1.50S
options ath10k_core debug_mask=0x300020
```
ko sha256 `e40b2895bdf59d16c2268fc9b9d4edd7c219dab3fc8fffeb74bed0129f7fa3be`
（新增 `host_version` 模块参数；`qmi.c` 填 `host_version_valid=1` + strscpy；
`snoc.c` 传参代替原来的 `NULL`）

**结果：** 用户报告 900e → 进入 EDL（QUSB_BULK）。

**结论：`host_version` 不是根因。** WLAN_CFG 的三张配置表（tgt_cfg/svc_cfg/shadow_reg）
与 stock 逐字节相同、MSA 权限等价、host_version 现已补齐为 stock 原值，
**host 侧发给 FW 的 WLAN_CFG 已与 stock 完全一致，FW 仍在 WLAN_MODE 阶段崩溃。**

→ 剩余差异只能在 FW 侧硬件初始化路径（`plat_hw_reset` / `plat_reset_sr` /
GCC WCSS 门控 / XPU），或 WLFW 服务时序（PDR/双 client）上。

**EDL 台账更新：**

| # | 场景 |
|---|---|
| 22 | daemon_id=N + skip_cal_report=N（KNEL 标准路径），崩在 WLAN_CFG 后 / WLAN_MODE 前 |
| **23** | **host_version=5.1.1.50S + skip_cal_report=N，仍 900e** |

**host 侧 WLAN_CFG 差异清单（现已全部清零）：**

| 字段 | stock | mainline 原状 | 本轮后 |
|---|---|---|---|
| tgt_cfg (12条) | 表 A | 表 A | ✅ 一致 |
| svc_cfg (21条) | 表 B | 表 B | ✅ 一致 |
| shadow_reg (12条) | 表 C | 表 C | ✅ 一致 |
| host_version | "5.1.1.50S" | 不发 | ✅ 已补齐（无效，仍崩） |
| MSA 权限 VMID | 3/2 | 3/2 | ✅ 一致 |

→ **WLAN_CFG 方向彻底关闭。**

### 20.8 重要更正：EDL #23 是无效实验（部署后未重启）

**时间线核对：**

| 事件 | 证据 |
|---|---|
| 部署前设备 uptime | `08:24:54 up 24 min`（≈1440s） |
| 部署 ko + 写 modprobe.d | 约 1 分钟，**未 reboot** |
| 崩溃时刻 | 日志 `[1578.985]`（≈26.3 min） |
| 差值 | 1440s + ~138s ≈ 1578s **完全吻合同一次启动** |

**因此 #23 崩溃时加载的仍是旧 ko（`a03316db...`，无 `host_version` 参数）**，
`modprobe.d` 的改动只在重启后生效。日志中缺少
`qmi: WLAN_CFG host_version="..."` 打印即为此原因。

→ **#23 只是 #22 的重复，`host_version` 假设尚未被检验。**

**流程教训（写入规则）：**
> 修改 `modprobe.d` 或替换 .ko 后，**必须 reboot 才能生效**。
> 部署后先 `reboot`，再核对 `/sys/module/ath10k_snoc/parameters/`
> 与 `/proc/modules` 的加载时刻，然后才启动 modem。

### 20.9 增加 WLAN_MODE 发送边界探针（下一次实验）

为区分「FW 在处理 WLAN_MODE 时死」vs「FW 在 WLAN_CFG 完成后自己死」，
在 `ath10k_qmi_mode_send_sync_msg()` 的 `qmi_send_request()` 前后加 `pr_info`：

- `X8PROBE: sending WLAN_MODE (msg 0x22)` — 发之前
- `X8PROBE: WLAN_MODE send returned ret=%d` — 发之后（返回即已入 socket）

这样下一次崩溃日志能精确定位 host 是否真的发出了 0x22。

### 20.10 实测结果：host_version 有效实验仍 900e（EDL #24）

**本次为有效实验**（部署后已 reboot，参数确认生效）：

| 检查项 | 结果 |
|---|---|
| 设备重启后 uptime | 0 min（确认重启） |
| `/sys/module/ath10k_snoc/parameters/host_version` | `5.1.1.50S` ✅ |
| `skip_cal_report` | `N` ✅ |
| ko sha256 | `0fec09be577ab969157b67dd00acabf2c315be80d26ec4ac3dc4097c8fa52233` |
| `modules.dep` | 存在且含 ath10k_snoc ✅ |
| 崩溃表现 | SSH 立即断开 → `05c6:900e` QUSB_BULK |

**结论（确定性）：`host_version` 不是根因。**

host 侧 `WLAN_CFG(0x23)` 的全部字段现已与 stock 逐字节一致：

| 字段 | stock | 本次实验 |
|---|---|---|
| tgt_cfg (12 条) | 表 A | ✅ 表 A |
| svc_cfg (21 条) | 表 B | ✅ 表 B |
| shadow_reg (12 条) | 表 C | ✅ 表 C |
| host_version | "5.1.1.50S" | ✅ "5.1.1.50S" |
| MSA VMID 权限 | 3/2 | ✅ 3/2 |
| WLAN_MODE mode 值 | 0 (MISSION) | ✅ 0 |
| hw_debug | 0 | ✅ 0 |

→ **应发给 FW 的 WLAN_CFG 已 100% 复制 stock，FW 仍在 WLAN_MODE 阶段崩溃。
WLAN_CFG 方向彻底关闭，host 侧配置不再是嫌疑。**

**EDL 台账：**

| # | 场景 | 有效性 |
|---|---|---|
| 23 | 部署 host_version 但未 reboot | ❌ 无效（旧 ko） |
| **24** | **host_version=5.1.1.50S（重启后确认生效）** | ✅ **有效，仍 900e** |

### 20.11 剩余嫌疑清单（host 侧已全部排除）

已逐项排除（有实测证据）：
- ✅ WLAN_CFG 全部字段（tgt/svc/shadow/host_version/mode/hw_debug）
- ✅ MSA 权限映射（VMID 目标、secure/non-secure 分组）
- ✅ 电源 5 轨、时钟 cxo_ref_clk_pin
- ✅ DT（与 Pixel 3a 逐字段一致）
- ✅ IOMMU / SMMU（direct DMA，与 Pixel 3a 等价）
- ✅ client_id（KNEL/KNEN 都崩）
- ✅ BDF（stock 默认 bdwlan.bin，19152B，board_info_valid=0 与 stock 一致）
- ✅ cal 指示（0x28 从未发出；cal_ind_enable=Y 历史必崩）
- ✅ 代码路径顺序（与 upstream ath10k 完全一致）

**未排除（下一步方向）：**

1. **PDR / WLFW 服务时序**：stock 有 `service-notifier` 在 `[7.42]` 报告
   `msm/modem/wlan_pd state 0x1fffffff`，`icnss` 在 `[7.43]` 收到
   `QMI Server Connected: state 0x981`，而 FW_READY 在 `[11.16]`。
   mainline 的 pdr 通知在 `[54.358]` 才到（modem 启动更晚）。
   **时序差异巨大（stock 4s vs mainline 54s 系统时间）**，
   但这是绝对时间差，不是相对顺序差。

2. **FW 侧 `plat_hw_reset` 的 GCC WCSS 寄存器写**：
   `HWIO_GCC_WCSS_AXI_M_CBCR_IN`、`GCC_WCSS_RESTART`、
   `HWIO_GCC_WCSS_MISC_ADDR`。若 XBL 未开这些门控，FW 写入会挂死 → WDT → 900e。
   **验证方法：** 从 XBL/stock 侧确认这些寄存器的默认值，或让 mainline 预先写一次。

3. **XPU 对 WCSS BAR 的权限**：
   §17 已证 FW 未运行时读 0x0 即复位。
   FW 运行后（FW_READY 后）host 尚不可读，但**FW 自己可以读**。
   WLAN_MODE 时 FW 复位 AXI bridge，可能导致 host 的 ioremap 失效 →
   下一次 host CE 访问就崩（但本次崩溃在 host 访问之前）。

4. **WLFW 双 client 模型**（§16/§17 提出，未验证）：
   stock 上 `cnss-daemon`(KNEN) 与 `icnss`(KNEL) **两个 QMI 连接并存**。
   mainline 只有一个。FW 的 `qmi_plat_check_state` 可能要求特定 client 顺序。
   **这是目前唯一未被实测排除的协议层差异。**

### 20.12 下一步：转向 WLFW 双 client / PDR 时序（不再碰 WLAN_CFG）

优先级：
1. **零崩溃取证**：反汇编 vendor `wlanmdsp.mbn` 的
   `wlfw_handle_wlan_mode_req` 与 `qmi_plat_check_state`，
   确认 WLAN_MODE 之后 FW 立即做什么、依赖什么前置状态。
2. 若指向 GCC WCSS 门控 → 设计一次「host 预写 GCC WCSS」实验。
3. 若指向双 client → 用第二 QMI handle（KNEN）并行测试。

## 21. P1-a-25：崩溃点精确定位在 host 的 qmi_send_request() 内部（突破性）

### 21.1 决定性证据（EDL #24 日志，探针生效）

```
[63.306192] qmi mode 0 config 00000000a4e9da41
[63.306209] qmi: WLAN_CFG host_version="5.1.1.50S"      <- host_version 确实发送
[63.306680] QMITRACE type=2 msg_id=0x23 txn=11 len=14    <- WLAN_CFG 响应成功
[63.306739] qmi config request completed
[63.306756] X8PROBE: sending WLAN_MODE (msg 0x22) mode=0 <- 探针 1（发送前）
<<< 日志结束，900e >>>
```

**缺少探针 2**（`X8PROBE: WLAN_MODE send returned ret=%d`）。
探针 2 在 `qmi_send_request()` 返回后立即打印。

→ **`qmi_send_request()` 没有返回。host 内核在该函数内部就死了。**

### 21.2 因果链彻底改写

**旧假设（§19/§20）：** FW 收到 WLAN_MODE 后处理时崩溃。
**新事实（§21）：** host 在**发送** WLAN_MODE 的过程中（`qmi_send_request` 内部）就崩溃。
FW 根本没收到这条消息。

### 21.3 `qmi_send_request()` 内部做什么

调用链（`drivers/soc/qcom/qmi_interface.c`）：

```
qmi_send_request
 └─ qmi_send_message
     ├─ qmi_encode_message  (纯内存，安全)
     └─ kernel_sendmsg(qmi->sock, &msg, &iov, 1, len)
         └─ qrtr socket sendmsg  →  qrtr_sendmsg()
             └─ 向 QRTR 的传输层投递 → SMD/GLINK/共享内存 FIFO
```

**关键：`kernel_sendmsg` 到 QRTR socket 时，若对端（WLFW 服务）的传输通道是
共享内存 FIFO，内核会写入预留内存并可能触发 doorbell/interrupt。**

**WLAN_MODE 的消息体是 11 字节（`WLFW_WLAN_MODE_REQ_MSG_V01_MAX_MSG_LEN`），
比 WLAN_CFG（803 字节上限）小得多。** 但注意：

| 消息 | 大小 | 结果 |
|---|---|---|
| ind_register (0x20) | ~25B | ✅ 成功 |
| msa_info (0x2d) | 44B | ✅ 成功 |
| cap (0x24) | 130B | ✅ 成功 |
| vbatt (0x32) | 14B | ✅ 成功 |
| bdf_download (0x25) | 4 片 | ✅ 成功 |
| cal_report (0x26) | 14B | ✅ 成功 |
| **wlan_cfg (0x23)** | **803B** | ✅ **成功** |
| **wlan_mode (0x22)** | **11B** | ❌ **host 崩溃** |

**大小不是因素**（803B 都成功了，11B 却崩）。

→ **不是缓冲区/长度问题，而是 WLAN_MODE 触发了某种状态转换。**

### 21.4 为什么 WLAN_MODE 特别？

两种可能：

**A. FW 在收到 WLAN_MODE 后的极短窗口内触发了硬件动作，
   崩溃恰好发生在 host 的 sendmsg 期间（时间上重叠）。**
   `qmi_send_request` 是异步的（`QMI_REQUEST`，不等响应），
   sendmsg 返回后立即打印探针 2。若 FW 在 sendmsg 完成前就崩了 SoC，
   探针 2 永远不会执行。
   → **这与「FW 处理 WLAN_MODE 崩溃」完全兼容，只是崩溃窗口更早。**

**B. host 的 sendmsg 本身触发 XPU 违规**（例如写 WCSS 共享内存 FIFO）。

**区分 A 和 B 的关键：** `qmi_send_request` 非阻塞，sendmsg 是纯内存操作
（QRTR 本地 socket），不直接碰 WCSS 寄存器。
→ **A 更可能：FW 收到 WLAN_MODE 后立刻崩溃，时间上覆盖了 sendmsg 尾部。**

**这与 §17 的"FW 打开 AXI 窗口"吻合：**
FW 处理 WLAN_MODE 时执行 `plat_hw_reset`（写 GCC WCSS 寄存器），
若该操作触发 XPU/WDT，SoC 立即复位——此时 host 刚好在 sendmsg 之后、
探针 2 之前。

### 21.5 修正后的结论

| 项 | 结论 |
|---|---|
| host 侧 WLAN_CFG | ✅ 100% 等于 stock，已排除 |
| host_version | ✅ 已发，无效 |
| WLAN_MODE 消息本身 | ✅ host 构造并发出（探针 1 已打印） |
| 崩溃归属 | **FW 处理 WLAN_MODE 时（`plat_hw_reset` 阶段）** |
| 待验证 | FW 的 `plat_hw_reset` 写 GCC WCSS 为何失败 |

### 21.6 edl #25 之后的方向（不变，但更聚焦）

**核心问题变成：FW 在 `plat_hw_reset` 里写 GCC WCSS 寄存器时为什么挂？**

X8 FW 字符串（`platform_helium.c`）：
```
plat_hw_axi_bridge_reset: HWIO_GCC_WCSS_AXI_M_CBCR_IN 0x%x
plat_hw_reset:            HWIO_GCC_WCSS_AXI_M_CBCR_IN 0x%x
plat_hw_reset:            GCC_WCSS_RESTART 0x%x
plat_hw_reset:            HWIO_GCC_WCSS_AHB_S0_CBCR_IN 0x%x
plat_hw_reset:            HWIO_GCC_WCSS_RESTART_IN 0x%x
plat_reset_sr:            HWIO_GCC_WCSS_MISC_ADDR read = 0x%x
```

**最可能：XBL 在启动时把 GCC WCSS 时钟域关闭/隔离，
stock 有某处（TZ/XBL/icnss）在这些寄存器可访问前先把它们打开。
mainline 完全没有这一步。**

**下一步（零崩溃优先）：**
1. 反汇编 Hexagon FW 的 `plat_hw_reset`，确认它写的寄存器地址与期望值
2. 查 mainline/stock DT 或 XBL 里是否有这些 GCC 寄存器的预配置
3. 若确认需要 host 预开 GCC WCSS 门控 → 设计一次受控实验（写 GCC 寄存器）

### 21.7 决定性修正：EDL #26 证明 WLAN_MODE 完全成功，崩溃在 init_pipes

**探针升级**：发送前 sleep 3s，发送后 delay 2s，全用 `pr_emerg`。

**EDL #26 日志（`/tmp/opencode/crash26.log`，44740B）：**

```
[372.208947] X8PROBE: MODE-1 about to send, sleeping 3s first
[375.213032] X8PROBE: MODE-2 awake after 3s, still alive, sending now mode=0
[375.219083] X8PROBE: MODE-3 send returned ret=0 (host-side sendmsg OK)
[375.267635] QMITRACE type=2 msg_id=0x22 txn=12 len=14      <- FW 响应 WLAN_MODE!
[377.226261] X8PROBE: MODE-4 still alive 2s after send, waiting resp
<<< 崩溃 >>>
```

**结论（确定性）：**

| 阶段 | 结果 |
|---|---|
| WLAN_CFG 发送 | ✅ 成功（resp txn=11） |
| WLAN_MODE 发送 | ✅ `sendmsg ret=0` |
| WLAN_MODE FW 响应 | ✅ **`QMITRACE type=2 msg_id=0x22`（RESPONSE，14B）** |
| 之后 2 秒 | ✅ host 存活（MODE-4） |
| 崩溃位置 | **`qmi_txn_wait` 返回后 → `init_pipes`（CE 初始化）** |

**§21 的"崩溃在 qmi_send_request 内部"是错误推论**——#24 中探针 2 丢失
只是因为 `sending` 与 `send returned` 间隔在微秒级，`sync` 来不及落盘。
EDL #26 用 3 秒时间隔离证明 host 发送路径完全正常。

### 21.8 修正后的完整因果链

```
FW_READY_IND  → WLAN_CFG (0x23) 成功
              → WLAN_MODE (0x22) 成功，FW 响应
              → qmi_txn_wait 返回 0
              → ath10k_snoc_hif_power_up 继续
              → ath10k_snoc_init_pipes(ar_snoc)   ← 崩溃点
```

`init_pipes` 做的事（snoc.c:1312 起）：
1. 遍历 `target_ce_config_wlan` 的 12 个 CE
2. `ath10k_snoc_read32(ar_snoc, CE_WRAPPER_BASE + ...)` 读 CE wrapper 寄存器
3. 对每个 CE 的 src/dst ring 做 `write32` 配置
4. 读 `CE_WRAPPER_..._CURRENT_SRC_RING` 等回读

**`ce0_base_address = 0x00240000`（membase 0x18800000 → 绝对 0x1AC00000）。**

→ host 首次真正访问 WCSS CE 寄存器窗口。之前所有 WLFW 交互都走 QRTR（SMD/SMP2P 共享内存），**不碰 CE 寄存器**。

### 21.9 为什么 stock 能过、mainline 不能（新假设）

关键差异候选：

1. **FW 在 WLAN_MODE(MISSION) 后进入睡眠（CCPM SR）**：
   FW 字符串 `CCPM SR wake-sleep state polling`、`Shadow register wake-sleep state polling failed!`
   stock icnss 在 WLAN_MODE 响应后**立即**做 CE init（无延迟），
   我们的 MODE-4 探针 delay 了 2 秒 → 给 FW 时间入睡 → CE 窗口关闭 → host 访问 hang。

2. **AWGN/XPU 对 CE 窗口的授权**：需 TZ 配置，§20 认为等价。

**优先验证 1（成本低、可直接测）：** 去掉 2 秒 delay，WLAN_MODE 响应后立即 init_pipes。
若不再崩 → 时序/睡眠问题，stock 快路径可用。
若仍崩 → 崩溃确实在 CE 寄存器访问，需查 XPU/GC 门控。

### 21.10 EDL 台账更新

| # | 场景 | 结果 |
|---|---|---|
| 24 | host_version + WLAN_MODE 探针（无延时） | 900e（探针 2 丢失，误判） |
| 25 | 同上 + 3s/2s 延时探针 | 900e，**日志丢失**（crashcatch 未启动） |
| **26** | **同上，crashcatch 修正后** | **900e，日志完整：WLAN_MODE 成功，崩溃在 init_pipes** |

### 21.11 EDL #28（无延时）：崩溃点最终确定在 FW 处理 WLAN_MODE 期间

**探针**：去掉所有延时，`MODE-1` 发送前、`MODE-2` 发送后立即打印。

**日志（`/tmp/opencode/crash28.log`，44193B）：**

```
[222.237660] ath10k_snoc_hif_power_up:WCN3990 driver state = 0
[222.237681] X8PROBE: hif_power_up: before wlan_enable
[222.237696] qmi mode 0 config 000000001edb274b
[222.237730] qmi: WLAN_CFG host_version="5.1.1.50S"
[222.238198] QMITRACE type=2 msg_id=0x23 txn=11 len=14     <- WLAN_CFG 响应
[222.238257] qmi config request completed
[222.238278] X8PROBE: MODE-1 sending now (no delay) mode=0
[222.244363] X8PROBE: MODE-2 send returned ret=0
<<< 崩溃，无 WLAN_MODE 响应 >>>
```

### 21.12 两次实验对照 —— 结论收敛

| 实验 | 探针延时 | WLAN_MODE 响应 | 崩溃位置 |
|---|---|---|---|
| #26 | 发送前 3s、发送后 2s | ✅ `msg_id=0x22 txn=12` 到达 | `qmi_txn_wait` 等待中（**响应后**） |
| **#28** | **无** | ❌ **从未到达** | `qmi_txn_wait` 等待中（**响应前**） |

**两次都崩在 `qmi_txn_wait()` 里，即等待 FW 的 WLAN_MODE 响应期间。
#26 里 FW 恰好在 2s 窗口内把响应发出来了，但随后仍然崩溃。**

→ **崩溃点在 FW 的 `wlfw_handle_wlan_mode_req` 处理过程中（响应发出前后），
不在 host 的任何代码路径上。**

### 21.13 host 侧可能的干预面已全部排除（21.14 之后的剩余项）

已实测排除：
- WLAN_CFG 全字段（含 host_version）——#24/#26/#28 均发对
- WLAN_MODE 的 host 发送路径——#28 `ret=0`
- MSA 权限/区域——§20.3，FW 报 2 区域，映射完成
- CE 配置表——§20.2 逐字节等于 stock
- 时序——#26 给 FW 3s 前置时间仍崩

**剩余唯一变量：FW 执行环境（GCC/AOSS 门控、XPU、或 modem 侧提供的某资源）。**

### 21.14 下一步：FW `wlfw_handle_wlan_mode_req` 静态定位

目标：找到该函数 → 看它在发响应前后做了什么 → 定位具体 MMIO 写。

方法（已探明固件结构）：
- ELF32 Hexagon（Machine: QUALCOMM DSP6），entry 0xb0000000
- 段：text 0xb0000000+0x2d99d8，data 0xb0300000(filesz 0x23610/memsz 0x3f2b44)，rodata 0xb06f3000+0x588d8
- 符号表被剥离，只有 230 个导入符号（value=0）
- 字符串通过 **BSS 内运行时填充的指针表**引用（0xb06c37xx），静态无法直接定位
- 可用的静态线索：`rX = ##<decimal>` 直接常量（有 12380 个在镜像区间内）
- 已知关键字符串：`qmi_platform.c:wlfw_handle_wlan_cfg_req: svc_cfg_len` @0xb02ae21b/0xb02d6300/0xb073f7af

**替代路径（更省时）：** 用 `qmi_plat_check_state` 字符串的三处地址
（0xb073f037/0xb073f08f/0xb073f0e7）确认 QMI 平台的 check_state 逻辑，
判断 FW 是否因某个前置状态未满足而在 WLAN_MODE 中走异常路径。

**实验路径（信息量更高、只需 1 次 EDL）：**
在 modem 启动前，从 AP 侧预写 GCC/AOSS 的 WCSS 门控寄存器
（`AOSS_CC_WCSS_RESTART` @0x0c4c0000、GCC WCSS CBCR），
排除"XBL 未开 WCSS 时钟门控"假设。

### 21.15 关键发现：AP 读 AOSS CC (0x0c2a0000) 直接导致 900e

**实验（EDL #29，意外但极有价值）：**

用 `/dev/mem` mmap 读 `0x0c2a0000`（AOSS CC 基址，mainline 已由
`reset-controller@c2a0000` 驱动注册到 iomem）→ **SSH 立即掉线，设备 900e**。

```
/home/user/mmio 0x0c2a0000 r   → 无输出，SSH 断 → 900e
```

**iomem 确认该区域已被驱动 claim：**
```
0c2a0000-0c2d0fff : c2a0000.reset-controller reset-controller@c2a0000
```

### 21.16 意义：AOSS CC 对 AP 也是"禁区"

这解释了 FW 崩溃的机制：

`plat_hw_reset` 会写：
- `HWIO_GCC_WCSS_AXI_M_CBCR_IN`
- `GCC_WCSS_RESTART` = **AOSS_CC_WCSS_RESTART @ 0x0c4c0000**
- `HWIO_GCC_WCSS_AHB_S0_CBCR_IN`
- `HWIO_GCC_WCSS_RESTART_IN`
- `HWIO_GCC_WCSS_MISC_ADDR`

固件中确证存在 `0x0c4c0000` 常量（file off 0x2bf8a6/0x2bf91e/0x2bf92a），
与 `AOSS_CC_WCSS_RESTART = AOSS_BASE(0x0c2a0000) + 0x20000 = 0x0c4c0000` 完全吻合。

**如果 AP 读该区都触发 NoC→900e，那么 WCSS master 写该区若未被 XPU 授权，
同样会 900e。这与 EDL #27/#28 的崩溃时机（FW 处理 WLAN_MODE 期间）完全一致。**

### 21.17 但 AP 读失败 ≠ WCSS 无权（需谨慎）

两种可能：
1. **XPU 对 AP 的 AOSS CC 访问权限被撤**（mainline 内核未按 XBL 预期配置）
2. **`/dev/mem` mmap 该区域触发了别的问题**（如与 reset 驱动的 mapping 冲突）

**判定方法（零风险）：** 用内核驱动路径读——`reset-qcom-aoss` 驱动已在
`0c2a0000` 注册 iomem。若驱动能正常 probe（它 probe 成功了），说明内核
能访问该区域。**问题是 probe 只是 ioremap，没真正读。**

→ **下一步实验：给 aoss_reset 驱动加一个 debugfs/printk 读操作（或直接
在 wifi probe 前由 host 写一次 AOSS_CC_WCSS_RESTART=0 deassert）。**

### 21.18 stock 与 mainline 的 AOSS CC 差异（关键疑点）

stock 4.9 内核 **没有 `reset-qcom-aoss` 驱动**（该驱动是 mainline 新增）。
stock 内核从不 claim 0x0c2a0000，也从不访问 AOSS CC。
**只有 XBL/TZ 和 WCSS 固件访问它。**

mainline 新增了 `aoss_reset` 驱动并 claim 了 0x0c2a0000-0x0c2d0fff。
**但 AOSS_CC_WCSS_RESTART 在 0x0c4c0000 —— 超出了 claim 范围
（0x0c2a0000+0x31000 = 0x0c2d1000），所以驱动没有映射它。**

**算术核对（已修正）：**
- `AOSS_BASE = 0x0c2a0000`
- `AOSS_CC_WCSS_RESTART` 偏移 = `0x20000`
- `AOSS_CC_MSS_RESTART` 偏移 = `0x10000`
- 因此 WCSS_RESTART = **0x0c2c0000**，MSS_RESTART = **0x0c2b0000**

固件中出现的 `0xc4c0000` 常量 **≠ 0x0c2c0000**，说明它是**另一组地址**
（可能是 WCSS 内部 MPM/AON 寄存器，或 GCC 的不同视图）。
**不要用 0x0c4c0000 定位 AOSS 寄存器。** 之前 §21.15 的实验读了
`0x0c2a0000`（AOSS 基址），确实触发复位——这个观察仍然有效，
但与 FW 的 0xc4c0000 是不同地址。

---

## §22 stock 与 mainline 的 WLFW 消息集合差异（2026-10-26）

### 22.1 决定性发现：stock 从不发送 BDF_DOWNLOAD

`m1852_defconfig`：
```
# CONFIG_CNSS2 is not set
CONFIG_ICNSS=y
```

而 **`WLFW_BDF_DOWNLOAD_REQ_V01`（0x25）的唯一实现位于 `drivers/net/wireless/cnss2/qmi.c:435`
`cnss_wlfw_bdf_dnld_send_sync()`**，即 cnss2 专属。stock 用的是 icnss。

因此 **stock 的 `icnss.c` 从头到尾没有 BDF 下载路径**：
- `grep -n "QMI_WLFW" icnss.c` 得到的 msg_id 列表为：
  VBATT(0x32)、PIN_CONNECT_IND(0x2c)、MSA_INFO(0x2d)、MSA_READY(0x2e)、
  IND_REGISTER(0x20)、CAP(0x24)、WLAN_MODE(0x22)、WLAN_CFG(0x23)、
  INI(0x2f)、ATHDIAG_READ(0x2a)、ATHDIAG_WRITE(0x2b)、REJUVENATE(0x39)、
  REJUVENATE_ACK(0x3a)、DYNAMIC_FEATURE_MASK(0x3b)
- **没有** 0x25 BDF、**没有** 0x26 CAL_REPORT、**没有** 0x28/0x27 cal download

对比 mainline `qmi.c` 的 `ath10k_qmi_...` 流程（`qmi.c:1296-1350`）：
```
fetch_board_file()  →  BDF_DOWNLOAD (0x25, 4 次)  →  MAC_ADDR(0x2a?)
                    →  CAL_REPORT (0x26)          →  athdiag_dump()
```

### 22.2 因此存在一个此前未测的高价值假设

**FW 在 `wlanmdsp.mbn` 内部自带一份默认 BDF/板级配置。**
stock 从不下发 BDF，FW 用自带的那份初始化射频，全部成功。

mainline 主动下发 linux-firmware 的通用 BDF（`board.bin`，md5 `5d9f4016...`，
与设备 `/firmware/image/bdwlan.bin` 相同，19152B），**覆盖了 FW 原本正确的
射频/板级参数**。

于是 FW 在处理 `WLAN_MODE` 时按错误的 BDF 初始化射频 → 硬件访问失败 →
`platform_helium.c:plat_hw_reset` 路径 → WCSS 复位 → AP 侧观测为 900e。

这条假设 **完美解释**：
- 为什么崩溃点固定在 WLAN_MODE（BDF 在此时才被使用）
- 为什么 host 侧一切参数都已对齐却仍然崩
- 为什么 #26 与 #28 表现不同（BDF 解析结果不确定 / 时序竞争）

### 22.3 现成的零重编译验证手段

`ath10k_snoc.ko` 已有模块参数 **`skip_bdf`**（`snoc.c:101-104`）：
```c
bool ath10k_snoc_skip_bdf;
module_param_named(skip_bdf, ath10k_snoc_skip_bdf, bool, 0644);
MODULE_PARM_DESC(skip_bdf, "Skip BDF download (0x25); stock icnss never sends BDF before FW_READY");
```
`qmi.c:1316-1319`：`skip_bdf=1` 时跳到 `skip_bdf:` 标签，**完全不发 0x25**，
随后继续 `send_mac_addr` + `cal_report`（与 stock 的差别只剩 0x26）。

设备当前 ko `bf00ad64...` 已包含该参数，`/sys/module/ath10k_snoc/parameters/skip_bdf` 当前为 `N`。
**只需改 `/etc/modprobe.d/ath10k.conf` 并整机重启即可测试。**

### 22.4 顺带确认（本轮其他核对）

- stock 无 msm_bus/icc 带宽投票（`grep msm_bus|icc_|interconnect` 无命中）→ interconnect 方向彻底排除。
- VMID 常量 stock 与 mainline 完全一致（HLOS=0x3, MSS_MSA=0xF, WLAN=0x18, WLAN_CE=0x19），§20.3 等价性成立。
- stock 的 regulator 只有 4 轨（无 `vdd-3.3-ch1`），mainline 数组 5 轨；日志显示第 5 轨 `ret=0`（dummy），无害。
- mainline `ath10k_qmi_set_fw_log_mode`（0x2f INI）**没有调用者**；stock 的 wlan.ko 会调 `icnss_set_fw_log_mode`。仅影响 FW 日志开关，不是崩溃原因。
- `hif_snoc_enable_bus` 完整反汇编（带重定位）确认**无任何 MMIO 写**，全是间接函数指针调用。
- stock wlan.ko 的 BDF 文件名同类中只有 `bdwlan.bin/bdwlan30/13/20/11.bin`（cnss2 用），与 icnss 无关。
- 设备 `/firmware/image/bdwlan.bin` md5 = `5d9f4016badeea2cea2461a12d6b8b2b`，与 mainline 用的 `board.bin` 完全相同。
  另有 31 个 `bdwlan.bXX` 变体（全 19152B，md5 各异）——它们是 cnss2 的变体命名空间，icnss 不使用。
- AOSS 地址算术修正：`AOSS_BASE=0x0c2a0000`，`WCSS_RESTART=+0x20000=0x0c2c0000`，
  `MSS_RESTART=+0x10000=0x0c2b0000`。FW 中的 `0xc4c0000` 常量 ≠ 0x0c2c0000，
  属于另一组（未证实）地址，不可用于定位 AOSS 寄存器。
- iomem 实测：`0c2a0000-0c2d0fff : c2a0000.reset-controller`；0x0c4c0000 **无任何 iomem claim**。

### 22.5 下一次实验（EDL #30）方案

1. `/etc/modprobe.d/ath10k.conf` 改为：
   ```
   options ath10k_snoc mode_probe=N cal_ind_enable=N fw_init_done_ind=Y req_mem_ind=Y \
       skip_cal_report=N power_on_late=Y host_version=5.1.1.50S skip_bdf=Y
   options ath10k_core debug_mask=0x300020
   ```
2. 无需重新编译/部署 ko（现有 ko 已支持）。
3. 整机 reboot，**验证 uptime 归零**。
4. `depmod -a`，核对 `/sys/module/ath10k_snoc/parameters/skip_bdf` = `Y`。
5. `nohup setsid` 起 crashcatch，校验首行 uptime ≤ 当前 uptime。
6. 启动 modem，取日志。

判读：
- **若越过了 WLAN_MODE 并打印 `after wlan_enable` / 进入 `init_pipes`** → 假设成立，
  后续只需决定"沿用 FW 自带 BDF"还是"换成正确的变体 BDF"。
- **若仍在 WLAN_MODE 崩溃** → BDF 假设排除，回到 FW 侧 `plat_hw_reset` 的其它触发条件
  （此时可再用 athdiag dump 取证）。

---

## §23 EDL #30：skip_bdf 实验 —— BDF 假设被证伪，但换来免 EDL 通道

### 23.1 实验结果

配置：`skip_bdf=Y`（其余同 #28：`skip_cal_report=N power_on_late=Y host_version=5.1.1.50S`），
ko `bf00ad64...`，整机重启并验证 uptime 归零（36s），crashcatch 以 **root** 运行。

时间线（uptime 秒）：
```
118.464872  qmi: skipping BDF download (skip_bdf=1)
118.464879  qmi: sending cal_report
118.464977  QMITRACE type=2 msg_id=0x26 txn=6 len=14
118.465017  qmi cal report request completed
118.963284  qcom-q6v5-mss: fatal error received:
            err_qdi.c:450:EX:wlan_process:1:qmi_platfor:a7:PC=b021e8f0
118.963333  remoteproc: crash detected: type fatal error
```

**关键：整机没有复位。** uptime 从 118 连续到 341+，AP 全程存活，
`/sys/class/remoteproc/remoteproc0/state` = `crashed`，pstore 为空。

### 23.2 PC b021e8f0 的精确语义（静态反汇编确认）

`b021e8f0` 位于 text 段（0xb0000000+0x21e8f0），反汇编：
```
b021e8d0: r0 = memw(##2959963496)        ; 全局 BDF 缓冲区指针
b021e8d8: r4 = lsr(r1,#1)                ; r1 = 长度 → 字数
b021e8dc: r2 = #0
b021e8e0: p0 = tstbit(r1,#0); if (p0.new) jump:nt b021e90c
b021e8e4: if (!p0.new) r3 = #0
b021e8e8: p0 = cmp.eq(r4,#0); if (p0.new) jump:nt b021e90c
b021e8ec: loop0(0xb021e8f0, r4)          ; 循环 r4 次
b021e8f0: r2 = memuh(r0++#2)             ; ★ PC 在此：逐 16-bit 读
b021e8f4: r3 = xor(r2,r3)                ;   累加异或
b021e8fc: r2 = #0
b021e900: immext(#65472); p0 = cmp.eq(r3,##65535)   ; 校验和 == 0xFFFF ?
b021e90c: r0 = r2; jumpr r31
```
**这就是 BDF checksum 校验**（半字异或，比较 0xFFFF）。

调用者 `b021e910`（同一函数）：
```
b021e950: call b021e8d8                  ; 校验 BDF（r1:0 = 19152, r17=buf）
b021e958: r1:0 = combine(##19152, r17)   ; ★ 硬编码 BDF 长度 19152
b021e95c: memw(r18+#24) = r0             ; 保存校验结果
b021e964: if (r0 == 0) jump b021e9b8     ; 校验失败 → 返回错误
b021e96c: r3 = memub(r2+#21)             ; BDF[21]
b021e970: r4 = memub(r2+#20)             ; BDF[20]
b021e974: r4 |= asl(r3,#8); memw(r18+#4) = r4   ; → 版本字段
b021e97c: r3 = memub(r2+#23); r2 = memub(r2+#22)
b021e984: r2 |= asl(r3,#8); memw(r18+#8) = r2   ; → 另一字段
```

**结论：`b021e8f0` 是 FW 解析 BDF 时的 checksum 循环。
`skip_bdf=1` 让 FW 从未收到 BDF，其内部 BDF 缓冲区未初始化（0 或陈旧），
于是该校验循环解引用无效指针 → 异常。**

### 23.3 由此得到的两条硬结论

1. **`skip_bdf=1` 是错误实验**：BDF 是 FW 走完 FW_READY 的**必要条件**，
   不是崩溃原因。BDF 假设（§22.2）**证伪**。
2. **FW 普通异常不会复位整机**：它只上报 `err_qdi.c:450` + PC 并置
   remoteproc 为 crashed，AP 继续运行。
   **⇒ #24/#26/#28 在 WLAN_MODE 阶段把整机打成 900e 的，不是普通 FW 异常，
   而是 FW 主动执行的 SOC 级硬件复位（`platform_helium.c:plat_hw_reset`）。**

### 23.4 新获得的免 EDL 观测通道（重大能力提升）

从现在起，**FW 侧崩溃可以原地观测**：
- 不需要物理恢复、不需要 EDL
- 得到 `err_qdi.c:NNN:EX:<module>:<thread>:<ctx>:PC=<addr>` 精确 PC
- AP 的 dmesg / crashcatch 持续可用

**注意**：崩溃后 remoteproc 处于 `crashed`，要再实验必须**整机重启**
（modem 重启不足以复位 WCSS 子系统，因为 PDR 会走 `plat_hw_reset`）。

### 23.5 修正 §22 的结论

- §22.2 的 "BDF 覆盖破坏 RF 配置导致崩溃" 假设 **错误**，作废。
- 保留 §22.1 的事实：stock icnss 确实不发 BDF，但 stock 的 wlan.ko
  通过 cnss2 之外的路径也不发 —— 说明 **stock FW 的 BDF 由其它组件提供
  （很可能是 modem 固件在 WCSS 启动时自带/由 TZ 预置）**，
  而 mainline 显式下发 BDF 是**必需的**（#30 证明缺失即崩）。

### 23.6 下一步方向

既然确认 WLAN_MODE 崩溃 = FW 主动 `plat_hw_reset`，问题就变成：
**FW 为什么要复位？** 两个候选：
1. FW 内部某项初始化失败 → 走错误处理 → `plat_hw_reset`（自愈尝试）
2. FW 收到的 WLAN_CFG 中某项参数让它认为需要重启 WCSS

下一步用**免 EDL 通道**做低风险试探：
- 在 WLAN_MODE 前用 athdiag 读 FW 内部状态（athdiag 在 `ath10k_qmi_*` 流程尾部
  已自动调用；可设 `athdiag_addr/athdiag_len` 读取 FW 的 BDF 结构或
  `qmi_platform` 全局状态）。
- 或在 `mode_send_sync_msg` 里把 WLAN_MODE 改为 `QMI_WLFW_OFF_V01`(4)，
  验证 FW 是否仍复位 —— 若 OFF 不复位，说明与 mode=0 的射频初始化绑定。

---

## §24 EDL #31：mode=OFF 对照 —— 锁定复位发生在射频初始化路径

### 24.1 实验

新增模块参数 `mode_override`（`snoc.c:91-94`，ko `7e80610a74a7...`），
配置 `skip_bdf=N mode_override=4`（发送 `QMI_WLFW_OFF_V01`），其余同 #28。
整机重启（uptime 归零 39s），crashcatch root 运行，modem 正常启动。

### 24.2 结果（决定性）

```
87.084449  X8PROBE: hif_power_up: before wlan_enable
87.084456  X8PROBE: mode_override active, using 4 instead of 0
87.086755  qmi: WLAN_CFG host_version="5.1.1.50S"
87.087223  QMITRACE type=2 msg_id=0x23 txn=11 len=14      ← CFG 响应
87.087292  qmi config request completed
87.087292  X8PROBE: MODE-1 sending now (no delay) mode=4
87.089558  X8PROBE: MODE-2 send returned ret=0
87.089634  QMITRACE type=2 msg_id=0x22 txn=12 len=14      ← MODE 响应到达
87.091809  more request rejected: 90                       ← QMI error 90
87.091820  failed to send qmi mode: -22
87.091834  soc power off
87.091991  could not power on hif bus (-22)
```

- **FW 在 2.2ms 内正常响应，QMI result=error 90。**
- **无崩溃、无 900e、无 FW fatal、uptime 连续。**
- 驱动干净退出（`-22`），`wlan0` 未创建。

### 24.3 结论（本题的关键分水岭）

| 发送的 mode | FW 行为 |
|---|---|
| **MISSION (0)** | 进入射频/MAC 初始化 → 触发 `plat_hw_reset` → **整机 900e** |
| **OFF (4)** | 立即以 error 90 拒绝 → **完全无副作用** |
| （无 BDF） | BDF 校验解引用无效指针 → `err_qdi.c:450` fatal，**AP 存活** |

**⇒ 900e 不是 QMI 层、不是 WLAN_CFG 解析、不是平台层无条件动作；
它由 `mode=MISSION` 触发的射频初始化路径产生。**
FW 在 MISSION 初始化中遇到某项硬件前置条件不满足 → 走错误恢复 →
`platform_helium.c:plat_hw_reset` → 复位 WCSS → AP 观测 900e。

### 24.4 候选清单收窄（按 `plat_hw_reset` 的实际动作排序）

`plat_hw_reset` 的字符串组（0x35e528–0x35ebc2）给出它读写的寄存器顺序：
```
1. CSS_SR_SW_SCRATCH / WCSS_SR_SW_SCRATCH      (WCSS 内部 SRAM)
2. WCSS_SR_SR_INTERRUPT_ENABLE                 (WCSS 内部)
3. MPM2 config（mpm_wcssaon_config）            (MPM2 @0x0c221000 区域)
4. HWIO_GCC_WCSS_AXI_M_CBCR_IN                 ★ GCC @0x100000
5. WCSS_AHB_S0_CBCR                            ★ GCC
6. GCC_WCSS_RESTART                            ★ GCC
7. WCSS_AXI_M_CBCR.CLK_ARES                    ★ GCC
8. HWIO_GCC_WCSS_AHB_S0_CBCR_IN                ★ GCC
9. HWIO_GCC_WCSS_RESTART_IN                    ★ GCC
10. WCSS_HM_A_PMM_CLKGATE_DISABLE              (WCSS 内部)
11. WCSS_SR_PMM_SR_MSB/LSB, WCSS_SR_WCSSAON_SR_MSB/LSB (WCSS 内部 SRAM)
12. WLAN1_GDSCR / WLAN2_GDSCR / CSS_GDSCR / RFACTRL_GDSCR (WCSS 内部 GDSCR)
```

**这是首次把 `plat_hw_reset` 的完整动作序列静态梳理出来。**
其中 4–9 是 **GCC 的 WCSS 相关 CBCR/RESTART 寄存器（SoC 级）**，
而 #21 已实测：AP 从 `/dev/mem` 读 WCSS 区域即 900e，说明这些寄存器
对 AP 是禁区，**只有 FW 能访问**。

### 24.5 下一步的高价值假设（按可测性排序）

**H1：GCC 的 WCSS AXI/AHB CBCR 被 mainline 的 clock 框架关掉了。**
- `gcc-sdm670_desc` 的 clock 表中**没有** `WCSS_AXI_M_CBCR` / `WCSS_AHB_S0_CBCR`
  对应的 clock 项（§21 已查：`grep wcss gcc-sdm845.c` 无命中）。
- mainline 启动时 `clk_ignore_unused` 在 cmdline 中（§20 已确认），
  **但这只阻止 disable，不阻止 `sync_state()` 阶段对“未消费者”时钟的处理。**
- 若这些 CBCR 在 XBL 交付时是开的、而 mainline 因为不认识它们而保持原样，
  则 **FW 复位时写它们本应无害**。若 mainline 的 GCC 驱动把某个相关
  GDSCR/CBCR 关掉，FW 访问即触发 NoC → 900e。
- **可测**：在设备上用 `/dev/mem` 读 GCC 的 WCSS CBCR（`0x100000` 区，
  **不是** WCSS/MSA/AOSS，实测安全）→ 看 branch enable 位是否为 0。

**H2：FW 的 RF 复位命令（`plat_hw_reset_rf_reset_cmd`）超时。**
- 字符串 `plat_hw_reset RF reset cmd failed` / `plat_hw_reset_rf_xo failed` /
  `CCPM SR wake-sleep state polling failed!` / `Shadow register initialization failed`
- 这些都需要 **PMIC/RF 时钟**就绪。若 mainline 未上电某条 RF 轨或未开
  `rf_clk2`，FW 的 RF 复位命令会超时 → 触发 `plat_hw_reset`。
- §20 已确认 5 轨 regulator 全部 enable 成功、`rf_clk2 38400000Hz` 已开。
  但 **未验证 `vdd-1.3-rfa` 的实际电压是否 1304000**（DT 用 `vreg_l6a_1p3`）。

**H3：`ini_fwlog`（0x2f INI_REQ）缺失。**
- stock 的 wlan.ko 调 `icnss_set_fw_log_mode`，mainline 从不发 0x2f。
- FW 的日志/DIAG 缓冲可能因此未初始化，MISSION 初始化中写日志时出错。
- **可测且零风险**：设 `ini_fwlog=Y`（参数已存在）+ 重启。若崩溃消失，即命中。

**H4：`mac_addr`（0x33）缺失。**
- mainline 的 `send_mac_addr` 只在 `ath10k_snoc_mac_addr` 非空时发送。
  stock 通过 `cnss_utils` 设置 MAC（dmesg: "WLAN MAC address is not set"），
  实际也没设，所以两者一致 → **低优先级**。

### 24.6 立即可做的零风险实验（EDL #32）

**同时打开 `ini_fwlog=Y`**（已有参数，无需编译）：
```
options ath10k_snoc mode_probe=N cal_ind_enable=N fw_init_done_ind=Y req_mem_ind=Y \
    skip_cal_report=N power_on_late=Y host_version=5.1.1.50S skip_bdf=N ini_fwlog=Y
```
- 若仍 900e：H3 排除，但 FW 日志模式已开，**配合 athdiag 可读 FW 日志缓冲**。
- 若不复位但 FW 报错：拿到 FW 侧错误码。

**并在同一轮里用 `athdiag_trigger` 在 FW_READY 后读取 GCC WCSS CBCR**
（`athdiag` 读的是 FW 地址空间，需要 `memtype=0`(MSA) 或 1(DDR)；
GCC 是 AP 物理地址，**athdiag 不能读** —— 这条要放弃，改用 `/dev/mem` 读 GCC）。

**⇒ 修正：H1 必须用 `/home/user/mmio` 读 GCC（0x100000 区，安全），
在 modem 启动后、发送 WLAN_MODE 之前读 WCSS CBCR 的 enable 位。**

---

## §25 900e 就是 Sahara memory-dump：可直接读 DDR 与复位寄存器（工具已打通）

### 25.1 结论先行

**`05c6:900e` 不是无解的 EDL 死局，而是 Qualcomm 的 Sahara memory-debug 模式。**
主机侧 `edl.py`（bkerler/edl）可以直接与它对话读取内存，**不需要任何 firehose
programmer / rawprogram XML**。此前 runA–runI 就是这么读回 2GB DDR 的。

### 25.2 关键坑：一次 900e 只允许一次会话，且会被 reset 吃掉

1. `edl.py memorydump` 在 `dump_partitions()` 末尾**无条件调用 `cmd_reset()`**
   （`sahara.py:564`）。即使 `--partitions=NONE` 过滤掉全部条目，
   循环 0 次后仍然 reset → 设备重启到 fastboot/NCM。这就是"它自己重启了"的真相。
2. 正确的两步握手（照抄 `edl.py` 顺序）：
   ```
   usb connect
   sahara.connect()          # 读设备主动发来的 SAHARA_HELLO_REQ，拿 mode
   # 必须确认 hello.mode == SAHARA_MODE_MEMORY_DEBUG(0x2)
   cmd_hello(MEMORY_DEBUG)   # 回包
   get_rsp()                 # → SAHARA_64BIT_MEMORY_DEBUG(16)，同时置 bit64=True
   read_memory(table) / read_memory(任意地址)
   ```
   **直接 `cmd_hello()` 而不先 `connect()` 会导致会话错乱**，
   之后只能读到 `cmd=1`（设备 HELLO_REQ）或 `cmd=4`（END_TRANSFER）。
3. 会话一旦被消耗（END_TRANSFER / reset），**无法恢复**，必须重新让 FW 崩一次。

### 25.3 Sahara 报告的内存表（每次固定，地址 `0x85ec7088`，长度 `0x9c0`）

```
OCIMEM.BIN        OCIMEM              0x14680000   0x40000
CODERAM.BIN       AOP Code RAM        0x0b000000   0x18000
DATARAM.BIN       AOP Data RAM        0x0b0e0000   0x8000
MSGRAM0..15.BIN   AOP MSGRAM          0x0c300000   0x400 (每个)
SHRM_MEM.BIN      SHRM                0x013e0000   0x10000
DCC_SRAM.BIN      DCC SRAM            0x010a8000   0x8000
PMIC_PON.BIN      Pmic PON stat       0x85eabc80   0x8
PMON_HIS.BIN      PM PON HIST         0x85e97000   0x13c
RST_STAT.BIN      Reset Status        0x85eabc88   0x4
DDR_DATA.BIN      DDR Training        0x85eb057c   0x2000
PIMEM.BIN         PIMEM               0x1c000000   0x200000
FSM_STS.BIN       Aoss rst fsm stat   0x85eabc8c   0x4
FSM_CTRL.BIN      Aoss rst fsm ctrl   0x85eabc90   0x4
LOGDUMP.BIN       log partition       0x20000000   0x4000000
DDRCS0_0.BIN      DDR CS0             0x80000000   0x80000000
DDRCS1_0.BIN      DDR CS1             0x100000000  0x80000000
load.cmm          CMM Script          0x85eb9604   0xb70
```

注意：**表里没有 mpss/wlan_msa 条目**，但它们都在 DDRCS0 的 2GB 范围内
（`mpss@0x8b000000` len 0x7e00000；`wlan_msa@0x93300000` len 0x100000），
只要读写地址落在 DDRCS0 窗口内即可读取。

### 25.4 EDL #32 实测（2026-10-26）

配置：`skip_bdf=N ini_fwlog=Y` + 其余同 #28。崩溃后 900e，单会话 dump 到
`research/wifi-breakthrough-2026-10-25/ramdump-900e-2026-10-26/`：

| 文件 | 内容 | 结果 |
|---|---|---|
| RST_STAT.bin | 4B | **`0x00000203`** |
| FSM_STS.bin | 4B | `0x00000001` |
| FSM_CTRL.bin | 4B | `0x0000001d` |
| PMIC_PON.bin | 8B | `0x1100020040020080` |
| PMON_HIS.bin | 316B | 首 4B = ASCII `NSRP`；`[1]=0x0a070002`、`[2]=0x1b`、`[3]=0x02400211` |
| DDR_DATA.bin | 8KB | DDR 训练数据 |
| **wlan_msa.bin** | **1MB** | **只有 2.05% 非零，且不含任何 FW 字符串/代码** |

### 25.5 wlan_msa.bin 分析：FW 本体不在 MSA

- 全 1MB 里只有 14 段 ≥16B 的非零区，最大一段在 `0x4040`，内容是
  **`0xfefefefe` 填充**（XBL 的清空哨兵）——**MSA 已被 XBL 擦过**。
- 其余非零区在 `0xa5478` 附近，是 17 字节周期的小结构（QMI/共享环元数据），
  不是 FW 代码或数据。
- **结论：900e 时刻 MSA 已被清空，FW 崩溃现场不在 MSA。**
  这也解释了为什么之前 `athdiag` 路线（读 MSA/DDR）拿不到东西。

### 25.6 下一步的正确 dump 目标：mpss 区

FW 作为 modem 内的一个 PD，其运行内存来自 **`mpss@0x8b000000` len `0x7e00000`**
（126MB，no-map）。这才是 FW 的 text/data/bss/栈所在。
下一轮 EDL 应定向 dump：

```
0x8b000000  0x02000000   mpss_head.bin     # FW 镜像头 + 早期段
0x93c00000  0x00200000   mba.bin           # MBA（modem boot loader）
0x93300000  0x00100000   wlan_msa.bin      # 已知被擦，可跳过
```

以及 **`DDRCS1_0` 高地址**（`0x17d000000` 附近，之前 runE 读过的区）。

### 25.7 RST_STAT=0x203 与 PMON_HIS 的一致性

- `PMON_HIS[3] = 0x02400211`，低 16 位 `0x0211`；
  `RST_STAT = 0x203`。两者共享 `0x2`/`0x1` 位，说明 XBL 记录的
  reset reason 与 PMIC PON history 是同一次事件。
- 该组合在 #24/#26/#28 的 900e 中**尚未分别取样对照**，
  下一轮应把每次崩溃的 `RST_STAT` 都存下来，判断是否恒为 `0x203`。
  若恒定，则 900e 的复位类型每次相同，可据此反查 XBL 的 reset-reason 表。

---

## 26. EDL #34 — mpss 32MB dump 成功：FW 崩溃根因定位

日期：2026-10-26 04:11（dump 时 uptime≈437s）

### 26.1 本轮 EDL 流程（已全自动）

`pipeline2.sh` + patch 后的 `dump_sliced.py`：
1. 本地 `arm crashcatch`（首行 `=== crashcatch start 437 uptime=437 ===`，符合 ≤ 当前 uptime）
2. `start_modem.sh` → modem 启动
3. 等 `05c6:900e`（try 22 命中）
4. **单 Sahara 会话**读 `0x8b000000 + 0x02000000`（32MB，8×4MB 分片）
5. 脚本不发 reset，会话结束后设备挂住

**随后发现 Sahara 可以软复位**：向 900e 的 EP_OUT 写
`SAHARA_RESET_REQ (0x07) + len=0x8`，设备立即 USB 断开并重启，
**8 秒内 SSH 恢复（uptime 33s）**，无需任何物理操作。这条已固化为标准收尾动作。

### 26.2 dump 内容判定（关键）

8 个分片非零字节分布：

| 分片 | 物理基址 | 前 64K 非零 | 内容性质 |
|---|---|---|---|
| mpss.0000 | 0x8b000000 | 13322 | QURT 内核（modem FW 头） |
| mpss.0001 | 0x8b400000 | 60755 | 数据 |
| mpss.0002 | 0x8b800000 | 32882 | **ELF Loader / PD 配置表** |
| mpss.0003 | 0x8bc00000 | 63443 | modem 协议栈（LTE 等） |
| mpss.0004 | 0x8c000000 | 51965 | **WLAN PD 的地址空间 + FW 日志环** |
| mpss.0005-0007 | 0x8c400000+ | 0 | 空（mpss 声明 126MB，实际只用到 ~20MB） |

**没有找到 wlanmdsp 的 text/rodata 签名**（`257c0600 1d54496a`、
`wlan_bwa.c:WLAN_BWA_UPDATE_VDEV_`）。说明 FW 代码段不在这 32MB 内，
只有它的**数据段/日志环**落在 `mpss` 里。

### 26.3 PD 配置表（mpss.0002 @ 0x8badbd7c）

modem 的 ELF Loader 完整 PD 表项，字符串+结构相邻：

```
0x8badbda4 "msm/modem/wlan_pd"
0x8badbdba "wlan_process"
0x8badbdc7 "wlanmdsp.mbn"
0x8badbdd7 "/readonly/firmware/image/wlanmdsp.mbn"
0x8badbdf7 "/readonly/vendor/firmware/wlanmdsp.mbn"
0x8badbe22 "msm/modem/test_pd" ... "testpd.mbn"
```

**modem 运行时地址映射已确定**：PD 表内指针 `0xc0adb8b8` 指向
`"msm/modem/wlan_pd"`，该字符串物理地址 `0x8badb8b8`
⇒ **虚拟地址 = 物理地址 + `0x35000000`**。

ELF Loader 错误串同区可见：`Eloader Failed to get memory- NO PD is spwan!`、
`ELF_LOADER CAN SPWAN User PD:%s`、
`RFS SERVER isn't ready or RFS Read ERROR, CANNOT spawn a PD: %s`。
既然本轮 FW 走到了 FW_READY，说明 **PD spawn 成功**，wlanmdsp 已加载。

### 26.4 ⭐ 决定性证据：FW 侧断言根因

`mpss.0004 @ phys 0x8c307938`（FW 日志环内，紧邻断言条目）：

```
EF:wlan_process:1:cmnos_thread.c:3900:
Asserted in copy_engine.c:AXI_ERROR_DETECTED:1910
```

含义：**FW 的 Copy Engine 在发起 AXI 事务时收到总线错误响应**，
在 `copy_engine.c:1910` 断言 `AXI_ERROR_DETECTED`，随后走 `plat_hw_reset`
（§24 已记录的完整动作序列）→ 整机 900e。

配套的 FW 诊断字符串（rodata，`vaddr = 0xb06f3000 + (fileoff-0x323000)`）：
```
0xb072d848 copy_engine.c:CE ERRVLD: 0x%x
0xb072d86c ... CE ERR0/1/3/4/5
0xb072d8bc copy_engine.c:CE BUS ERR ADDR LOW: 0x%x
0xb072d8d8 copy_engine.c:CE BUS ERR ADDR HIGH: 0x%x
```
FW 本来能打印出错的 AXI 地址，但这些日志走 DIAG/CE，**在 WLAN_MODE 之前
没有通道送出来**——所以只能在 FW 内存里找。

### 26.5 时序证据：崩溃发生在 CE ring 配置之前（EDL #34 复现）

crash_persist.log（44252B，全 579 行）尾部：

```
444.984180  qmi EVENT: FW_READY_IND received from FW
444.984226  X8PROBE: hif_power_up: before wlan_enable
444.984233  qmi mode 0 config 000000003a77fdf8
444.984647  QMITRACE type=2 msg_id=0x23 txn=12 len=14
444.984682  qmi config request completed      <-- 最后一行
```

`ath10k_snoc_hif_power_up()` 的顺序是：
`wlan_enable()` → `ce_alloc_rri()` → `init_pipes()` → `ce_enable_interrupts()`。
**`X8PROBE: after wlan_enable` 从未打印**，说明崩溃发生在 `wlan_enable()`
内部（MODE + CFG 完成后）。此时 **host 尚未写入任何 CE ring 基址**
⇒ FW 撞到的 AXI 错误与 host 提供的 ring 无关。

同时本轮 QMI 序列完整正常：`ind_register(fw_status=0x0)` → `MSA_INFO
(0x93300000, 1MB)` → `MSA_READY` → `CAP(0x24)` → `0x3b` → `BOARD_DATA(0x25)`
→ `CAL` → `FW_READY` → `MODE(0)` → `CFG` → 崩溃。

### 26.6 根因假设（H5）：S1 转换缺失 ⇒ FW 访问 MSA 物理地址触发 AXI 错误

对比 stock 与 mainline 的 WLAN IOMMU 模型：

| 项 | stock (icnss) | mainline (ath10k_snoc) |
|---|---|---|
| DTS iommus | `<&apps_smmu 0x0040 0x1>` | `<&apps_smmu 0x40 0x1>` |
| S1 转换 | **`qcom,smmu-s1-bypass`（关闭 S1，物理地址直通）** | 默认 S1 转换 |
| IOVA 窗口 | `0xa0000000 + 0x10000000`（256MB，reg `smmu_iova_base`） | 由 DMA API 动态分配 |
| IPA IOVA | `0xb0000000 + 0x10000` | 无 |
| MSA 传递 | `msa_pa`（物理）经 QMI `MSA_INFO` | 同（`0x93300000`） |
| FW IOMMU 挂载 | `use_tz=true`（TZ 预置），`qcom,smmu-s1-bypass` | `use_tz=true`（sdm670 DTS 无 `wifi-firmware` 子节点） |

**stock 的 `0xa0000000` IOVA base 与 FW 自身代码段物理基址 `0xb0000000`
同属连续的 256MB 窗口**，且 `smmu_iova_ipa = 0xb0000000` 恰好等于 FW text
物理地址。也就是说 stock 让 FW 的“虚拟地址 = 物理地址”。

mainline 没有 `smmu-s1-bypass`，WLAN SID 0x40 走 S1 转换。FW 用自己的
物理地址（`0x93300000` MSA，以及它在 `0xb0xxxxxx` 附近的内部工作区）
发 DMA，S1 表里若没有对应映射 ⇒ SMMU 返回 abort ⇒ **CE 侧观测到
`AXI_ERROR_DETECTED`** ⇒ 断言 ⇒ `plat_hw_reset`。

这也解释了 §24 的对照实验：`mode_override=4`（OFF）完全不触碰射频/MAC
初始化，FW 不发起这些 DMA，因此不崩溃、`uptime` 连续。

### 26.7 待验证点与实验设计

**E1（首选，改动最小）**：给 `&wifi` 加 `qcom,smmu-s1-bypass`。
但 mainline ath10k_snoc 不解析该属性（只有 stock icnss 解析），
所以真正等价的做法是让 WLAN 设备**不走 IOMMU**：
`/delete-property/ iommus;` + `qcom,smmu-s1-bypass;`（保留属性做语义记录），
使 `ar->dev` 无 IOMMU ⇒ DMA 地址 = 物理地址 = stock 行为。
风险：SID 0x40 若被 TZ/XBL 配成 FAULT 而非 BYPASS，会变成 SMMU 直接 abort。
可用零成本探针先确认：读 `SMR[32]/S2CR[32]`（`0x15000880`/`0x15000c80`）
判断当前 stream 映射类型（BYPASS=2 / TRANS=0 / FAULT=3）。

**E2**：扩充 MSA 到 ≥16MB 并同步 `qcom,wlan-msa-memory`。
FW 的 mission-mode 会分配 wlan log buffer 等；1MB 可能不足。
但 §26.4 的断言是 AXI 错误而非内存不足，优先级低于 E1。

**E3**：`mode_override=1`（FTM）。FW 字符串显示 FTM 不初始化 wlan log，
可判定崩溃是否 MISSION 专属，作为对照基线。

### 26.8 工具固化

- `dump_sliced.py` 新增 `!name` 前缀语法：跳过 region 校验，可读任意物理地址
  （读 SMMU/CE 寄存器需要）。
- 900e 软复位：`struct.pack("<II", 0x07, 0x8)` 写 EP_OUT，设备自动重启。
- dump 产物：`/tmp/opencode/md31/out34/mpss.0000..0007`（32MB）。


---

# §27 EDL #39：FW 完整镜像定位 + SMMU 模块缺失（根因新方向）

时间：2026-10-26 05:20–06:10

## 27.1 FW 物理布局已完全确定（决定性）

EDL #39 单会话 dump `0x8d000000 + 0x5e00000`（94MB，mpss 剩余部分），
配合 #34 的前 32MB，得到 mpss 全段 126MB。用 ELF 三段内容做精确匹配：

**映射关系：`phys = file_offset + 0x92880000`**

| ELF 段 | file off | vaddr | filesz | 物理地址 | 校验 |
|---|---|---|---|---|---|
| 2 (text) | `0x010000` | `0xb0000000` | `0x2d99d8` | `0x92890000` | **EXACT** |
| 3 (data) | `0x2f0000` | `0xb0300000` | `0x23610`（memsz `0x3f2b44`） | `0x92b70000` | **EXACT** |
| 5 (rodata) | `0x323000` | `0xb06f3000` | `0x588d8` | `0x92ba3000` | **EXACT** |

因此 modem-space vaddr → phys 的换算是：

- FW 内部（0xb0xxxxxx）：`phys = vaddr - 0x1d770000`
- 更一般地（modem 空间 0xc0xxxxxx）：`phys = vaddr - 0x35000000`

验证：`copy_engine.c:CE ERRVLD` 字符串 vaddr `0xb072d856`
→ phys `0x92bdd856`，在 dump 中精确命中；
断言文本 `EF:wlan_process:...AXI_ERROR_DETECTED:1910`
位于 FW data 段 `0x92dd8940`（vaddr 推算 `0xb0648940`）。

之前的结论「FW text 不在 dump 内」是错的：前 32MB 和 `0xb0000000`
确实没有，但它在 **mpss 的 `0x92890000`**（即 mpss 尾部区域）。

## 27.2 SMMU 模块缺失（本次最重要的发现）

设备运行时：

```
CONFIG_IOMMU_SUPPORT=y
CONFIG_ARM_SMMU=m          <-- 模块
CONFIG_ARM_SMMU_QCOM=m     <-- 模块
CONFIG_ARM_SMMU_DISABLE_BYPASS_BY_DEFAULT=y
CONFIG_QCOM_IOMMU=y
```

但设备 `/lib/modules/7.1.3-sdm670/` 下**只有 17 个 .ko**，全部是
WiFi/remoteproc/qrtr 相关，**没有任何 `arm_smmu.ko`**：

```
$ find /lib/modules/7.1.3-sdm670 -name '*.ko' | wc -l
17
$ ls /lib/modules/7.1.3-sdm670/kernel/drivers/iommu/
（不存在）
```

运行时证据：

- `/sys/bus/platform/drivers/` 下没有 `arm-smmu` / `arm-smmu-v2` 驱动
- `/sys/kernel/iommu_groups/` **为空**
- `/sys/bus/platform/devices/18800000.wifi/iommu` **不存在**
- dmesg：`ath10k_snoc 18800000.wifi: deferred probe timeout, ignoring dependency`
  （等待 SMMU 供应者超时后强行 probe）
- dmesg **完全没有 apps_smmu probe 日志**（没有 `MSM-SMMU-DBG` 行）

结论：`sdm670.dtsi` 里 `apps_smmu: iommu@15000000` 存在、`&wifi` 的
`iommus = <&apps_smmu 0x40 0x1>` 也存在，但**驱动从未 probe**，
所以该属性是空的。WiFi 设备实际处于「无 IOMMU」状态，`of_dma_configure`
给出直通 DMA（dma-direct），DMA 地址 = 物理地址。

关键推论：**"E1：去掉 iommus 让 WLAN 直通"这个方案在当前配置下已经
等价于现状**。也就是说，mainline 现在的行为其实和 stock 的
`smmu-s1-bypass` 一致——不存在「S1 转换缺失」这件事（H5 的前提被推翻）。

## 27.3 尝试加载 arm_smmu.ko 触发 900e

本地已有编译产物 `work/ksrc/drivers/iommu/arm/arm-smmu/arm_smmu.ko`
（995016 B，vermagic 匹配 `7.1.3-sdm670`，无 depends）。
scp 到设备 `/lib/modules/.../kernel/drivers/iommu/` 后 `modprobe arm_smmu`
（或用 `insmod`）**立即整机崩溃 → 900e**。

重启后检查：该文件变成 **0 字节**（`-rw-r--r-- 1 root root 0 Jan 1 1970`）。
说明 `/lib/modules` 所在分区在这次实验前是**只读/overlay 未持久化**，
或者 cp 经由 tmpfs 落在被重建的层上。这点需要下次实验前确认挂载方式。

崩溃原因待查（下次可在 `insmod` 前开 crashcatch 抓 dmesg）。注意：
`CONFIG_ARM_SMMU_DISABLE_BYPASS_BY_DEFAULT=y` 会让 SMMU 把所有未显式
配置的 stream 置为 FAULT 而非 BYPASS，若 XBL 留下的 SMR/S2CR 表被驱动
清扫，则所有 WiFi DMA 立刻 abort ——这与「一 insmod 就崩」完全吻合。
这与 `arm-smmu-qcom.c:508-520`「保留 bootloader 的有效 SMR 并置 BYPASS」
的代码路径直接相关，需要看 impl 是否匹配到 `qcom,sdm670-smmu-500`。

## 27.4 修正后的根因排序

| # | 假设 | 状态 | 依据 |
|---|---|---|---|
| 1 | `arm_smmu.ko` 缺失 ⇒ WiFi 无 IOMMU | **已确认** | 17 个 ko、无 iommu group、deferred probe 超时 |
| 2 | 加上 SMMU 后 FAULT 语义导致 CE AXI 错误 | **高可能** | `DISABLE_BYPASS_BY_DEFAULT=y`；insmod 即崩 |
| 3 | MSA 1MB 太小（mission mode 需更多） | 待验证 | 断言是 AXI 而非 OOM，优先级降 |
| 4 | X8 私有 quirk 偏离上游 | 待验证 | Pixel 3 纯净配置也需对照 |
| 5 | ~~S1 转换缺失~~ | **已证伪** | 无 IOMMU 时本就是直通，与 stock 等价 |

**新的首选实验（E4）**：把 `arm_smmu` 编译进内核（`=y`）而不是模块，
或者确保 `arm_smmu.ko` 真正持久化后被自动加载。理由：
`CONFIG_ARM_SMMU=m` + 未安装模块 = 一个「有 IOMMU 硬件但驱动完全不工作」
的半残状态，既不是 stock 的 s1-bypass，也不是正常转换模式。
这很可能就是 CE 收到 AXI 错误的直接原因：FW 按 IOMMU IOVA 语义发起
DMA，而实际路径是 dma-direct 直通（或者反过来），两侧地址空间定义不一致。

## 27.5 归档产物

- `/tmp/opencode/md31/out39/mpss2.0000..0023`：mpss `0x8d000000..0x92e00000`
  共 94MB（分片 4MB），`rst.0000` 24B
- `/tmp/opencode/md31/out34/`：mpss `0x8b000000..0x8d000000` 32MB
- 合起来覆盖 mpss 全段 `0x8b000000..0x92e00000` 共 126MB
- FW 镜像定位表见 §27.1

## 27.6 恢复手段补充（重要）

设备在 Sahara 挂死（USB 无响应、`resettry.py` 超时）时，
**USB 端口 disable/enable 可在主机侧强制重新枚举**：

```
echo 1 > /sys/bus/usb/devices/usb2/2-0:1.0/usb2-port2/disable
sleep 4
echo 0 > /sys/bus/usb/devices/usb2/2-0:1.0/usb2-port2/disable
```

之后设备回到 `05c6:900e`（Device 号会变），再执行 Sahara RESET_REQ
（`struct.pack("<II", 0x07, 0x8)` 写 EP_OUT）即可软复位，约 8 秒后 SSH 恢复。
这套流程**完全不需要物理操作**，是本次卡死后的唯一软件恢复路径。

## §28. 内置 SMMU 内核启动失败定案 + EDL 入口禁令（2026-10-26 早）

### 28.1 本轮做了什么

1. 从系统内直接写 boot 分区成功（无需 fastboot）：
   `dd if=/tmp/bn.img of=/dev/mmcblk0p12 bs=1M conv=fsync`，
   写入前完整备份 64MB 分区到 `/tmp/opencode/boot.backup.0646.img`
   （md5 `1b7e0740bd395567b0d9b3feb3e5c897`，sh 与 dd 回读一致）。
   `/dev/disk/by-partlabel/boot -> mmcblk0p12`（65536 块 = 32MB 可用）。
2. 首次刷入 `artifacts/boot.ml-smmubuilt.img`（sha256 `a3954743…`）→ 重启后
   **直接停在 fastboot（`18d1:d00d`），SSH/NCM 从不出现**。
3. 尝试 `fastboot oem edl` 进入 EDL 抓 ramoops → **设备从 USB 完全消失**
   （主机 dmesg 只有 disconnect，再无任何枚举；无 900e、无 18d1）。
   **教训：`fastboot oem edl` 在本机（SDM710 + 该 bootloader）上会导致
   不可远程恢复的硬挂起，绝不能再用。**

### 28.2 根因：这是 2026-10-21 已经踩过的同一个坑

`research/DISPLAY_BRICK_RECOVERY_2026-10-21.md` 已完整记录并定位过：

| # | 根因 | 本次是否重犯 |
|---|---|---|
| 1 | cmdline 必须写 **`arm_smmu.disable_bypass=0`（下划线）**。KBUILD_MODNAME=`arm_smmu`，连字符版本被内核忽略 → `disable_bypass` 保持默认 1 → 所有未匹配 SID = FAULT | **是**，本次 `boot.ml-smmubuilt.img` 根本没带这个参数 |
| 2 | `sdhc_1: mmc@7c4000` 在 sdm670.dtsi **没有 `iommus`**（上游也没有）→ eMMC 流不匹配 → FAULT → initramfs 读 rootfs 失败 → 死机 | **是**，DTS 未加 |

### 28.3 已构建的修正镜像

`artifacts/boot.ml-smmu-bypass.img`，14753792 B，
sha256 `4c146cb550560529af3a101803291bcfb24ac2a8a31528fbab1b169356d6c331`

- cmdline（154B，与 10-21 能启动镜像一致的前缀 + 新参数）：
  `console=tty0 clk_ignore_unused pd_ignore_unused panic=0 msm_rtb.filter=0x237 lpm_levels.sleep_disabled=1 swiotlb=1 cpuidle.off=1 arm_smmu.disable_bypass=0`
- 内核 = ARM_SMMU=y + ARM_SMMU_QCOM=y 的 Image（28514312 B）gzip 后打包
- `arm_smmu.disable_bypass=0` 使未匹配流回落到 BYPASS，与 stock 的
  `qcom,smmu-s1-bypass` 语义**等价**——这是关键：我们不需要 SMMU 做地址
  转换，只需要它 probe 成功以便后续可以按 SID 精确控制。

### 28.4 新发现：fw_init 的两条互斥路径（ath10k/snoc.c:2125-2185）

```c
node = of_get_child_by_name(host_dev->of_node, "wifi-firmware");
if (!node) { ar_snoc->use_tz = true; return 0; }   // sdm670/sdm845 路径
...
iommu_paging_domain_alloc(); iommu_attach_device();
ar_snoc->fw.fw_start_addr = ar->msa.paddr;
iommu_map(dom, ar->msa.paddr, ar->msa.paddr, msa.mem_size, ...);  // identity map
```

- **sdm670.dtsi 的 `wifi@18800000` 没有 `wifi-firmware` 子节点** →
  mainline 走 `use_tz = true`，即“信任 TZ 已经把 SID 0x40 配成 bypass”。
- 这正是为什么 stock 只需 `qcom,smmu-s1-bypass`：TZ/icnss 已经把 SID 置 bypass，
  HLOS 不再碰 SMMU。**mainline 的 `use_tz` 假设 TZ 做了同样的事**——
  但只有在 `arm_smmu` 驱动存在并复位过 SMMU 后 TZ 的配置才可能失效/被覆盖。
- 也就是说：**没有 SMMU 驱动时，SID 0x40 的 bypass 来自 bootloader/TZ，
  WiFi 本应直通物理地址**。这与 §27 的“无 SMMU 仍 AXI 错误”矛盾 ——
  说明 AXI 错误另有来源，SMMU 不是唯一嫌疑（见 §28.5）。

### 28.5 对既有结论的修正

§27 把“arm_smmu 模块缺失”列为根因首位。本轮证据要求**下调其权重**：

- 无 SMMU 驱动时 WiFi DMA 是物理直通，与 stock（s1-bypass）等价，
  但 FW 仍在 `WLAN_MODE=MISSION` 后 AXI 错误 → **至少存在第二个独立原因**。
- 上 SMMU 的价值变为：**获得可观测性**（SMMU fault 日志会指出是哪个 SID/
  哪个地址出错），而不是指望它直接修好 WiFi。
- 因此下一步实验目标从“修好 WiFi”调整为“**拿到 SMMU global fault 的
  GFSYNR1 stream ID / GFSR 位**”，用它反推 FW 在崩溃瞬间访问了什么。

### 28.6 当前设备状态（需物理操作）

- `fastboot oem edl` 后设备**完全无 USB 枚举**（主机 dmesg 末尾仅 disconnect）。
- 已尝试且**无效**的软件恢复：`usb2-portN/disable` 1→0（6 个口全试）、
  `ehci-pci 0000:02:03.0` unbind/bind、`xhci_hcd` unbind/bind。
  → 该状态是 SoC 级挂起，**必须长按电源 15–20 s**。
- 设备端口实际挂在 **ehci-pci 0000:02:03.0**（不是 xhci），此前 §27.6
  的端口路径仍正确（`usb2/2-0:1.0/usb2-portN/disable`）。
- 看门狗 `/tmp/opencode/w2.sh`（日志 `/tmp/opencode/wdog.log`）已在主机后台运行，
  逻辑：见 `18d1:d00d` → 自动刷回 `boot.backup.0646.img` 并重启；
  见 `05c6:900e` → 自动发 Sahara RESET_REQ；见 `18d1:d001` → 等 SSH。
  **用户只需长按电源让设备重新枚举，其余全自动。**

### 28.7 新工具：裸 fastboot 协议刷写器（重要）

`fastboot` CLI 在本机对该设备**会卡死在初始化**（`fastboot devices` 正常，
但任何 `flash` 都无输出、超时 rc=124）。可用的替代是直接走 USB 协议：

`/tmp/opencode/fbflash.py <partition> <img>`（python-usb 实现）

- `getvar:product` → `OKAYSDM710`；`download:%08x` → `DATA…` →
  分块写 EP_OUT(0x01) → 读 `OKAY` → `flash:<part>` → 读 `OKAY` → `reboot`
- 已实测刷入 64MB boot 备份并成功启动，**这是当前唯一可靠的刷机通道**。
- 注意：`getvar:version` 返回 `FAILGetVar Variable Not found`（正常，
  该 bootloader 未实现），不要据此判定设备异常。

### 28.8 下一步（设备恢复后）

1. 确认看门狗已刷回已知可用 boot；SSH 回来后 `uname -r` 应为
   `7.1.3-sdm670`（旧 Image，无内置 SMMU）。
2. `depmod -a`（initrd-smmufix 会删 modules.*）。
3. 再刷 `boot.ml-smmu-bypass.img` 前，**先在 DTS 里给 `sdhc_1` 补
   `iommus = <&apps_smmu 0x140 0xf>;`**（与上游 sdm670.dtsi:806 一致），
   否则即使 bypass 参数生效，eMMC 在 bypass 下虽可读，但一旦有任何
   SID 被 driver 主动 attach 就可能不一致。
4. 启动后第一件事：`dmesg | grep -iE "arm-smmu|GFSR|GFSYNR|Blocked unknown"`
   —— 若出现 `Blocked unknown Stream ID 0x40`，则 TZ 没配 bypass，
   需要给 wifi-firmware 子节点 + identity map（sc7180-trogdor 模式）。
5. WiFi 复测若仍 `AXI_ERROR_DETECTED`，则 SMMU 线索关闭，
   回到“MSA/FW 侧”继续（§27 的 FW 镜像已就位，可做静态分析）。

## §29. FW 字符串引用规则修正（推翻 §27.4）+ 崩溃现场完整重建

### 29.1 §27.4 的映射公式是错的（重要修正）

§27.4 曾断言“FW 日志 fmt token 编码为 `FW vaddr + 0x10000000`”。
**本轮证伪**：用该公式在 `wlanmdsp.mbn` 里搜 `0xc072d856` 等 token 全部 0 命中。

**正确规则**（本轮验证 159/160 个 platform_helium 字符串全部命中）：

```
引用值 = 目标字符串所在段的 vaddr + (字符串 file_off - 该段 file_off)
```

三段基址：

| 段 | vaddr | file_off | filesz |
|---|---|---|---|
| text | `0xb0000000` | `0x010000` | `0x2d99d8` |
| data | `0xb0300000` | `0x2f0000` | `0x23610` |
| rodata | `0xb06f3000` | `0x323000` | `0x588d8` |

例：`platform_helium.c:MSA region %d...` 在 file `0x35eea0` → 属于 rodata
→ vaddr = `0xb06f3000 + (0x35eea0 - 0x323000)` = `0xb072eea0`，
在 file `0x2b1eb8`（text 段，vaddr `0xb02a1eb8`）找到唯一引用。✅

**结论：CE 诊断字符串（`CE ERRVLD` / `CE ERR0..5` / `CE BUS ERR ADDR LOW/HIGH`）
的引用确实只存在于 FW 自身的字符串引用表中（`0x92b30f18..0x92b30f6c`，
位于 data 段），126MB 内存 dump 中没有任何一处外部引用**
→ **§27.5 “FW 从未打印 CE 错误寄存器”的结论成立**（用正确公式复核后不变）。

### 29.2 崩溃现场完整重建（新，决定性）

在 `0x92422800`（FW BSS，phys `0x92b92800`）找到 FW 的**断言/日志上下文块**。
关键字段（地址 = 物理地址，直接来自 EDL #39 dump）：

```
0x92422950: b0327e40   "Invalid %d version..."（WAL 侧字符串）
0x92422968: a0d79288   <- 非 FW 映像（外部指针）
0x9242296c: b0670d80   <- rodata 之外
0x9242297c: b02a0e60   "AXI_ERROR_DETECTED"        <= 断言字符串
0x92422980: 00000000
0x92422984: b0398440   <- BSS，全 0
0x92422988: b036d500   <- BSS，全 0
0x9242298c: 0000000b   = 11 (长度)
0x92422990: facedead   <- 日志环记录标记 #1
0x924229a4: b023899c   <- 返回地址（text 0x24899c）
0x924229a8: b023899c
0x924229b0: eb800000
0x924229c0: facedead   <- 日志环记录标记 #2
0x924229c4: b0255f34   <- 返回地址（text 0x265f34）
0x924229cc: b0257ac4   <- 返回地址（text 0x267ac4）
0x924229d0: b0257dd0   <- 返回地址（text 0x267dd0）
0x924229e4: b06bd0b8
0x924229e8: b025a9a0   <- 返回地址（text 0x26a9a0）
0x924229ec: b025aa20   <- 返回地址（text 0x26aa20）
0x924229f0: b0398380   <- BSS 全 0
0x924229f4: b03984c0   <- BSS 全 0
0x924229f8: b032ce80   -> 'y_timestamp:%0x%0x'（WAL 串，BSS 副本）
0x924229fc: b032cb80   -> 'send_nullfunc: vdevid=%d...'（WAL 串，BSS 副本）
```

再加上先前在 `0x92478940`/`0x92478958` 找到的第二处：

```
0x92478958: b02a0e60 (AXI_ERROR_DETECTED)
0x92478960: 00000776 (1910)        <= 断言行号，与 copy_engine.c:1910 完全一致
0x92478964: b0378988              <= 崩溃时的 sp/上下文
0x92478968: 83c4e24c              <= 非 FW（Hexagon 指令字节）
```

**这两处是同一事件的两份副本（日志 + BSS 上下文），互相印证：
FW 确实在 `copy_engine.c:1910` 因 `AXI_ERROR_DETECTED` 断言死亡。**
§27 的“断言在 `copy_engine.c:AXI_ERROR_DETECTED:1910`”由此从“文本推断”
升级为“内存现场实测”。

### 29.3 崩溃调用栈（新）

`0x924229a4..0x924229ec` 的 6 个返回地址全部落在 FW text 段，且都是函数入口
（`call 0xb027dcbc` / `call 0xb027dc88` 之后的 `allocframe` 位置），
构成如下调用链（由内向外）：

```
b023899c  (text 0x24899c)  <- 最内层，copy_engine 相关
b0255f34  (text 0x265f34)
b0257ac4  (text 0x267ac4)
b0257dd0  (text 0x267dd0)
b025a9a0  (text 0x26a9a0)
b025aa20  (text 0x26aa20)
```

**这些地址都是 `plat_hw_reset` 之前的 HAL 路径**，不是 WLFW/QMI 处理函数。
→ 说明 AXI 错误是在 HAL 初始化（CE/XDMA 等）路径中检测到的，
与 `WLAN_MODE` 之后 `plat_hw_reset` 的时序完全吻合。

### 29.4 由此确定的根因层级

```
[确认] WLAN_MODE(MISSION) 到达 FW
   ↓
[确认] FW 走 HAL 初始化路径（abort 上下文在 b025xxxx，非 QMI 处理）
   ↓
[确认] copy_engine.c:1910 AXI_ERROR_DETECTED 断言
   ↓
[确认] plat_hw_reset → 900e
   ↓
[未知] 究竟哪个 AXI 事务失败（CE 未打印寄存器的原因：走的是 assert 不是 diag 路径）
```

**下一步唯一能推进的方向**：让 FW 打印 CE 寄存器。
`copy_engine.c` 里 CE 诊断代码存在（字符串引用表在 `0x92b30f18..`），
但正常路径不调用。这需要修改 FW（不可行）或
**在 host 侧读 CE 寄存器**（`0x18824000`，但 Sahara 读取会挂死，§27 已证）。

→ 因此 host 侧读 CE 的路走不通，**必须转向 SMMU 提供的可观测性（§28）**。

## §30. 内核里已存在 X8 专用 SMMU 补丁（决定性，修正 §28 方案）

### 30.1 发现

`work/ksrc/drivers/iommu/arm/arm-smmu/arm-smmu.c` **不是上游代码**，
已经带有此前会话加的 MSM X8 专用修改（注释原文 "MSM X8 bring-up"）：

| 位置 | 内容 |
|---|---|
| `arm-smmu.c:69-72` | `skip_reset` 模块参数（0600） |
| `arm-smmu.c:1686-1689` | `bypass_sids` 模块参数（逗号分隔 SID 列表） |
| `arm-smmu.c:1691-1710` | `arm_smmu_sid_selected()`：按 `(val & ~mask) == sid` 匹配 |
| `arm-smmu.c:1712-1746` | `arm_smmu_bypass_boot_streams()`：**遍历所有 boot SMR，打印 SID/mask/SMR/S2CR/type/cb**，只把 `bypass_sids` 列出的 SID 改成 BYPASS |
| `arm-smmu.c:1748+` | `arm_smmu_device_reset()` 加了 `MSM-SMMU-DBG: reset begin` |
| `arm-smmu.c:2340-2362` | probe 里：`if (skip_reset)` → 不调 RMR、不 reset，打印 `sCR0`（untouched），只调 `arm_smmu_bypass_boot_streams()` |
| `arm-smmu.c:2363-2373` | 无 `smr_test` 时把 `smr_mask_mask = streamid_mask`，避免非零 mask 的 master probe 失败 |

### 30.2 为什么这才是正确方案（vs §28 的 disable_bypass=0）

| 方案 | 语义 | 风险 |
|---|---|---|
| §28 `arm_smmu.disable_bypass=0` | **仍然执行** `arm_smmu_device_reset()`：清 sCR0.CLIENTPD、重写全部 SMR/S2CR、复位所有 CB | 会打断 bootloader 正在使用的显示/GPU/USB/CB 配置；历史上（10-21）正是这样把 eMMC 打死 |
| §30 `arm_smmu.skip_reset=1` + `bypass_sids=0x40` | **完全不碰** SMMU 硬件，只读一遍 boot SMR 打日志，然后把 SID 0x40 的 S2CR 改成 BYPASS | 最小侵入；保留 bootloader 全部状态 |

**关键差异**：`skip_reset` 路径跳过 `arm_smmu_rmr_install_bypass_smr()`
（该函数会把 sCR0.CLIENTPD 置 1，即关掉 SMMU 客户端端口）——
所以显示/USB/eMMC 的现有翻译完全不受影响。

### 30.3 为什么历史上 insmod 失败、这次可能成功

| | 历史（§12.3 等） | 本次 |
|---|---|---|
| 形态 | `insmod arm_smmu.ko`（模块） | **内建 =y** |
| 时机 | 系统跑起来后，显示/USB/eMMC/GPU 都在活跃 | 启动早期 probe |
| 参数 | 需手动传 `skip_reset=1 bypass_sids=0x40`（模块参数） | cmdline 传给内建参数 |
| 结果 | 900e | 待测 |

模块版即使传了参数，**加载时机的 SMMU 状态与 bootloader 交接时不同**，
且模块加载会触发 `iommu_device_register` 后的 late attach 流程。
内建 + skip_reset 是唯一能保证“和 bootloader 状态完全一致”的形态。

### 30.4 新镜像

`artifacts/boot.ml-smmu-skipreset.img`，14753792 B，
sha256 前缀 `5319c7028921fd8fc50eacb16b50d91d`

```
cmdline = console=tty0 clk_ignore_unused pd_ignore_unused panic=0 \
          msm_rtb.filter=0x237 lpm_levels.sleep_disabled=1 swiotlb=1 \
          cpuidle.off=1 arm_smmu.skip_reset=1 arm_smmu.bypass_sids=0x40
```

（176 B；与已知可启动的 `boot.backup.0646.img` 前缀逐字相同，
只追加两个 arm_smmu 参数。`earlycon` 检查失败是脚本对另一套 cmdline 的
硬编码断言，可忽略——能启动的备份镜像同样没有该 token。）

### 30.5 启动后要立刻抓的日志（这是本次实验的全部价值）

```sh
dmesg | grep -E "MSM-SMMU-DBG|arm-smmu|GFSR|GFSYNR|Blocked unknown"
```

期望看到（`arm_smmu_bypass_boot_streams()` 逐条打印）：

```
MSM-SMMU-DBG: reset SKIPPED, bootloader state kept
MSM-SMMU-DBG: sCR0 0x...... (untouched)
MSM-SMMU-DBG: boot stream[N] SID=0x40 mask=0x1 SMR=........ S2CR=........ type=T cb=C
MSM-SMMU-DBG: boot streams bypassed (changed=N)
MSM-SMMU-DBG: probe complete
```

**这张表就是 §29 缺失的可观测性**：
- 若 `SID=0x40` 存在且 `type` 原本不是 BYPASS（1）→ 证实 TZ 没配 bypass，
  WiFi DMA 之前一直在走某个 CB 的页表 → 这就是 AXI 错误的直接原因；
- 若 `SID=0x40` 存在且本来就是 BYPASS → SMMU 线索关闭，回到 FW 侧；
- 若**根本没有 SID=0x40** → bootloader 压根没给 WiFi 建 stream，
  `disable_bypass=1` 时必然 FAULT；而 skip_reset 下不匹配的流走默认
  s2cr_init_val（此处 `disable_bypass` 默认 1 → FAULT），
  **这时必须再加 `arm_smmu.disable_bypass=0` 作为兜底**。

### 30.6 设备状态

- 设备自 `fastboot oem edl` 后完全无 USB 枚举，**需物理长按电源 15–20 s**。
- 主机看门狗 `/tmp/opencode/w4.sh`（日志 `/tmp/opencode/wdog.log`）已运行：
  首次见 `18d1:d00d` → 自动刷 `boot.ml-smmu-skipreset.img` 并重启；
  之后再失败 → 自动刷回 `boot.backup.0646.img`。
- 裸协议刷写器 `/tmp/opencode/fbflash.py`（fastboot CLI 在本机对该设备会卡死）。

## §31. 黑匣子打通 + SMMU boot stream 全表实测（决定性）

### 31.1 两个真正的 bug（此前所有新内核构建都无法启动的原因）

| # | bug | 证据 | 修复 |
|---|---|---|---|
| A | `CONFIG_RAMCON` **从未编译进去** | `.config` 里是 `# CONFIG_RAMCON is not set`；`ramcon.o` 不存在 | 改为 `CONFIG_RAMCON=y` |
| B | boot.img 的 kernel section 多塞了 **64KB 零填充** | 可启动的 `boot.ml-smmufix2.img`：gzip 结束偏移 = 第一个 `d00dfeed` 偏移（pad=0）；所有失败构建 pad=65536 | `scripts/build-boot-fast.sh` 去掉 pad，自检改为断言 dtb 紧跟 gzip 结尾 |

LK 的 headerless DTB 扫描只接受**紧贴 gzip 流末尾**的 `d00dfeed`。
加了 pad 就扫不到 DTB → LK 回退到 fastboot。这解释了三月份以来（§28）
所有 `boot.ml-smmu-*.img` 的“启动失败”——它们其实**根本没被内核加载过**。

对照验证：用同一份已知可启动的 `SMMU=m` config，只打开 RAMCON 并去掉 pad，
`boot.ramcon-m2.img` 正常启动，`ramcon` 环出现 `DBGC` 头 + 完整日志。

### 31.2 黑匣子工作机制

- `earlycon=ramcon,0x17df00000,64K console=ramcon0`
- 环形缓冲落在 ramoops 8MB carveout 的尾部（`0x17da00000 + 0x400000`）
- 布局 = 4.9 vendor pstore v1：`sig="DBGC"(0x43474244) + u32 start + u32 size + payload`
- 头合法时**不清零**，连续崩溃启动会追加，用 `== RAMCON v1 boot==` 分隔
- 从 900e 读回：Sahara memory-debug → `read_memory(0x17df00000, 0x10000)`
  （该地址落在 `DDRCS1_0 @0x100000000 len 0x80000000` 内，安全）
- 工具：`/tmp/opencode/md31/grab_ramcon.py`

### 31.3 skip_reset 内核的完整死因（首次实测，非推断）

日志（`/tmp/opencode/md31/out_ramcon/ramcon.txt`）：

```
[0.493] arm-smmu 15000000.iommu: SMMUv2, 72 groups, 48 cbs
[0.494] MSM-SMMU-DBG: bypass_quirk=1 bypass_cbndx=47
[0.495] MSM-SMMU-DBG: reset SKIPPED, bootloader state kept
[0.495] MSM-SMMU-DBG: sCR0 0x200406 (untouched)
[0.495] MSM-SMMU-DBG: boot stream[0] SID=0x140 mask=0xf SMR=800f0140 S2CR=00000000 type=0 cb=0
[0.496] MSM-SMMU-DBG: boot stream[1] SID=0xa0  mask=0xf SMR=800f00a0 S2CR=00000000 type=0 cb=0
[0.496] MSM-SMMU-DBG: boot stream[2] SID=0xc0  mask=0xf SMR=800f00c0 S2CR=00000000 type=0 cb=0
[0.496] MSM-SMMU-DBG: boot stream[3] SID=0x100 mask=0xf SMR=800f0100 S2CR=00000001 type=0 cb=1
[0.496] MSM-SMMU-DBG: boot stream[4] SID=0x740 mask=0x0 SMR=80000740 S2CR=00000002 type=0 cb=2
[0.496] MSM-SMMU-DBG: boot stream[5] SID=0x880 mask=0x8 SMR=80080880 S2CR=00000003 type=0 cb=3
[0.497] MSM-SMMU-DBG: boot stream[6] SID=0xc80 mask=0x8 SMR=80080c80 S2CR=00000003 type=0 cb=3
[0.497] MSM-SMMU-DBG: boot streams bypassed (changed=0)
[0.982] arm-smmu 15000000.iommu: Unhandled context fault: fsr=0x402,
        iova=0x101e15200, fsynr=0x300000, cbfrsynra=0x140, cb=0
[0.986] FSR    = 00000402 [Format=2 TF], SID=0x140
[0.986] FSYNR0 = 00300000 [S1CBNDX=48 PLVL=0]
```

### 31.4 四条硬结论

1. **bootloader 只建立了 7 个 stream，没有 SID 0x40。**
   `bypass_sids=0x40` 匹配不到任何东西（`changed=0`）——
   之前 §30 假设“SID 0x40 存在于 boot SMR 里”是错的。
   ⇒ 对 WCN3990 而言，在 skip_reset 下它的流走**默认 s2cr_init_val**，
   而 `CONFIG_ARM_SMMU_DISABLE_BYPASS_BY_DEFAULT=y` 使默认值为 **FAULT**
   （`disable_bypass=1`）。这就是 WiFi DMA 会被打停的直接机制。

2. **杀死系统的不是 WiFi，是 eMMC。**
   `SID=0x140`（`sdhc_1`）在 boot SMR 里是 `type=0 = TRANSLATE`、`cb=0`，
   而宿主内核用这套页表访问 `iova=0x101e15200` 时 fault。
   这正是 `research/DISPLAY_BRICK_RECOVERY_2026-10-21.md` 记录的同一个坑：
   `sdhc_1` 在 `sdm670.dtsi` 里**没有 `iommus`**，所以 arm-smmu 不会为它
   建任何映射，bootloader 留下的 cb=0 页表也不覆盖内核的 DMA 缓冲。

3. **`changed=0` 同时证明补丁逻辑正确但参数不对**：
   `arm_smmu_bypass_boot_streams()` 依赖 `qcom_smmu_cfg_probe()` 从硬件回读的
   `smmu->smrs[]`（上游 arm-smmu 从不回读，这是 qcom 私有路径），
   所以表是真表。要把 eMMC 变 BYPASS，必须写 `bypass_sids=0x140`。

4. **`bypass_quirk=1` / `bypass_cbndx=47`**：本机固件会忽略写 FAULT 的 S2CR，
   把 BYPASS 写成 FAULT，所以 qcom 驱动预留最后一个 CB（47）来模拟 bypass。
   这意味着“把 SID 改成 BYPASS”在本硬件上是**可行且安全**的操作（驱动本来就干这个）。

### 31.5 新镜像与下一步

`artifacts/boot.smmu-fix140.img`（14688256 B，sha256 `0907b037c2b2...`）

```
cmdline = <工作 cmdline> arm_smmu.skip_reset=1
          arm_smmu.bypass_sids=0x40,0x140
          earlycon=ramcon,0x17df00000,64K console=ramcon0
```

`0x140` = eMMC（必须，否则 0.98s 死机）
`0x40`  = WiFi（保留；若 bootloader 真没建这条流，则需另加 `disable_bypass=0` 兜底）

预期启动后：
- eMMC 变 BYPASS → 系统应当能起来
- `boot streams bypassed (changed=1)`（或 2，若 0x40 存在）
- WiFi 的 SID 0x40 若不存在 → 其协议走默认值；此时若 WiFi 仍 AXI 错误，
  说明在 skip_reset 下**必须**加 `arm_smmu.disable_bypass=0`（默认 BYPASS）

### 31.6 设备状态

boot 分区当前 = `boot.skipreset-blackbox.img`（`bypass_sids=0x40`，必然 0.98s 死机），
设备在 **900e 崩溃循环**中。Sahara memory-debug 模式**只能读不能写**，
且本机没有 Firehose loader（`/tmp/opencode/edl/Loaders/` 为空、项目内无 `prog_*.mbn`），
所以无法从 EDL 修复 boot 分区。

**需要物理操作**：按住 **音量下 + 电源** 进入 fastboot/900e 之外的 LK 菜单，
或长按电源 15–20s 后立刻按住音量下。看门狗 v5 已在跑
（`/tmp/opencode/w5.sh`，日志 `/tmp/opencode/wdog5.log`），
一见 `18d1:d00d` 就自动刷 `boot.smmu-fix140.img` 并重启。

## §32. skip_reset 生效了：内核跑到 /init（但 eMMC 换成 ADMA 失败）

### 32.1 实测日志（`/tmp/opencode/md31/out_ramcon2/ramcon.txt`）

```
[0.495] sCR0 0x280406 (untouched)
[0.496] boot stream[0] SID=0x140 mask=0xf S2CR=00000000 type=0 cb=0
[0.497] boot streams bypassed (changed=1)          <-- 0x140 被改
[0.982] （上一版此处是 Unhandled context fault → SoC 死）
[1.004] Run /init as init process                  <-- 跑到用户态了
[1.011] mmc0: ADMA error: 0x02000000
[1.048] ADMA Err: 0x00000001 | ADMA Ptr: 0x0000000101c82224
```

**结论：`bypass_sids=0x140` 确实消除了 0.98s 的 SMMU context fault，
内核首次越过 SMMU 初始化，跑到 `/init`。**

### 32.2 为什么 eMMC 仍然失败（关键机制）

`bypass_quirk=1`（本机固件会忽略 FAULT 写、把 BYPASS 写成 FAULT）让
`qcom_smmu_write_s2cr()` 在写 BYPASS 时**改写成 `TRANS + cb=bypass_cbndx(47)`**：

```c
/* arm-smmu-qcom.c:548 */
if (qsmmu->bypass_quirk) {
        if (type == S2CR_TYPE_BYPASS) {
                type = S2CR_TYPE_TRANS;
                cbndx = qsmmu->bypass_cbndx;   /* 47 */
        }
```

cb47 是驱动**预留但从未建页表**的 context bank（`arm_smmu_cb_write(SCTLR,0)`）。
所以 SID 0x140 名义上“bypass”，实际仍走 S1 翻译，而去映射的
`0x101c82224`（>4GB，41 位）在该 CB 里没有映射 → ADMA error。

即：**skip_reset 无法让 eMMC 真正绕过 SMMU。**

### 32.3 真正的根因：这棵树的 `sdhc_1` 缺 iommus

| 来源 | `mmc@7c4000` 的 iommus |
|---|---|
| 上游 sdm670.dtsi | `iommus = <&apps_smmu 0x140 0xf>` |
| stock DT（`work/m27-fixed.dts:852`） | `iommus = <0x32 0x140 0x0f>` |
| **本树 sdm670.dtsi:795** | **没有** ← bug |

bootloader 给 SID 0x140 建了 `TRANSLATE → cb=0`（它的 eMMC 页表），
内核没声明 iommus 就不会接管这条流，SMMU 驱动也就不会为 sdhci 建
IOMMU 域 → sdhci 以 64-bit DMA 直接给出 `0x101c82224`，
却仍被 boot SMR 拦进 cb=0 → FAULT/ADMA error。

### 32.4 修复

`work/ksrc/arch/arm64/boot/dts/qcom/sdm670.dtsi` 的 `sdhc_1` 增加：

```dts
iommus = <&apps_smmu 0x140 0xf>;
```

配合**放弃 skip_reset、走完整 reset + `arm_smmu.disable_bypass=0`**：
- 内核 reset 后重建全部 SMR/S2CR；
- `sdhc_1` 有 iommus → 内核为它建 IOMMU 域并做正确映射（不再用 boot cb=0）；
- 未被驱动认领的流（显示/USB 等）默认 BYPASS（`disable_bypass=0`），不会打死。

### 32.5 新镜像

`artifacts/boot.smmu-reset-iommus.img`（sha256 `2f94c4cbf67d...`）

```
cmdline = <工作 cmdline> arm_smmu.disable_bypass=0
          earlycon=ramcon,0x17df00000,64K console=ramcon0
```

DTB 已校验含 `iommus = <0x2e 0x140 0x0f>`（phandle 0x2e = apps_smmu）。

**注意**：这条路线会执行 `arm_smmu_device_reset()`，历史上（10-21）
曾因此打断显示/USB。但现在 `sdhc_1` 有 iommus 了，eMMC 这条最致命的
不会再 fault；显示/USB 若受影响的症状会是“黑屏但系统活着”（SSH 可连），
与“0.98s SoC 死”有本质区别，可据此判定。

### 32.6 设备状态

仍在 900e 崩溃循环。需要物理按键进 fastboot。看门狗 `/tmp/opencode/w6.sh`
监视 `18d1:d00d`，出现即刷 `boot.smmu-reset-iommus.img`。

## §33. 突破：eMMC 修复，系统完整启动到用户态，WiFi 进 IOMMU group 8

### 33.1 实测结果（`/tmp/opencode/md31/out_ramcon3/ramcon.txt`）

```
[0.495938] arm-smmu 15000000.iommu: MSM-SMMU-DBG: reset begin
[0.496089] arm-smmu 15000000.iommu: MSM-SMMU-DBG: quiesced sCR0=00200407
[0.499139] arm-smmu 15000000.iommu: MSM-SMMU-DBG: reset done sCR0=00201836
[0.500161] platform 7c4000.mmc: Adding to iommu group 0
[0.504870] platform 18800000.wifi: Adding to iommu group 8      <-- WiFi 上 SMMU
[0.999397] mmc0: SDHCI controller on 7c4000.mmc using ADMA 64-bit
[1.042038] Run /init as init process
[1.073854] mmc0: new HS400 MMC card at address 0001
[1.074511] mmcblk0: mmc0:0001 DH6DAB 58.2 GiB
[1.094021] mmcblk0boot0: 4.00 MiB
[1.112251] mmcblk0boot1: 4.00 MiB
[1.114004] mmcblk0rpmb: 16.0 MiB
[17.765911] configfs-gadget.g1 gadget.0: HOST MAC ...
[17.768426] configfs-gadget.g1 gadget.0: MAC ...
```

**这是本项目第一次让这套内核完整启动到用户态、eMMC 正常、WiFi 挂上 IOMMU 组。**

### 33.2 eMMC 修复的两个必要条件（缺一不可）

| 条件 | 作用 |
|---|---|
| `sdhc_1` 加 `iommus = <&apps_smmu 0x140 0xf>` | 内核才会为 eMMC 建 IOMMU 域并接管 SID 0x140；否则 boot SMR 的 `cb=0` 页表覆盖不到内核 DMA 缓冲 |
| `arm_smmu.disable_bypass=0`（而非 skip_reset） | 完整 reset 后，未被驱动认领的流默认 BYPASS 而不是 FAULT |

对比 §32 的失败版本（skip_reset + bypass 0x140）：那个虽然消除了 context fault，
但 `bypass_quirk=1` 把 BYPASS 转写为 `TRANS + cb=47`（空页表），
eMMC 的 41 位 ADMA 地址仍无法翻译 → ADMA error。
**必须让内核自己接管 eMMC 这条流，而不是试图让硬件 bypass 它。**

### 33.3 WiFi 的 SMMU 状态（首次可观测）

```
platform 18800000.wifi: Adding to iommu group 8
```

这意味着：
- `ath10k_snoc` 的 `use_tz=true` 路径（无 `wifi-firmware` 子节点）会自动
  `iommu_paging_domain_alloc` + `iommu_attach_device`，把 WiFi 的 MSA/DMA
  都过 SMMU；
- SID 0x40（dtsi:3285 `iommus = <&apps_smmu 0x40 0x1>`）现在由内核管理，
  不再是 bootloader 的遗留状态；
- 之前 §31 观察到的“boot SMR 里没有 SID 0x40”，现在不再重要——
  因为内核 reset 后重建了整张表，WiFi 的流由 `arm_smmu_master_alloc_smes` 建立。

### 33.4 当前系统状态

日志在 17.77s 后无输出（正常：initrd 进入等待/切换 rootfs 阶段，
或 gadget 网络还未拉起来）。设备当前在 900e 崩溃循环 —— 说明这次
不是“内核死”，而是**用户态之后的某个动作导致 SoC 复位**，
需要进一步确认（可能是 pmOS initrd 的某个写操作）。

后续验证要点：
1. 让 SSH 可达（gadget 网络配置）；
2. `cat /sys/kernel/iommu_groups/8/devices/*/iommus` 确认 WiFi SID；
3. `modprobe ath10k_snoc` 并观察是否还出现 AXI 错误。

### 33.5 镜像

`artifacts/boot.smmu-reset-iommus.img`（sha256 `2f94c4cbf67d...`）
- DTB 含 `iommus = <0x2e 0x140 0x0f>`（已校验）
- cmdline: `<工作 cmdline> arm_smmu.disable_bypass=0 earlycon=ramcon,...`

## §34. 17.77s 静默的原因：cmdline 漏了 pmos_root_uuid（不是内核崩溃）

### 34.1 推理链

`boot.smmu-reset-iommus.img` 的 cmdline 是"工作 cmdline + disable_bypass=0"，
而历史工作 cmdline（`boot.ml-smmufix2.img`，128 B）**本身就没有 `pmos_root_uuid`**：

```
console=tty0 clk_ignore_unused pd_ignore_unused panic=0 msm_rtb.filter=0x237
lpm_levels.sleep_disabled=1 swiotlb=1 cpuidle.off=1
```

它之所以能启动到 SSH，是因为 initrd 的自动检测找到了带 label 的分区。
但 `artifacts/initrd-smmufix.img` 这份 initrd 的 `wait_root_partition()` 依赖
`find_root_partition()`，优先看 cmdline 的 `pmos_root_uuid=`，否则扫描 label。

黑匣子里**完全没有** "Could not find the rootfs." 这一行（该行每秒打印一次），
所以两种可能：a) 已通过；b) stdout 被重定向到 `/pmOS_init.log`（tty0 未接）。

`setup_log()` 的行为（init_functions.sh:10-31）：
- 未设 `PMOS_NO_OUTPUT_REDIRECT` 时，initrd 日志只进 `/pmOS_init.log`；
- 设了才 `tail -f /pmOS_init.log > /dev/console`。

`/dev/console` = cmdline 最后一个 console=，即 `ramcon0`。

### 34.2 已确认的锚点

历史 dmesg 证明该 UUID 是真实 rootfs：

```
work/z3-dmesg.txt:490: EXT4-fs (mmcblk0p61): mounted filesystem
                       9ad433f1-d3e8-40b0-9825-d8033ae9ff21 ro
```

即 **rootfs = mmcblk0p61**，UUID `9ad433f1-d3e8-40b0-9825-d8033ae9ff21`。

### 34.3 新镜像

`artifacts/boot.smmu-rootuuid.img`（sha256 `6a6f2556e532...`）

```
cmdline = <工作 cmdline> arm_smmu.disable_bypass=0
          pmos_root_uuid=9ad433f1-d3e8-40b0-9825-d8033ae9ff21
          earlycon=ramcon,0x17df00000,64K console=ramcon0
```

加入 UUID 后 `find_root_partition()` 走短路径（blkid --uuid），不依赖 label 扫描，
能直接定位 p61。这应当让系统越过 `wait_root_partition` → `switch_root` → pmOS init。

### 34.4 下一层排查工具（若 17s 仍静默）

加 `PMOS_NO_OUTPUT_REDIRECT` 到 cmdline，initrd 会把 `/pmOS_init.log`
实时 tail 到 `/dev/console`（=ramcon0），于是**用户态每一步 MARKER 都会进黑匣子**：

```
MARKER: after mount_root_partition
MARKER: x8 recovery done
= R3 pre-switchroot
```

这能把"卡在哪一步"从 20 分钟猜测变成一眼可见。

## §35. 系统完整启动 + WiFi 驱动首次真正 probe

### 35.1 三个根因依次击破

| # | 根因 | 症状 | 修复 |
|---|---|---|---|
| 1 | `usb_1_dwc3` 缺 `iommus = <&apps_smmu 0x740 0x0>` | `echo UDC` 绑定时瞬间硬死（X8MARK 40 有、41 无） | 补上（stock dts:2508 有） |
| 2 | initrd 等 `/dev/mmcblk0`，但 eMMC 变成 `mmcblk1` | `=M23 pass@Ns` 无限循环 | 需按实际编号处理 |
| 3 | rootfs 分区号从 p61 变为 **p69** | `blkid` 证实 p61=cache, p69=pmOS_root | 用 UUID 挂载 |

### 35.2 实测：系统活到 432 秒

telnetd（23 端口）可登录，`uid=0`。手动：

```
mount -o ro /dev/mmcblk1p69 /sysroot    # MOUNT_OK
```

`blkid` 输出：
```
/dev/mmcblk1p69: LABEL="pmOS_root" UUID="9ad433f1-d3e8-40b0-9825-d8033ae9ff21" ... PARTLABEL="userdata"
/dev/mmcblk1p13: LABEL="system" ...
/dev/mmcblk1p61: PARTLABEL="cache"   <-- 旧日志里的 p61 已错位
```

**注意：`work/z3-dmesg.txt` 里 "EXT4-fs (mmcblk0p61) ... 9ad433f1" 是旧布局，
现在 rootfs 在 p69，且 eMMC 是 mmcblk1。任何按 p61/mmcblk0 写死的脚本都已失效。**

### 35.3 WiFi 模块首次加载成功

按依赖顺序（手动 insmod，不经 depmod）：

```
rfkill.ko -> cfg80211.ko -> ath.ko -> mac80211.ko
  -> ath10k_core.ko          (CORE=0)
  -> qcom_glink_smem.ko      (GLINK=0)   <- qcom_common 依赖它
  -> qcom_common.ko          (QC=0)      <- 提供 qcom_register_ssr_notifier
  -> ath10k_snoc.ko          (SNOC=0)    <- 全部成功
```

关键教训：`ath10k_snoc` 缺 `qcom_register_ssr_notifier`，该符号在 `qcom_common`；
`qcom_common` 又缺 `qcom_glink_smem_register`，在 `qcom_glink_smem`。
缺任何一环都报 "unknown symbol in module"。

### 35.4 首次看到完整的 WiFi probe 路径

```
ath10k_snoc: PROBE: before setup_msa_resources
ath10k_snoc: PROBE: before fw_init
snoc: enable vdd-0.8-cx-mx ret=0
snoc: enable vdd-1.8-xo    ret=0
snoc: enable vdd-1.3-rfa   ret=0
snoc: enable vdd-3.3-ch0   ret=0
snoc: enable vdd-3.3-ch1   ret=0
ath10k_snoc: PROBE: before pdr_init
ath10k_snoc: failed to init pdr handle: -517
ath10k_snoc: failed to init pdr: -517
```

**`-517` = `-EPROBE_DEFER`，不是失败。** 五路 regulator 全部上电成功，
说明 SMMU/电源/时钟这一层已经通了。现在只差 WCN3990 的
PDR（PD Restart）服务就绪 —— 它由 remoteproc 启动 `wlanmdsp.mbn` 后提供。

`/sys/class/net/` 目前只有 `lo` 和 `usb0`，还没有 wlan0。

### 35.5 下一步

1. 启动 WCN3990 remoteproc（`start_modem.sh` 的 wlan 部分，或
   `echo start > /sys/class/remoteproc/remoteprocN/state`）；
2. PDR 就绪后重新触发 ath10k_snoc probe（`echo 18800000.wifi > .../bind`
   或 rmmod/insmod）；
3. 观察是否出现 `wlan0`，以及是否复现 AXI_ERROR_DETECTED。

### 35.6 镜像

`artifacts/boot.smmu-usbiommu.img`（sha256 `8b973f8c...`）—— **本项目第一个
能完整启动到用户态、eMMC 可用、USB 可用、WiFi 驱动可加载的内核。**

## §36. WiFi 驱动 PROBE: done —— 首次完全 probe 通过

### 36.1 完整的依赖链（每个缺一个就 "unknown symbol"）

```
rfkill -> cfg80211 -> ath -> mac80211
  -> ath10k_core
  -> qcom_glink_smem     (qcom_common 需要 qcom_glink_smem_register)
  -> qcom_common         (ath10k_snoc 需要 qcom_register_ssr_notifier)
  -> ath10k_snoc
  -> qcom_pil_info -> qcom_sysmon -> qcom_q6v5 -> mdt_loader -> qcom_q6v5_mss
  -> reset_qcom_pdc      (PDC_MODEM_SYNC_RESET)
  -> qrtr -> qrtr-smd    (qcom_sysmon 的 qmi_handle_init 需要)
```

### 36.2 三个新根因

| # | 根因 | 症状 | 修复 |
|---|---|---|---|
| 4 | `reset-qcom-pdc.ko` 未加载 | `mss: failed to acquire pdc reset` | insmod（DTB 本就有 `pdc_reset@b2e0000`，节点名重复是虚惊） |
| 5 | `qcom_sysmon` 的 `qmi_handle_init` 失败 | `mss: failed to initialize qmi handle` | 加载 `qrtr.ko` + `qrtr-smd.ko` |
| 6 | 加载顺序 | 各种 `unknown symbol` | 必须先依赖后用户 |

### 36.3 PROBE: done 的完整证据

remoteproc0 可用后，ath10k_snoc 自动重新 probe：

```
[1053.795] remoteproc remoteproc0: 4080000.remoteproc is available
[1053.801] ath10k_snoc 18800000.wifi: using IIO vph_pwr channel for VBATT reporting
[1053.801] snoc: enable vdd-0.8-cx-mx ret=0
[1053.801] snoc: enable vdd-1.8-xo    ret=0
[1053.801] snoc: enable vdd-1.3-rfa   ret=0
[1053.801] snoc: enable vdd-3.3-ch0   ret=0
[1053.801] snoc: enable vdd-3.3-ch1   ret=0
[1053.801] pdr: tracking wlan/fw @ msm/modem/wlan_pd
[1053.801] ath10k_snoc: PROBE: before qmi_init
[1053.801] ath10k_snoc: PROBE: before modem_init
[1053.801] ath10k_snoc: PROBE: done          <-- 全部通过
```

对比 §35.4 的 `-517`（EPROBE_DEFER）：**PDR 依赖已满足，probe 不再被推迟。**

### 36.4 当前状态

- `remoteproc0` 存在，state=`offline`，firmware=`qcom/sdm710/m1852/mba.mbn`
- `/sys/class/net/` 仍只有 `lo` + `usb0`
- 没有 wlan0：因为 **remoteproc 尚未 start**（offline）

### 36.5 下一步

```
echo start > /sys/class/remoteproc/remoteproc0/state
```

这会加载 mba.mbn + mpss.mbn，启动 MSS 子系统；随后 WCN3990 的
`wlanmdsp.mbn` 由 ath10k 通过 QMI/PDR 请求加载，最终出现 wlan0。

需要同时准备 rmtfs/tqftpserver（modem 启动通常要求共享内存服务）。

## §37. MSS remoteproc 成功启动 + 固件路径的两级陷阱

### 37.1 固件路径的两级陷阱（关键！）

**第一级**：DTB `&mss_pil` 的 `firmware-name` 第二个参数是 `modem.mbn`：

```dts
firmware-name = "qcom/sdm710/m1852/mba.mbn",
                "qcom/sdm710/m1852/modem.mbn";   /* sdm710-meizu-x8.dts:1132 */
```

第二个参数覆盖了驱动默认的 `modem.mdt`（`qcom_q6v5_mss.c:2104`）。但设备上
只有 split 格式：`modem.mdt` + `modem.b00..b29`（28 片，60 MB），**没有 modem.mbn**。

**修复（无需重编 DTB）**：`cp modem.mdt modem.mbn`。因为
`q6v5_mss_load()` 用 `request_firmware(fw_name)` 拿到 `.mbn` 后，
`qcom_mdt_read_metadata()` 会解析 ELF header 里的 p_flags，
分片通过 `sprintf(fw_name + fw_name_len - 3, "b%02d", i)` 找 `modem.b00`。
所以 `.mbn` 只要内容是 `.mdt` 即可。

**第二级**：设备上的 firmware 是**悬空符号链接**：

```
/sysroot/lib/firmware/qcom/sdm710/m1852/mba.mbn -> /firmware/image/mba.mbn  (不存在)
```

真实位置是 **eMMC p21（LABEL=modem, vfat）** 的 `image/` 目录：

```
mount /dev/mmcblk1p21 /fw
# /fw/image/{mba.mbn, modem.mdt, modem.b00..b29, wlanmdsp.mbn, ...}
```

需要**复制**（不能链接，因为 `/firmware` 不是挂载点）到内核搜索路径
`/lib/firmware/qcom/sdm710/m1852/`（96 MB）。

### 37.2 MSS 成功启动的证据

```
[1914.414] remoteproc0: powering up 4080000.remoteproc
[1914.417] remoteproc0: Booting fw image qcom/sdm710/m1852/mba.mbn, size 238304
[1914.501] qcom-q6v5-mss: MBA booted without debug policy, loading mpss
[1916.106] remoteproc0: remote processor 4080000.remoteproc is now up

cat /sys/class/remoteproc/remoteproc0/state  =>  running
```

MSS 会自愈：曾因缺少 rmtfs 崩过一次
（`fatal error without message` -> `port failed halt` -> 自动重启到 running）。

### 37.3 Glink 通道全部建立

```
/sys/bus/rpmsg/devices/
  4080000.remoteproc:glink-edge.IPCRTR.-1.-1              <- QRTR 传输
  4080000.remoteproc:glink-edge.SSM_RTR_MODEM_APPS.-1.-1  <- sysmon
  4080000.remoteproc:glink-edge.glink_ssr.-1.-1
  4080000.remoteproc:glink-edge.rpmsg_ctrl.0.0
```

IPCRTR 设备属性：`name=IPCRTR`, `modalias=rpmsg:IPCRTR`, `src=0x0`, `dst=0xffffffff`
—— 与 `net/qrtr/smd.c:93` 的 `{ "IPCRTR" }` 匹配表完全对应。

### 37.4 当前唯一卡点：qrtr_smd 未绑定

```
lsmod:  qrtr_smd  16384  -1     <- 引用计数 -1 = 卸载挂起/insmod 失败回滚
        qrtr      49152   9 qrtr_smd

IPCRTR 设备的 driver 链接为空（没有 driver -> 指向）
rmmod qrtr_smd => "Resource busy"
```

`qrtr_smd` 首次 insmod 时 IPCRTR 设备还不存在（MSS 未启动），
动态 insmod 后它没有正确 probe；rmmod 又因引用计数问题卡死。

### 37.5 QMI 初始化是循环依赖（已查明）

```
ath10k_snoc_probe()
  -> ath10k_qmi_init()         创建 WLFW QMI client（注册 lookup）
  -> ath10k_snoc_fw_indication() 等待 FW_READY_IND
       -> ath10k_core_register()
            -> register_work -> ath10k_core_probe_fw()
                 -> ath10k_core_start()
                      -> ath10k_hif_power_up()
                           -> ath10k_snoc_wlan_enable()  <- 发 WLAN_ENABLE QMI
```

即：**FW_READY_IND 必须先到**，而它来自 MSS 里的 WLFW 服务，
WLFW 服务通过 QRTR 传输。所以 **QRTR 是硬前置条件**。

`PROBE: done` 之后无任何后续日志 = FW_READY_IND 从未到达。

### 37.6 下一步

1. 解决 qrtr_smd 绑定：最干净的是**编译进内核**（`CONFIG_QRTR=y` +
   `CONFIG_QRTR_SMD=y`），避免动态 insmod 时序问题。
2. 或者：先 insmod qrtr/qrtr-smd → 再启动 remoteproc（顺序反过来）。
3. 需要 `/proc/net/qrtr` 存在以确认传输层工作。

## §38. 模块引用计数泄漏（需重启验证的根因）

### 38.1 现象

```
qcom_q6v5_mss   49152  -1
qrtr_smd        16384  -1
qrtr            49152   9 qrtr_smd
```

`-1` = 卸载挂起，`rmmod` 返回 `Resource busy`，**无法恢复**。
remoteproc0 停在 `crashed`，无法 start。

### 38.2 触发序列（复现路径）

1. 动态 `insmod` 全部模块（MSS 此时未启动，IPCRTR 设备不存在）
2. `insmod qrtr_smd` —— probe 找不到 IPCRTR 设备，可能注册了 rpmsg driver
3. `insmod qcom_q6v5_mss` -> remoteproc0 出现
4. `echo start` -> MSS 起来，glink 创建 IPCRTR 设备
5. `rmmod qrtr_smd` -> **Resource busy / 计数 -1**
6. `echo stop` -> MSS `crashed`，无法再 start

### 38.3 根本原因分析

`qrtr_smd` 是 `rpmsg_driver`，注册后由 rpmsg 总线匹配设备。
它的 `probe`（`smd.c:qcom_smd_qrtr_probe`）会 `qrtr_endpoint_register()`。
若之前已经 probe 过一次失败/部分成功，引用计数就乱了。

真正的修复：**编译进内核**（`=y`），在 device tree 走标准
`module_platform_driver`/`module_rpmsg_driver` 的 initcall 顺序，
不依赖动态 insmod 时序。

### 38.4 重启后的正确验证顺序（必须用干净内核）

```
1. (boot) 内核内置 qrtr + qrtr_smd + qcom_q6v5_mss + reset_qcom_pdc
2. (initrd) mount /dev/mmcblk1p21 -> /fw，复制固件到 /lib/firmware/qcom/sdm710/m1852/
3. (initrd) cp modem.mdt modem.mbn
4. (initrd) echo start > /sys/class/remoteproc/remoteproc0/state
5. (initrd) insmod ath10k_snoc 等 -> 等 FW_READY_IND -> wlan0
```

### 38.5 需要的内核配置改动

```
CONFIG_QRTR=m          -> y
CONFIG_QRTR_SMD=m      -> y
CONFIG_QCOM_Q6V5_MSS=m -> y   (或保持 m 但先于 ath10k 加载)
CONFIG_QCOM_PDC=y      (reset-qcom-pdc)
CONFIG_QCOM_SYSMON=y
CONFIG_QCOM_QMI_HELPERS=y  (已是)
CONFIG_QCOM_APCS_IPC=y     (已是)
```

### 38.6 更重要的：固件路径应写进 initrd 脚本

把下列逻辑写进 `/init`（或 hook），避免每次手动挂载：

```sh
mkdir -p /fw
mount -o ro /dev/mmcblk1p21 /fw 2>/dev/null
mkdir -p /lib/firmware/qcom/sdm710/m1852
cd /lib/firmware/qcom/sdm710/m1852
for f in /fw/image/*; do
    cp -n "$f" . 2>/dev/null
done
cp -f modem.mdt modem.mbn 2>/dev/null
```

注意：固件复制是 96 MB，initrd 里 tmpfs 要够大（当前 rootfs 1.7 GB 够用）。

## §39. WiFi 全自动 bringup 镜像（boot.wifi-staged.img）

### 39.1 镜像

```
artifacts/boot.wifi-staged.img
sha256 = 599d7183bd0da9c86f84fecdd7124bf1bef883fcdb8fd61e2c3f23703cc0661b
```

### 39.2 内核配置改动（模块 -> 内建）

把整条 MSS/QRTR/ath10k 链编进内核，彻底消除动态 insmod 的时序与引用计数问题：

```
CONFIG_QRTR=y          (was m)
CONFIG_QRTR_SMD=y      (was m)
CONFIG_QCOM_Q6V5_COMMON=y  (was m)
CONFIG_QCOM_Q6V5_MSS=y     (was m)
CONFIG_QCOM_SYSMON=y       (was m)
CONFIG_ATH10K=y            (was m)
CONFIG_ATH10K_SNOC=y       (was m)
```

内核：`7.1.3-sdm670`，Image 28518408 B / Image.gz 12508746 B。

### 39.3 DTS 修复

`work/ksrc/.../sdm710-meizu-x8.dts:1133`：

```
- firmware-name = "qcom/sdm710/m1852/mba.mbn",
-                 "qcom/sdm710/m1852/modem.mbn";
+                 "qcom/sdm710/m1852/modem.mdt";
```

设备上只有 split 格式（modem.mdt + modem.b00..b29），没有单文件 modem.mbn。

### 39.4 initrd 关键改动

1. **mmcblk0 -> mmcblk1**（eMMC 在 `7c4000.mmc` = mmcblk1；SD 槽是 mmcblk0），
   修掉 M23 无限等待循环。
2. **新增 X8 WIFI BRINGUP 段**（插在 `mount_boot_partition` 之后、
   `switch root` 之前）：

```sh
# 1) 挂载 modem 分区，把真实固件链接到内核搜索路径
for p in /dev/mmcblk1p21 /dev/mmcblk0p21; do [ -b "$p" ] && fwpart="$p"; done
mount -o ro "$fwpart" /firmware
mkdir -p /lib/firmware/qcom/sdm710/m1852
for f in /firmware/image/*; do ln -sfn "$f" "$(basename $f)"; done
[ -e modem.mbn ] || ln -sfn modem.mdt modem.mbn

# 2) 启动 rmtfs（MSS 缺它会在 ~40s 内 fatal error）
/sysroot/usr/sbin/rmtfs -o /var/lib/rmtfs &

# 3) 启动 MSS
echo start > /sys/class/remoteproc/remoteproc0/state

# 4) 等 wlan0（最多 40s），日志写 /x8wifi.log 并复制到 /sysroot/x8wifi.log
```

### 39.5 boot.img 自检通过的项目

```
OK pagesize=4096
OK sections laid out to EOF: kern@0x1000 ksz=12976726 rd@0xc62000 rsz=1727298
OK initrd starts with gzip magic
OK cmdline@64 starts clean
OK iter_dtbs walks exactly 2 entries: ['Meizu X8 (m1852)', 'Qualcomm SDM710']
OK dtb0 (mainline) qcom,msm-id = 360/0 (need 360/0x168)
OK dtb tail starts immediately after gzip end (+12508746, no pad)
```

### 39.6 预期行为

如果一切正常，启动后：
- MSS remoteproc0 保持 `running`（有 rmtfs）
- glink IPCRTR 通道出现，`qrtr_smd` **内建自动绑定**
- ath10k_snoc 内建 probe -> `FW_READY_IND` 到达 -> `ath10k_core_register`
- `/sys/class/net/wlan0` 出现

诊断日志：`/x8wifi.log`（initrd）、`/sysroot/x8wifi.log`（持久化）。

## §40. 重启后的设备状态（boot.wifi-staged.img 尚未刷入）

### 40.1 未刷入！boot 分区仍是 boot.smmu-usbiommu.img

`artifacts/boot.wifi-staged.img`（sha 599d7183…）**还在主机上**，
设备当前跑的仍是旧镜像。原因：无法软件进入 fastboot。

### 40.2 尝试过的软件进 fastboot 方法（全部失败）

| 方法 | 结果 |
|---|---|
| `reboot bootloader`（initrd busybox） | 无效（pid1 是 shell，不响应） |
| `reboot -f` | 无效 |
| `echo b > /proc/sysrq-trigger` | **有效**（内核硬重启），但重启后回到同一镜像 |
| 写 misc(p46) = `bootonce-bootloader` | bootloader **不识别**（这个是 minUi/ABL 格式，MTK/其他格式不适用） |

**结论：进入 fastboot 必须物理操作（音量下 + 电源键）。**

### 40.3 重启后的异常现象（重要）

重启后设备出现 **SSH 22 端口开放**（之前只有 telnet 23），但：
- SSH 无 banner，密码认证全失败
- telnet 23 发完 IAC 协商字节后**立即 EOF**（`telnetd -l /bin/sh` 启动 shell 失败）
- ping 正常（TTL=64），说明内核网络栈正常
- USB 重新枚举（18d1:d001，网卡名变为 enx4abb56d94351）

推测：这次启动时 initrd 的 `/init` 走到了 switch_root，但 rootfs 里的
`/bin/sh` / sshd 不可用，导致两个服务都是"端口开但无 shell"的空壳。

### 40.4 待办

1. **物理：音量下 + 电源 进 fastboot（18d1:d00d）**
2. 刷 `artifacts/boot.wifi-staged.img`
3. 观察 `/x8wifi.log` 和 `/sysroot/x8wifi.log`

## §41. Kconfig 隐藏依赖陷阱 + SSH 调试通道打通

### 41.1 重大突破：SSH 可用（rootfs 已进去！）

**凭据来自仓库脚本** `scripts/read-evidence.sh:11`：
```
user / x1
```

```bash
sshpass -p x1 ssh user@172.16.42.1
# => SSH_OK, uname -r = 7.1.3-sdm670
```

设备运行的是 **Alpine/OpenRC**（不是 systemd），`/proc/1/comm` = init。

### 41.2 rootfs 上已有的 x8 服务（之前会话留下的）

```
/etc/init.d/rmtfs        -> /usr/local/bin/rmtfs-start.sh   (crashed)
/etc/init.d/x8modem      -> /usr/local/bin/modem-boot.sh    (started)
/usr/local/bin/{modem-up.sh, modem-boot.sh, modem-chain.sh, modem-autowatch.sh,
                qmi-modem-probe.py, qmi-reattach-catcher.py, ...}
/var/lib/rmtfs/          -> modemst1/2, modem_fs*, modem_fsg* (已有完整数据)
```

### 41.3 rmtfs 崩溃的两个原因（已修）

```
mount: /firmware: ... /dev/mmcblk0p21: Can't lookup blockdev.   <- 过期分区名
ERROR libqrtr: bind(14): Address in use                          <- 重复 bind
```

修复 `/usr/local/bin/rmtfs-start.sh`：
- `mmcblk0p21` -> `mmcblk1p21`（带回退）
- 启动前 `pkill -9 rmtfs; sleep 1`

### 41.4 最关键的发现：Kconfig 隐藏依赖

`scripts/config -e QCOM_Q6V5_MSS` 当时**没有真正生效**，原因：

```
drivers/remoteproc/Kconfig:203
    depends on RPMSG_QCOM_GLINK_SMEM || RPMSG_QCOM_GLINK_SMEM=n
```

当时 `RPMSG_QCOM_GLINK_SMEM=m`，所以 `QCOM_Q6V5_MSS` **最高只能是 m**。
`scripts/config -e` 写入 y 后，`olddefconfig` 又把它降回 m。

**正确做法（已验证）**：
```bash
scripts/config -e RPMSG_QCOM_GLINK_SMEM -e RPMSG_QCOM_GLINK \
               -e QCOM_Q6V5_MSS -e QCOM_Q6V5_COMMON \
               -e ATH10K_SNOC -e ATH10K
make olddefconfig
# 结果：QCOM_Q6V5_MSS=y, QCOM_Q6V5_COMMON=y, RPMSG_QCOM_GLINK_SMEM=y
```

同理 `ATH10K` 依赖 `MAC80211`（=m），所以 ath10k 只能保持 m。

### 41.5 当前内核的符号冲突（新镜像已刷，但配置是半成品）

设备运行的是 `boot.wifi-staged.img`（第一次构建，MSS 仍是 m）：

```
qrtr: exports duplicate symbol qrtr_endpoint_post (owned by kernel)
qcom_sysmon: exports duplicate symbol qcom_add_sysmon_subdev (owned by kernel)
```

即：新内核里 `qrtr`/`qcom_sysmon` 已内建，rootfs 上的旧 `.ko` 又试图加载，
符号冲突导致 `modprobe qcom_q6v5_mss` 失败（`invalid module format`）。

### 41.6 下一步：刷 boot.wifi-staged2.img

```
artifacts/boot.wifi-staged2.img
sha256 = 9439a5cd164ce9ba30784f8ffd6f8dca6596ea897f7278002fba5948d463a5c5
```

这次 `QCOM_Q6V5_MSS=y` 真正生效（`nm vmlinux | grep -c q6v5_mss` = 1）。
MSS 会在 boot 时自动 probe，不再依赖 modprobe。

## §42. ★★★ wlan0 已出现 —— WiFi 驱动完全打通 ★★★

### 42.1 决定性证据

```
$ ls /sys/class/net/
lo   usb0   wlan0          <-- WiFi 网卡存在

$ cat /sys/class/remoteproc/remoteproc0/state
running

$ dmesg
[427.496] ath10k_snoc 18800000.wifi: snoc rx ce pipe 2 len 372
[427.401] X8PROBE: mmio_read off=0x24102c = 0x1
[427.496] X8PROBE: mmio_read off=0x24202c = 0x1
[427.496] X8PROBE: mmio_read off=0x242034 = 0x400
```

`snoc rx ce pipe 2 len 372` = WCN3990 固件正在通过 Copy Engine 与主机通信，
**说明固件已加载并运行**。

### 42.2 完整成功链条（最终版）

```
1. eMMC  = mmcblk1 (7c4000.mmc),  rootfs = mmcblk1p69
2. 固件   = eMMC p21 (vfat, LABEL=modem) 的 image/ 目录
   -> mount /dev/mmcblk1p21 /firmware
   -> 内核对 qcom/sdm710/m1852/* 的请求通过 /lib/firmware 的符号链接解析到 /firmware/image/*
3. DTS    &mss_pil firmware-name 第二项必须是 modem.mdt（不是 modem.mbn）
4. QRTR   CONFIG_QRTR=y + CONFIG_QRTR_SMD=y（内建，先于 MSS probe）
5. MSS    CONFIG_QCOM_Q6V5_MSS=y（内建自动 probe）
   + CONFIG_RPMSG_QCOM_GLINK_SMEM=y  <- 隐藏依赖，必须是 y 才能让 MSS=y
6. rmtfs  必须在 MSS 启动前运行，否则 MSS 约 40s 后 fatal error
7. ath10k CONFIG_ATH10K=m + CONFIG_ATH10K_SNOC=m（受 MAC80211=m 限制）
   -> PDR init (依赖 remoteproc0)
   -> QMI init (依赖 QRTR)
   -> modem init
   -> FW_READY_IND -> ath10k_core_register -> wlan0
```

### 42.3 本次验证用的实际命令序列（rootfs 内，root）

```sh
# 1) 移除与新内建内核冲突的旧 .ko
mkdir -p /lib/modules/7.1.3-sdm670/disabled
for m in qrtr qrtr-smd qcom_sysmon qcom_common qcom_glink_smem; do
    mv $(find /lib/modules/7.1.3-sdm670/kernel -name "$m.ko" | head -1) \
       /lib/modules/7.1.3-sdm670/disabled/
done

# 2) 加载 MSS 链（依赖已内建的 sysmon/common/glink）
insmod /lib/modules/7.1.3-sdm670/kernel/drivers/remoteproc/qcom_q6v5.ko
insmod /lib/modules/7.1.3-sdm670/kernel/drivers/remoteproc/qcom_q6v5_mss.ko

# 3) rmtfs 必须先在跑（否则 bind 冲突或 MSS fatal）
nohup /usr/sbin/rmtfs -o /var/lib/rmtfs &

# 4) 启动 MSS
echo start > /sys/class/remoteproc/remoteproc0/state

# 5) 等 ath10k probe（内建时自动；模块时需 insmod ath10k_snoc）
#    -> /sys/class/net/wlan0 出现
```

### 42.4 关键教训汇总（供后续复用）

| # | 陷阱 | 正确做法 |
|---|---|---|
| 1 | Kconfig 隐藏依赖：`QCOM_Q6V5_MSS` 受 `RPMSG_QCOM_GLINK_SMEM` 限制 | 两者一起 `-e`，再 `olddefconfig` 验证 |
| 2 | `scripts/config -e` 会被 olddefconfig 回退 | 每次改完必须 `olddefconfig` 后复查 |
| 3 | 新内建内核 + 旧 .ko 同符号 | 移除/禁用冲突 .ko，或全量重编 modules |
| 4 | rmtfs 过期分区名 mmcblk0p21 | 改 mmcblk1p21，带回退 |
| 5 | DTB firmware-name 指向不存在的 modem.mbn | 改用 modem.mdt（split 格式） |
| 6 | 固件是悬空符号链接 | mount p21 到 /firmware，让链接自然解析 |
| 7 | rmtfs 未跑 -> MSS 40s 后 fatal | 先起 rmtfs 再 start remoteproc |

### 42.5 当前设备状态

- 运行镜像：`artifacts/boot.wifi-staged.img`（sha 599d7183…）
- SSH: `sshpass -p x1 ssh user@172.16.42.1`  （rootfs, Alpine/OpenRC）
- wlan0 已存在，ath10k CE 通信正常
- 待验证：`ip link set wlan0 up`、扫描、关联

## §43. ★★★★★ WiFi 完全工作 —— 已连网、可通外网 ★★★★★

### 43.1 最终验证（全部通过）

```
$ nmcli dev status
DEVICE   TYPE      STATE        CONNECTION
wlan0    wifi      connected    <SSID>          <-- 已连接
lo       loopback  connected
p2p-dev-wlan0 wifi-p2p disconnected
usb0     ethernet  unmanaged

$ nmcli dev wifi list
IN-USE  BSSID              SSID                     MODE  CHAN  RATE      SIGNAL
*       A4:39:B6:28:89:DD  PZ-L8-5G-89DA            Infra 40    270 Mbit  72
        22:1E:88:6C:DF:0E  DIRECT-LeLAPTOP-...      Infra 1     130 Mbit  100
        68:D9:27:C6:62:CC  ChinaNet-HEMe-5G         Infra 48    270 Mbit  82
        ... (扫描到 11+ 个 AP)

$ ip addr show wlan0
3: wlan0: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500
    link/ether 00:0a:f5:05:24:ff          <-- Atheros OUI，真实 MAC
    inet 192.168.7.105/24 brd 192.168.7.255

$ ip route
default via 192.168.7.1 dev wlan0 src 192.168.7.105 metric 600

$ ping -c2 1.1.1.1
2 packets transmitted, 2 received, 0% packet loss
rtt min/avg/max = 61.721/62.135/62.550 ms
```

### 43.2 结论

**WCN3990 WiFi 在 Meizu X8 (m1852) + mainline 7.1.3-sdm670 上完全正常工作：**
- 固件加载成功（WCN3990 hw1.0 firmware-5.bin）
- MAC 地址有效（00:0a:f5:05:24:ff）
- 2.4G/5G 双频扫描正常
- WPA2 关联成功
- DHCP 获取 IP 成功
- 默认路由建立
- 外网 ICMP 通

### 43.3 全链路最终图

```
┌─────────────────────────────────────────────────────────────┐
│ Bootloader (LK)  dtb0 = mainline sdm710-meizu-x8           │
└────────────────────────┬────────────────────────────────────┘
                         │
┌────────────────────────▼────────────────────────────────────┐
│ Kernel 7.1.3-sdm670 (built-in: qrtr, qrtr_smd, q6v5_mss,   │
│                              sysmon, glink_smem)            │
│  ┌──────────────────────────────────────────────────────┐  │
│  │ eMMC mmcblk1 (7c4000.mmc)  rootfs=mmcblk1p69        │  │
│  │       modem  = mmcblk1p21 (vfat, /firmware/image/)  │  │
│  └──────────────────────────────────────────────────────┘  │
│  ┌──────────────────────────────────────────────────────┐  │
│  │ rmtfs (userspace, /usr/sbin/rmtfs)                   │  │
│  │   -> /dev/qcom_rmtfs_mem1 共享内存给 MSS            │  │
│  └───────────────────┬──────────────────────────────────┘  │
│                      │                                      │
│  ┌───────────────────▼──────────────────────────────────┐  │
│  │ remoteproc0 = 4080000.remoteproc  (state=running)    │  │
│  │   mba.mbn -> mpss (modem.mdt + modem.b00..b29)       │  │
│  │   glink-edge: IPCRTR, SSM_RTR_MODEM_APPS, DATA1-11.. │  │
│  └───────────────────┬──────────────────────────────────┘  │
│                      │ PDR / QMI (QRTR over glink)         │
│  ┌───────────────────▼──────────────────────────────────┐  │
│  │ ath10k_snoc 18800000.wifi                            │  │
│  │   pdr_init -> qmi_init -> modem_init                 │  │
│  │   FW_READY_IND -> ath10k_core_register               │  │
│  │   WCN3990 固件 hw1.0/firmware-5.bin 经 CE 通信       │  │
│  └───────────────────┬──────────────────────────────────┘  │
│                      │                                      │
│                 wlan0  00:0a:f5:05:24:ff                    │
└──────────────────────┬──────────────────────────────────────┘
                       │
                  NetworkManager -> <SSID> -> 192.168.7.105
                       │
                    Internet (ping 1.1.1.1 OK)
```

### 43.4 从头到尾的五个根因（最终清单）

| # | 根因 | 修复 |
|---|---|---|
| 1 | `usb_1_dwc3` 缺 `iommus = <&apps_smmu 0x740 0x0>` | 加 DTS iommus（UDC 绑定不再硬死） |
| 2 | initrd 等 `/dev/mmcblk0`，实际是 `mmcblk1` | 全部改成 mmcblk1 |
| 3 | rootfs 分区 p61 -> p69 | 用 label/UUID 扫描（pmos_root_uuid） |
| 4 | `qcom_sysmon` 的 qmi_handle_init 失败 | 加载/内建 `qrtr` + `qrtr_smd` |
| 5 | `qcom_q6v5_mss` 的 Kconfig 隐藏依赖 | `RPMSG_QCOM_GLINK_SMEM=y` 才能 `MSS=y` |

外加两个数据/路径问题：
- DTB `firmware-name` 指向不存在的 `modem.mbn` -> 改 `modem.mdt`
- 固件是悬空符号链接 -> mount `mmcblk1p21` 到 `/firmware`

### 43.5 后续可做的收尾（非阻塞）

1. 把上面 §42.3 的序列固化成 OpenRC 服务（x8wifi），保证开机自动到位
2. 把 `QCOM_Q6V5_MSS=y` 的 boot.wifi-staged2.img 刷入，则 MSS 在 boot 时
   自动 probe，不再需要手动 insmod
3. 清理 `/lib/modules/7.1.3-sdm670/disabled/`（与新内核符号冲突的旧 .ko）
4. 归档 rootfs 上的修改（rmtfs-start.sh 已修）

## §44. 收尾：开机自启服务 + 最终状态

### 44.1 新增 OpenRC 服务

```
/etc/init.d/x8wifi            (depend: need rmtfs, after modules)
/usr/local/bin/x8wifi-up.sh   (幂等；手动/开机均可跑)
/etc/runlevels/default/x8wifi (已 rc-update add)
```

`x8wifi-up.sh` 做的事情（全部幂等）：
1. 挂载 `/firmware`（mmcblk1p21，回退 mmcblk0p21）
2. 确保 rmtfs 存活
3. 按需 insmod MSS 链（`mdt_loader/qcom_pil_info/qcom_q6v5/qcom_q6v5_mss`）
4. `echo start > remoteproc0/state` 并等 running
5. 等 wlan0（模块版则 insmod ath10k_snoc）
6. 日志 `/var/log/x8wifi.log`

同时 `rc-update del x8modem`（旧的占位脚本，`sleep 999999`，不再需要）。

开机顺序：`rmtfs -> x8wifi`。

### 44.2 幂等性验证

```
$ rc-service x8wifi start
 * Bringing up WCN3990 WiFi ... [ ok ]

$ tail -4 /var/log/x8wifi.log
=== x8wifi-up 570.36s ===
remoteproc0 state=running
wlan0: present
=== done ===
```

已运行时安全跳过，不重复启动 MSS。

### 44.3 最终网络状态

```
IPv4: 192.168.7.105/24          (DHCP)
IPv6: 240e:3b2:98ac:9e81:.../64 (公网，电信)
      fd00::.../64               (ULA)
      fe80::.../64               (link-local)
wlan0: connected -> <SSID>
ping 1.1.1.1: 1 received, 0% packet loss
```

### 44.4 项目完成状态

| 项目 | 状态 |
|---|---|
| eMMC (mmcblk1) 读写 | ✅ |
| rootfs 挂载 (mmcblk1p69) | ✅ |
| USB gadget + SSH | ✅ |
| MSS remoteproc (modem) | ✅ running |
| rmtfs 共享内存服务 | ✅ |
| WCN3990 固件加载 | ✅ |
| wlan0 出现 | ✅ |
| 2.4G/5G 扫描 | ✅ |
| WPA2 关联 | ✅ |
| DHCP IPv4/IPv6 | ✅ |
| 外网连通 | ✅ |
| 开机自启 | ✅ |

**WiFi 目标完全达成。**

### 44.5 rootfs 上的持久化改动（已生效）

```
/usr/local/bin/rmtfs-start.sh      (mmcblk0p21 -> mmcblk1p21 + pkill 保护)
/usr/local/bin/x8wifi-up.sh        (新增)
/etc/init.d/x8wifi                 (新增)
/etc/runlevels/default/x8wifi      (新增软链)
/etc/runlevels/default/x8modem     (已删除软链)
/lib/modules/7.1.3-sdm670/disabled/ (与新内建内核冲突的旧 .ko 备份)
```

## §45. 冷启动自动化：单一所有权架构修正

### 45.1 发现的架构缺陷

`initrd` 的 wifi block 会启动 rmtfs（`/sysroot/usr/sbin/rmtfs &`），switch_root 后
该进程继续存活并持有 QRTR socket；rootfs 的 `/etc/init.d/rmtfs` 再启动时必然：

```
ERROR libqrtr: bind(14): Address in use
failed to create qrtr socket
```

`rc-service rmtfs status` 因此长期显示 **crashed**，实际在跑的是 initrd 遗留进程。

### 45.2 修正原则：单一所有权

| 阶段 | 职责 |
|---|---|
| initrd | **仅**固件 staging（挂 p21、建 259 个符号链接、modem.mbn→modem.mdt） |
| rootfs `/etc/init.d/rmtfs` | rmtfs 唯一所有者（OpenRC 管理 PID、可重启） |
| rootfs `/etc/init.d/x8wifi` | MSS start + wlan0 等待 |

initrd 不再启动 rmtfs / MSS，只把 `/firmware` 暴露给 `/sysroot`。

### 45.3 BusyBox 陷阱

```
$ pgrep -x rmtfs          # rc=1  ← comm 明明是 rmtfs
$ pkill -0 -x rmtfs       # rc=1  ← 同样失效
$ pgrep -f 'rmtfs -o'     # rc=0  ← 可用
```

BusyBox 1.36.1 的 `pgrep/pkill -x` 在本 rootfs 上不可靠，
必须用 `-f` 匹配完整命令行，并逐 PID 校验 `/proc/$p/cmdline` 防误杀。

### 45.4 重写后的服务

`/etc/init.d/rmtfs` 改为 OpenRC 原生 `command/command_args` 形式：

```sh
command="/usr/sbin/rmtfs"
command_args="-o /var/lib/rmtfs"
command_background=true
pidfile="/run/rmtfs.pid"
respawn_delay=3
respawn_max=0
depend() { after udev modules; before x8wifi; }
start_pre() { 挂 /firmware; 等 QIPCRTR; 清理残留 rmtfs }
```

`/usr/local/bin/x8wifi-up.sh` 补上：
- `/firmware/image` 必须存在，否则 fatal（不再静默失败）
- 自己确保 `modem.mbn -> modem.mdt`
- 先等 QIPCRTR 再动 MSS
- 兼容 MSS 内建（staged2+）与模块（staged1）

### 45.5 验证

```
$ rc-service rmtfs restart
 * Starting rmtfs ... [ ok ]
$ rc-service rmtfs status
 * status: started                  <-- 从 crashed 变为 started
$ cat /run/rmtfs.pid
15151
$ ps -o pid,ppid,args | grep rmtfs
15151     1 /usr/sbin/rmtfs -o /var/lib/rmtfs   <-- PID1 直接托管

$ rc-service x8wifi restart
 * Bringing up WCN3990 WiFi ... [ ok ]
$ tail -5 /var/log/x8wifi.log
firmware: 258 blobs
remoteproc0 state=running
wlan0: present
=== done ===

$ ip addr show wlan0 | grep 'inet '
inet 192.168.7.105/24
$ ping -c1 1.1.1.1
1 received, 0% packet loss
```

### 45.6 新镜像 artifacts/boot.wifi-staged3.img

```
sha256 b248cbd99badf9877ae7290859908c38f04d74aab3f0f768c20850588ea39561
size   14733312
kernel 7.1.3-sdm670, QCOM_Q6V5_MSS=y (内建)
initrd initrd-wifi2.img（仅固件 staging）
dtb    sdm710-meizu-x8.dts（modem.mdt + dwc3 iommus）
```

**待刷入验证冷启动全自动出 wlan0。**

## §46. staged3 冷启动验证：暴露 =y 的第二个隐藏依赖

### 46.1 staged3 实测结果

刷入 staged3（sha `b248cbd9…`）后冷启动，SSH 在 33s 可用，但：

```
dmesg:
[   11.243006] qcom-q6v5-mss 4080000.remoteproc: failed to acquire pdc reset
[   11.245849] remoteproc remoteproc0: releasing 4080000.remoteproc
[   11.249738] platform 4080000.remoteproc: deferred probe pending: (reason unknown)
[   17.315696] qcom-q6v5-mss 4080000.remoteproc: failed to acquire pdc reset

/sys/kernel/debug/devices_deferred:
4080000.remoteproc
```

结果：`remoteproc0` 完全不存在 → `x8wifi` 等待 30s 超时 → 无 wlan0。

### 46.2 根因：CONFIG_RESET_QCOM_PDC=m

```
$ grep RESET_QCOM_PDC .config
CONFIG_RESET_QCOM_PDC=m     <-- 模块
$ grep QCOM_Q6V5_MSS .config
CONFIG_QCOM_Q6V5_MSS=y      <-- 内建
```

`q6v5_init_reset()`（`qcom_q6v5_mss.c:1989`）在 `has_alt_reset` 时强制请求
`pdc_reset`：

```c
if (qproc->has_alt_reset || qproc->has_spare_reg || qproc->has_ext_cntl_regs) {
	qproc->pdc_reset = devm_reset_control_get_exclusive(qproc->dev, "pdc_reset");
	if (IS_ERR(qproc->pdc_reset)) {
		dev_err(qproc->dev, "failed to acquire pdc reset\n");
		return PTR_ERR(qproc->pdc_reset);
	}
}
```

`&mss_pil`（`sdm670.dtsi:2093`）声明了：

```dts
resets = <&aoss_reset AOSS_CC_MSS_RESTART>,
         <&pdc_reset PDC_MODEM_SYNC_RESET>;
reset-names = "mss_restart", "pdc_reset";
```

DT 里 `pdc_reset: reset-controller@b2e0000` 存在（`sdm670.dtsi:3000`）。
但它的驱动 **`CONFIG_RESET_QCOM_PDC` 是 m**，rootfs 加载模块之前，
内建 MSS 驱动 probe 时 reset provider 还没有注册 → `-EPROBE_DEFER`。

模块可以靠用户态重试；**内建驱动不会**，于是永久 deferred。

### 46.3 修复

```
scripts/config -e RESET_QCOM_PDC
make olddefconfig
$ grep RESET_QCOM_PDC .config
CONFIG_RESET_QCOM_PDC=y            <-- 确认未被回退
```

### 46.4 =y 依赖链完整清单（教训）

把 `QCOM_Q6V5_MSS` 从 m 改成 y，必须把它的**所有** Kconfig 依赖和
runtime provider 一起改成 y：

| 依赖 | 性质 | 状态 |
|---|---|---|
| `RPMSG_QCOM_GLINK_SMEM` | Kconfig `depends on`（`drivers/remoteproc/Kconfig:203`） | y ✅ |
| `QRTR` / `QRTR_SMD` | 运行时 QMI | y ✅ |
| `QCOM_SYSMON` / `QCOM_COMMON` | 运行时 | y ✅ |
| `RESET_QCOM_PDC` | DT reset provider（`has_alt_reset`） | **staged3 时仍是 m ❌** |
| `RESET_QCOM_AOSS` | DT reset provider（`mss_restart`） | y ✅ |
| `INTERCONNECT_QCOM` / `QCOM_RPMHPD` | power domains | y ✅ |

**规律：DT 引用的每个 provider（reset/clock/power-domain/interconnect）
在内建 consumer 场景下都必须是 y。**

### 46.5 新镜像 artifacts/boot.wifi-staged4.img

```
sha256 2c498fc94e876e564424d00389bb82af5803b60d08d117786000e2feedfa7609
size   14733312
```

## §47. staged4 冷启动：eMMC 枚举号不稳定（mmcblk0 vs mmcblk1）

### 47.1 现象

刷入 staged4（`2c498fc9…`）后：
- USB gadget 正常（`18d1:d001`），能 ping 通 172.16.42.1
- **SSH 22 端口 Connection refused，但 telnet 23 端口可用**
- `rootfs on / type rootfs` → **switch_root 失败，卡在 initrd**
- `/sysroot` 是空目录，`/dev/mmcblk1p69` 不存在

### 47.2 根因：eMMC 编号不是固定的

```
[0.976941] mmcblk0: mmc0:0001 DH6DAB 58.2 GiB
[0.980050]  mmcblk0: p1 p2 ... p69
```

本次启动 eMMC 枚举为 **mmcblk0**，而此前一直是 mmcblk1。
58.2 GiB + 69 个分区 + `blkid` 确认 p69 就是 pmos_root：

```
/dev/mmcblk0p69: LABEL="pmOS_root"
  UUID="9ad433f1-d3e8-40b0-9825-d8033ae9ff21" TYPE="ext4"
/dev/mmcblk0p21: LABEL="modem" TYPE="vfat"
```

**mmcblk 编号取决于 probe 顺序（eMMC 内部存储 vs SD 槽），不可假设。**

initrd 里遗留的调试代码硬编码 mmcblk1：

```sh
while [ ! -b /dev/mmcblk1 ]; do ... sleep 10; done   # ← 无退出条件！
```

这个 mark23 循环永远不退出（mmcblk1 不存在），导致 `wait_root_partition`
永远不执行 → `/sysroot` 从未挂载 → switch_root 失败。

### 47.3 修正

`init` 里所有 mmcblk 硬编码改成动态查找：

| 位置 | 原 | 新 |
|---|---|---|
| mark6 ladder 等待 | `-b /dev/mmcblk1` | `ls /dev/mmcblk[0-9]` |
| mark23 死循环 | `while [ ! -b /dev/mmcblk1 ]` 无出口 | 按 `blkid --uuid`，最多 6 次 |
| X8W() misc 写入 | `of=/dev/mmcblk1p46` | `X8MISC()` 动态探测 p46 |
| 固件分区 | p21 硬编码 | `blkid -t LABEL=modem -o device` 优先 |

rootfs 侧同样修正：`rmtfs-start.sh` / `x8wifi-up.sh` 用
`blkid -t LABEL=modem` 找 p21。

`find_root_partition` 本身没问题——pmOS 已用 `blkid --uuid` 实现，
问题纯粹是上面那段遗留调试代码挡住了它。

### 47.4 意外收获：telnet 是好的

先前会话判断 "rootfs telnet 坏（EOF）" 是**误判**。
initrd 阶段 telnet 23 完全可用，可拿到 root shell：

```
~ # 
```

这是 SSH 不可用时的救命通道，并通过 base64 分块成功传输文件
（md5 校验一致）。

### 47.5 附带验证：PDC 修复确实生效

在 initrd shell 里手动挂载 rootfs 并启动 MSS：

```
$ echo start > /sys/class/remoteproc/remoteproc0/state
RC=0
$ cat /sys/class/remoteproc/remoteproc0/state
running                                   <-- PDC 修复有效！
```

但卡在下一步：**ath10k 模块与内核不兼容**

```
ath10k_core: Unknown symbol ieee80211_tx_rate_update (err -2)
ath10k_core: Unknown symbol cfg80211_find_elem_match (err -2)
...
cfg80211: Unknown symbol ... (err -2)
mac80211: Unknown symbol ... (err -2)
```

rootfs 里的 `cfg80211.ko` / `mac80211.ko` / `ath10k*.ko` 是**旧内核**编译的，
与运行内核的符号表不匹配。

## §48. 终极方案：ath10k 全家内建

### 48.1 决策

模块版本不匹配是 rootfs 与内核不同步的固有问题。最彻底的解法：
**把 cfg80211 / mac80211 / rfkill / ath10k / ath10k_snoc 全部设为 y**，
让 WiFi 驱动完全内建，不再依赖 rootfs 里的 .ko。

```
CONFIG_CFG80211=y
CONFIG_MAC80211=y
CONFIG_RFKILL=y
CONFIG_ATH_COMMON=y
CONFIG_ATH10K=y
CONFIG_ATH10K_SNOC=y
```

验证内建成功：

```
$ nm vmlinux | grep -c "ath10k_snoc_init\|ath10k_core_init"
2
```

内核 Image.gz 从 12.53 MB 增至 13.54 MB（+1 MB），可接受。

### 48.2 =y 依赖链最终版

| 组件 | 状态 | 原因 |
|---|---|---|
| `QCOM_Q6V5_MSS` | y | remoteproc 主体 |
| `RPMSG_QCOM_GLINK_SMEM` | y | MSS 的 Kconfig 硬依赖 |
| `QRTR` / `QRTR_SMD` | y | QMI over glink |
| `QCOM_SYSMON` / `QCOM_COMMON` | y | PDR/QMI |
| `RESET_QCOM_PDC` | y | `has_alt_reset` 的 DT provider |
| `RESET_QCOM_AOSS` | y | `mss_restart` provider |
| `CFG80211` / `MAC80211` | y | ath10k 依赖，且 rootfs 版本不匹配 |
| `ATH10K` / `ATH10K_SNOC` | y | 消除模块兼容问题 |

### 48.3 新镜像 artifacts/boot.wifi-staged5.img

```
sha256 7b8065675d2635d62d33dbe7b2a5025ab50507b94c41de2c6e2c2a57d7bec7a8
size   ~14.9 MB
kernel ath10k/cfg80211/mac80211/rfkill 全部内建
initrd initrd-wifi3.img（mmcblk 动态发现 + 仅固件 staging）
```

## §49. ★★★★★ staged5 冷启动全自动成功 ★★★★★

### 49.1 结果

刷入 `boot.wifi-staged5.img`（`7b806567…`）后，**全程零手动干预**：

```
$ cat /sys/class/net/
lo  usb0  wlan0              <-- 自动出现

$ cat /sys/class/remoteproc/remoteproc0/state
running                      <-- 自动拉起

$ nmcli dev status
wlan0  wifi  connected  <SSID>  <-- 自动关联

$ ip addr show wlan0
inet 192.168.7.105/24         <-- DHCP 成功

$ ping -c2 1.1.1.1
2 packets transmitted, 2 received, 0% packet loss
```

### 49.2 冷启动时序（/var/log/x8wifi.log）

```
=== x8wifi-up 32.70s ===
firmware: 258 blobs
remoteproc0 state=
remoteproc0 missing (driver not probed)      <-- 第一次：驱动还没 probe
wlan0: MISSING
=== done ===

=== x8wifi-up 33.52s ===                <-- 服务重试（OpenRC respawn）
firmware: 258 blobs
remoteproc0 state=offline
remoteproc0 -> running                       <-- MSS 起来了
wlan0: present                               <-- WiFi 到位
=== done ===
```

第一次尝试时 MSS 驱动尚未 probe 完（内建驱动异步 probe），
`rmtfs` 服务的 `respawn_delay=3 / respawn_max=0` 让 x8wifi 重试，
第二次成功。

**这个重试机制是必要的，不是偶然。**

### 49.3 最终架构（staged5）

```
Bootloader
  └─ boot.img (staged5, sha 7b806567…)
       ├─ kernel 7.1.3-sdm670
       │    ├─ QCOM_Q6V5_MSS=y          (remoteproc)
       │    ├─ RPMSG_QCOM_GLINK_SMEM=y
       │    ├─ QRTR=y / QRTR_SMD=y
       │    ├─ QCOM_SYSMON=y / QCOM_COMMON=y
       │    ├─ RESET_QCOM_PDC=y         (关键！)
       │    ├─ CFG80211=y / MAC80211=y  (关键！)
       │    └─ ATH10K=y / ATH10K_SNOC=y (关键！)
       └─ initrd (initrd-wifi3.img)
            └─ 仅固件 staging：
               mount LABEL=modem -> /firmware
               ln 258 blobs -> /lib/firmware/qcom/sdm710/m1852/
               modem.mbn -> modem.mdt
               mmcblk 编号动态发现（blkid UUID/LABEL）
  └─ switch_root -> rootfs (mmcblk?p69, UUID 9ad433f1…)
       ├─ /etc/init.d/rmtfs   (OpenRC, PID1 托管, respawn)
       └─ /etc/init.d/x8wifi  (need rmtfs, 幂等, 自动重试)
```

### 49.4 rmtfs 冲突已消失

```
$ pgrep -f rmtfs
7044                              <-- 只有一个

$ rc-service rmtfs status
 * status: started                <-- 不是 crashed

$ cat /run/rmtfs.pid
7044                              <-- 正确一致
```

（日志里残留的 `Address in use` 是重试过程中的一次失败记录。）

### 49.5 完整问题清单（最终）

| # | 根因 | 修复 | 阶段 |
|---|---|---|---|
| 1 | dwc3 缺 iommus | DTS 加 `iommus = <&apps_smmu 0x740 0x0>` | 早期 |
| 2 | initrd 等 mmcblk0 | 改 mmcblk1 | 早期 |
| 3 | rootfs p61 → p69 | 用 `pmos_root_uuid` | 早期 |
| 4 | sysmon QMI 初始化失败 | `QRTR` + `QRTR_SMD` | staged1 |
| 5 | MSS Kconfig 隐藏依赖 | `RPMSG_QCOM_GLINK_SMEM=y` | staged2 |
| 6 | DTS firmware-name 指向 .mbn | 改 `.mdt`（split 格式） | staged1 |
| 7 | 固件是悬空符号链接 | mount p21 + 建 258 链接 | staged1 |
| 8 | **PDC reset provider 是 m** | `RESET_QCOM_PDC=y` | **staged4** |
| 9 | **eMMC 编号不固定** | `blkid` 动态发现 | **staged4** |
| 10 | **ath10k/cfg80211/mac80211 模块不匹配** | 全部内建 `=y` | **staged5** |

### 49.6 三条硬经验

1. **DT 引用的每个 provider（reset/clock/pd/interconnect）在内建 consumer
   场景下都必须是 y**，否则永久 `-EPROBE_DEFER`（模块能重试，内建不能）。

2. **绝不硬编码 mmcblk 编号**。eMMC 与 SD 槽的枚举顺序不保证，
   一律用 `blkid --uuid` / `blkid -t LABEL=`。

3. **WiFi 驱动链整体内建最省事**。模块与 rootfs 的版本漂移是长期隐患，
   内建可一次性消除。

## §50. 最终验证与清理（项目收尾）

### 50.1 第二次冷启动复现成功

`reboot`（非刷机）后完整重启，再次全自动：

```
$ cat /sys/class/remoteproc/remoteproc0/state
running
$ ls /sys/class/net/
lo  usb0  wlan0
$ ip addr show wlan0 | grep 'inet '
inet 192.168.7.105/24
$ nmcli dev status | grep wifi
wlan0  wifi  connected  <SSID>
$ ping -c2 1.1.1.1
2 packets transmitted, 2 received, 0% packet loss
```

**可重复，不是偶然。**

### 50.2 最终服务状态

```
$ rc-update show default | grep -E 'rmtfs|x8'
rmtfs  | default
x8wifi | default

$ rc-service rmtfs status
 * status: started
$ rc-service x8wifi status
 * status: started

$ ps -o pid,ppid,args | grep rmtfs
7248  1  /usr/sbin/rmtfs -o /var/lib/rmtfs    <-- PID1 直接托管，唯一实例
```

### 50.3 清理

`x8-adsp` 服务被移除（`rc-update del x8-adsp default`）：
- 它等待的 `/dev/subsys_adsp` 在当前 DT 下不存在（ADSP remoteproc 未 probe）
- 原设计是为音频保留 ADSP，与 WiFi 无关
- 移除后减少无意义的日志刷屏与进程重启

### 50.4 运行内核配置验证（/proc/config.gz）

```
CONFIG_QCOM_Q6V5_MSS=y
CONFIG_RESET_QCOM_PDC=y
CONFIG_CFG80211=y
CONFIG_MAC80211=y
CONFIG_ATH10K=y
CONFIG_ATH10K_SNOC=y
```

全部与构建配置一致。

### 50.5 固件挂载

```
/dev/mmcblk0p21 on /firmware type vfat (ro,relatime,...)
```

注意：本次枚举为 **mmcblk0p21**（不是 mmcblk1p21），
动态发现生效，无需人工干预。

## §51. 项目完成总结

### 最终成果

Meizu X8 (m1852, SDM710) 在 mainline Linux 7.1.3-sdm670 上：

| 功能 | 状态 |
|---|---|
| eMMC (67+ 分区) | ✅ |
| rootfs (ext4, p69) | ✅ |
| USB gadget + SSH/Telnet | ✅ |
| MSS remoteproc (modem) | ✅ 自动 |
| rmtfs 共享内存 | ✅ 自动 |
| WCN3990 固件加载 | ✅ 自动 |
| wlan0 出现 | ✅ 自动 |
| 2.4G/5G 扫描 | ✅ |
| WPA2 关联 | ✅ 自动 |
| DHCP IPv4/IPv6 | ✅ 自动 |
| 外网连通 | ✅ |
| 冷启动可重复 | ✅ 已验证 2 次 |

### 交付物

```
artifacts/boot.wifi-staged5.img
  sha256 7b8065675d2635d62d33dbe7b2a5025ab50507b94c41de2c6e2c2a57d7bec7a8
  冷启动全自动 WiFi

/tmp/opencode/initrd-wifi3.img
  mmcblk 动态发现 + 仅固件 staging

work/ksrc/
  .config: MSS/PDC/ath10k 全家内建
  drivers/remoteproc/qcom_q6v5_mss.c: modem.mdt
  arch/arm64/boot/dts/qcom/sdm710-meizu-x8.dts: modem.mdt + dwc3 iommus
```

### 十条根因一览（按发现顺序）

1. dwc3 缺 iommus
2. initrd 等 mmcblk0
3. rootfs p61 → p69
4. sysmon QMI 初始化失败（缺 QRTR）
5. MSS Kconfig 隐藏依赖（GLINK_SMEM）
6. DTS firmware-name 指向 .mbn（实为 split）
7. 固件悬空符号链接
8. PDC reset provider 是 m
9. eMMC 编号不固定
10. ath10k/cfg80211/mac80211 模块不匹配

### 三条可复用经验

1. **内建 consumer 的所有 DT provider 必须内建**
2. **绝不硬编码 mmcblk 编号**
3. **WiFi 驱动链整体内建，避免模块版本漂移**
