# BT / touch / backlight are built-in as of 2026-10-27

Short note so nobody re-introduces the module workflow.

## What changed

| Option | before | after |
|---|---|---|
| `CONFIG_BT` | `m` | **`y`** |
| `CONFIG_BT_HCIUART` | `m` | **`y`** |
| `CONFIG_BT_QCA` | `m` | **`y`** |
| `CONFIG_BT_HIDP` | `m` | **`y`** |
| `CONFIG_UHID` | `m` | **`y`** |
| `CONFIG_HID_GENERIC` | `m` | **`y`** |
| `CONFIG_INPUT_UINPUT` | `m` | **`y`** |
| `CONFIG_CRYPTO_ECC` | `m` | **`y`** |
| `CONFIG_CRYPTO_ECDH` | `m` | **`y`** |
| `CONFIG_CRYPTO_CMAC` | `m` | **`y`** (pulled in by BT) |
| `CONFIG_TOUCHSCREEN_NOVATEK_NVT_TS` | `m` | **`y`** |
| `CONFIG_INPUT_PM8941_PWRKEY` | not set | **`y`** |

`CONFIG_BACKLIGHT_QCOM_WLED` and `CONFIG_HID` were already `y`.

## Invariants — do not break these

1. **`CONFIG_HID=y` and `CONFIG_HID_GENERIC=y` must both be `y`.**
   With `HID=y` but `HID_GENERIC=m` (not installed), a BT HOGP mouse
   attaches to the HID bus and HOGP even logs "HoG created uHID device",
   but `/sys/bus/hid/drivers/` stays empty and no `/dev/input/eventN`
   appears.  This is the exact failure that cost a debugging session.

2. **The WiFi chain must stay built-in too**: `CFG80211`, `MAC80211`,
   `RFKILL`, `ATH_COMMON`, `ATH10K`, `ATH10K_SNOC`, `QCOM_Q6V5_MSS`,
   `RPMSG_QCOM_GLINK_SMEM`, `QRTR`, `QRTR_SMD`, `QCOM_SYSMON`,
   `RESET_QCOM_PDC`, `RESET_QCOM_AOSS`.  Mixing these as modules
   re-creates the -517 / qmi-handle failures.

3. **`local-bd-address` in the `&uart6` bluetooth node.**
   Without it the unprovisioned WCN3990 reports the NVM default
   BD_ADDR (39:90:21:64:07:00), btqca sets
   `HCI_QUIRK_USE_BDADDR_PROPERTY`, `invalid_bdaddr` never clears,
   `HCI_UNCONFIGURED` sticks, and `hci_dev_open()` returns
   `-EOPNOTSUPP` (hci0 stays `HCI_RAW`).  The property is little-endian:
   address `5c:e0:c4:02:6c:d8` is written `[d8 6c 02 c4 e0 5c]`.

## Verification after a build

```bash
# all of these must be 'y'
grep -E '^CONFIG_(BT|BT_HCIUART|BT_QCA|BT_HIDP|UHID|HID|HID_GENERIC|INPUT_UINPUT|CRYPTO_ECC|CRYPTO_ECDH|TOUCHSCREEN_NOVATEK_NVT_TS|INPUT_PM8941_PWRKEY)=' .config

# these must be listed in modules.builtin (they are compiled in)
grep -E 'bluetooth|hci_uart|btqca|uhid|hid-generic|novatek|pm8941' modules.builtin

# and the corresponding probe symbols must exist in System.map
grep -E ' (nvt_ts_probe|hci_uart_init|wled_probe|pm8941_pwrkey_probe)$' System.map
```

Note: stale `.ko` files from an earlier `=m` build stay in the tree with
old timestamps.  Their presence does **not** mean the option is still `m`;
trust `.config` and `modules.builtin`, not the filesystem.
