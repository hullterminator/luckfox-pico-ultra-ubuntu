# Luckfox Pico Ultra — Open-Source Ubuntu 22.04 Image Build Plan

This document captures the complete, reproducible plan for creating a **community Ubuntu 22.04 (Jammy, `armhf`) eMMC image** for the **Luckfox Pico Ultra (RV1106G3)** with working Wi-Fi/BT, USB-UART debug console, RGB666 display, GT911 touch, SC3336 camera notes, and GitHub Releases OTA updates.

---

## 1. Reference Hardware & Known Bad Parts / Voltages

- **SoC:** Rockchip RV1106G3 (`armv7l`, eMMC)
- **Running reference kernel:** `Linux luckfox 5.10.160 #8 Thu Mar 13 21:14:48 CST 2025 armv7l`
- **Module vermagic (MUST match):** `5.10.160 mod_unload ARMv7 thumb2 p2v8 `

### Hardware Fault on Reference Board
- **`VCCIO1` / `VDDIO1` (`GPIO1_A0..B3`, 3.3V only):** physically damaged/frozen on the reference unit.
  - Dead pins: `GPIO1_A0`, `GPIO1_A1`, `GPIO1_B0`, `GPIO1_B1`, `GPIO1_B2`, `GPIO1_B3`.
  - Dead peripherals: `UART2_M1` (default `FIQtty`), `UART3_M0`, `UART4_M0`, `I2C2_M0`, `PWM7_M0`, `PWM4_M0`, `PWM3_M1`, `PWM7_M1`, `SPI1_CS1_M0`.
  - Root cause confirmed via `/dev/mem` register writes (all ignore `DR`/`DDR`/`PULL`) and Saleae Logic 2 (0 edges).

### Voltage Safety Rules
- **`GPIO4_C0` (`SARADC_IN0`) & `GPIO4_C1` (`SARADC_IN1` / `PWM1_M1`):** **1.8V maximum** — no hardware UART mux. Never attach 3.3V logic.
- **`VCCIO6` (`GPIO1_C0..D3`, `GPIO2_A0..B1`):** 3.3V RGB666 bus — keep `luckfox-uart3.service` **disabled** whenever `LF40-720720-ARK` or `LF40-480480-ARK` is attached so `GPIO1_D0` (`DEN`) and `GPIO1_D1` (`HSYNC`) are never contended.
- **USB switch `U10`:** Controlled by USB-C `VBUS`. USB-A (`J2`) connects only when USB-C is unplugged and the board is powered externally (5V on `P1.2`/`P1.4` or PoE).

---

## 2. Why Ubuntu Needs a Custom Build
- `LuckfoxTECH/luckfox-pico` only includes **Buildroot** and **Busybox** `BoardConfig` files for Pico Ultra.
- Luckfox distributes **Ubuntu 22.04.3 LTS** separately as a prebuilt eMMC archive: `Ubuntu_Luckfox_Pico_Ultra_EMMC_250313.zip` (`674.1 MB`, unpacked to `2.5 GB`):
  - `boot.img` (`3.1M`) — kernel + DTB
  - `env.img` (`32K`), `idblock.img` (`184K`), `uboot.img` (`256K`), `download.bin` (`263K`)
  - `oem.img` (`109M`) — vendor modules & libraries
  - `rootfs.img` (`1.1G`) — Ubuntu 22.04.3 LTS ext4 rootfs
  - `userdata.img` (`9.6M`), `update.img` (`1.3G`), `sd_update.txt`, `tftp_update.txt`
- **Known limitation:** Official Luckfox Ultra CSI Camera wiki states **Buildroot only** for the official `rkipc`/`rkaiq` camera stack. On Ubuntu, inspect `oem.img` first to verify which `rkaiq`/`rkisp`/V4L2 libs are already present for `SC3336 3MP Camera Module (B)`.

---

## 3. Already Built & Verified Artifacts
Using `scripts/build_modules.sh` (with a `python -> python3` shim for Ubuntu 26.04 hosts) and `arm-rockchip830-linux-uclibcgnueabihf-gcc 8.3.0`:
- Bundle: `luckfox-ultra-ubuntu-modules-v0.1.0.tar.gz` (**`991 KB`**)
- SHA256: `2b1b3cde1d40a7daa23403f72099d30c88faeb1f9acabd167d5bebdfa3ae7141`
- Stripped `.ko` modules (all matching `5.10.160 mod_unload ARMv7 thumb2 p2v8 `):
  - Wi-Fi: `8723du.ko` (`1.8M`)
  - Bluetooth: `bluetooth.ko` (`312K`), `btusb.ko` (`42K`), `btrtl.ko` (`12K`), `btintel.ko` (`19K`), `btbcm.ko` (`12K`)
  - USB-UART debug: `usbserial.ko` (`30K`), `cp210x.ko` (`34K`), `ftdi_sio.ko` (`108K`), `ch341.ko` (`11K`)
- Firmware: `resources/firmware/rtl8723d_fw.bin` (`55K`)

---

## 4. Phase 1 — Customize & Repack the Official Ubuntu 22.04 Image (Fastest Path)

1. **Inspect `oem.img` & `rootfs.img` (read-only mount first):**
   - Document installed kernel modules (`/oem/usr/ko/`), camera/ISP libs (`rkaiq`, `rkisp`, `sc3336`), `systemd` services, and `luckfox-config` scripts.
