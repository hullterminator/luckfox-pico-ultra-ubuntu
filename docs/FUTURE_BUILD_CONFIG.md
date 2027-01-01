# Future Build Baseline Checklist (Luckfox Pico Ultra Ubuntu `v0.2.2+`)

Every future kernel/rootfs build MUST include all items below so USB Wi-Fi + Bluetooth work out of the box.

## 1. Kernel Config (`arch/arm/configs` / `.config`)
- Already built into `v0.2.0`/`v0.2.1` `zImage`:
  - `CONFIG_BT=y`, `CONFIG_BT_HCIBTUSB=y`, `CONFIG_BT_HCIBTUSB_RTL=y`, `CONFIG_BT_RTL=y`
  - `CONFIG_CFG80211=y`, `CONFIG_MAC80211=y`
  - `CONFIG_USB_SERIAL_CP210X=y`, `CONFIG_USB_SERIAL_FTDI_SIO=y`, `CONFIG_USB_SERIAL_CH341=y`
- Enable in next full kernel rebuild (`v0.3.0+`) for even broader USB Wi-Fi coverage:
  - `CONFIG_CRC_CCITT=y` (unlocks `rt2x00` / `rt2800usb`)
  - `CONFIG_MAC80211_LEDS=y` (unlocks `ath9k_htc`)
  - `CONFIG_WIRELESS_EXT=y` (unlocks staging `r8188eu`)
  - `CONFIG_RFKILL=y` (eliminates harmless `rfkill: cannot open /dev/rfkill` message)
- Modules always shipped in `/usr/lib/modules/5.10.160/extra/` (merged `/usr`):
  - `8723du.ko` (RTL8723DU `0bda:d723` Wi-Fi + BT)
  - `rtl8xxxu.ko` (Realtek RTL8188CU/8188EU/8192CU/8192EU/8723AU/8723BU)
  - `mt7601u.ko` (MediaTek MT7601U)
  - `r8712u.ko` (Realtek RTL8188SU/8191SU/8192SU)
- Do **NOT** copy legacy out-of-tree `bluetooth.ko`, `btusb.ko`, `btrtl.ko`, `btintel.ko`, `btbcm.ko`.

## 2. Required Kernel Source Patch
- `net/bluetooth/hci_core.c` (applied by `build_v021_bt_fix.sh`):
  - Skip `HCI_OP_READ_SYNC_TRAIN_PARAMS` (`0x0c77`) when `hdev->manufacturer == 0x005d && (hdev->hci_rev == 0x92b8 || hdev->lmp_subver == 0x8723)`.

## 3. Required FIT `boot.img` Packaging Flags
Always pass `-E -p 0x800` to Rockchip's `mkimage`:
```bash
sysdrv/tools/pc/uboot_tools/mkimage -f boot.its -E -p 0x800 boot.img
```

## 4. Required Rootfs Contents
- `/lib/firmware/` (slim 43 MB pack from `v0.2.2-usbpack`): `rtlwifi/`, `rtl_bt/` (with 6-byte `rtl8723d_config.bin` = `55ab23870000`), `intel/ibt-*`, `brcm/`, `mt7601u.bin`, `rt2870.bin`, `rt3071.bin`, `rt73.bin`, `ath9k_htc/`, `htc_9271.fw`, `htc_7010.fw`.
- Packages: `bluez`, `rfkill`, `usb-modeswitch`, `usb-modeswitch-data`, `openssh-server`.
- **SSH active by default:** `ssh.service` enabled, `/etc/ssh/sshd_config.d/99-luckfox-root.conf` (or `/etc/ssh/sshd_config`) set with:
  ```text
  PermitRootLogin yes
  PasswordAuthentication yes
  ```
- **OTA & rollback:** `/usr/local/sbin/luckfox-ota`, `/etc/luckfox-ota.conf`, and `luckfox-ota-health.service` enabled.
- Systemd unit: `luckfox-usb-host.service` + `/etc/luckfox-usb-host/usb_host.dtbo` + `/usr/local/sbin/enable-usb-host.sh` + `/etc/modules-load.d/8723du.conf`.
- Run `stage_v022_all.sh /path/to/rootfs.img` to inject modules, SSH root config, `luckfox-ota`, and `luckfox-usb-host.service` automatically.