2. **Customize `rootfs.img`:**
   - Copy all 10 stripped `.ko` files into `/lib/modules/5.10.160/extra/` and run `depmod` inside chroot (`qemu-arm-static`).
   - Copy `rtl8723d_fw.bin` into `/lib/firmware/rtl_bt/`.
   - Install `usb_uart_debug/99-luckfox-usb-debug.rules` and `usb_uart_debug/luckfox-usb-debug@.service` (automatic `/dev/ttyDEBUG` at `115200 8N1`).
   - Install `ota/luckfox-ota-update.sh`, `ota/luckfox-ota.service`, `ota/luckfox-ota.timer`, and `ota/luckfox-ota.env.example` (atomic GitHub Releases updater over `eth0` with SHA256 check & rollback).
   - **Before repacking — headless debug UART (`UART3_M1` on `P1.13` TX / `P1.15` RX):** Install `/usr/local/sbin/enable-uart3.sh` and `luckfox-uart3.service` (keeps `rockchip-rgb` bound, uses `dtbocfg` overlay `uart3_m0` with `uart3m0-xfer` phandle `0x4e`, muxes `GPIO1D_IOMUX_SEL_L` `0xff538018 = 0x1155` & `GPIO1D_P` `0xff5381cc = 0xaa05`, and enables `serial-getty@ttyS3.service` at `115200 8N1`).
     - *Trade-off reminder:* `UART3_M1` conflicts with `VO_LCDC_DEN` (`P1.13`) and `VO_LCDC_HSYNC` (`P1.15`). When attaching `LF40-720720-ARK` or `LF40-480480-ARK`, run `sudo systemctl disable luckfox-uart3.service && sudo reboot`, disconnect the CP210x jumper from `P1.13`/`P1.15`, and use Option 2 (`/dev/ttyDEBUG`) or `eth0` SSH instead.
   - Install cross-compiled Ubuntu LVGL demo binary (built with `arm-linux-gnueabihf-gcc`, not host `gcc`).
3. **Optional `boot.img` DTB updates:**
   - Set `dr_mode = "host"` so USB-A works automatically at boot.
   - Enable `GT911` touch (`I2C3M2`, `0x14`, `GPIO0_A3` IRQ, `GPIO0_A4` RST).
   - Match display timings (`dts_720x720_gt911_sc3336.dtsi` or `dts_480x480_gt911_sc3336.dtsi`).
4. **Repack & Flash in Boot Mode (MASKROM / LOADER):**
   - Connect Luckfox Pico Ultra directly to the Ubuntu build machine via USB in boot mode.
   - Flash with `upgrade_tool` (`upgrade_tool_v2.17.zip`) on Linux or `SocToolKit` on Windows.

---

## 5. Phase 2 — Full Open-Source Ubuntu 22.04 Rootfs from Scratch (`debootstrap`)

1. Host dependencies on build machine:
   - `debootstrap`, `qemu-user-static`, `binfmt-support`, `e2fsprogs`, `squashfs-tools` (plus existing `bison`, `flex`, `cmake`, `dtc`, `gcc-arm-linux-gnueabihf`).
2. Create base `armhf` Ubuntu 22.04 (Jammy) rootfs:
   - `debootstrap --arch=armhf --foreign jammy ./ubuntu-rootfs http://ports.ubuntu.com/ubuntu-ports`
   - Complete second stage inside chroot with `qemu-arm-static`.
   - Install minimal essentials: `systemd`, `openssh-server`, `network-manager` / `wpasupplicant`, `bluez`, `i2c-tools`, `usbutils`, `curl`, `python3`, `ca-certificates`.
3. Build kernel `5.10.160`, DTBs, U-Boot, and our 10 modules from `LuckfoxTECH/luckfox-pico`.
4. Overlay:
   - Kernel modules + `rtl8723d_fw.bin`
   - `usb_uart_debug/` (`/dev/ttyDEBUG`)
   - `ota/` (GitHub Releases OTA updater)
   - Ubuntu LVGL UI app (direct framebuffer + `GT911` evdev)
   - Users/SSH setup (never bake hardcoded production passwords or secrets)
5. Emit flashable `boot.img`, `rootfs.img`, `oem.img`, and `update.img` via Rockchip packing scripts.
6. Publish build scripts + SHA256-verified release artifacts to GitHub Releases.

---

## 6. Pending Verification Tasks
- [ ] Cross-compile `luckfox_pico_lvgl_example` explicitly with `arm-linux-gnueabihf-gcc` (first attempt fell back to host GCC 15.2.0).
- [ ] Inspect `oem.img` & `rootfs.img` from `Ubuntu_Luckfox_Pico_Ultra_EMMC_250313` for `SC3336` / `rkaiq` / `rkisp` status.
- [ ] Test compiled `.ko` modules on live Luckfox hardware (USB-A hub with `RTL8723DU` + CP210x `/dev/ttyDEBUG`).
- [ ] Verify `GT911` touch + `LF40-720720-ARK` / `LF40-480480-ARK` with `luckfox-uart3.service` disabled.
- [ ] Publish `v0.1.0` modules tarball + `SHA256SUMS` as a GitHub Release.
