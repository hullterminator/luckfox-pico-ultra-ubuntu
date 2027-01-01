<div align="center">

# Luckfox Pico Ultra — Open-Source Ubuntu 22.04 Image

**Community-focused Ubuntu 22.04 (Jammy, `armhf`) image plan, verified pin-mux, kernel `5.10.160` modules, USB-UART debug console, and GitHub Releases OTA for Rockchip RV1106G3.**

![SoC](https://img.shields.io/badge/SoC-Rockchip%20RV1106G3-blue?style=flat-square)
![OS](https://img.shields.io/badge/Target-Ubuntu%2022.04%20armhf-E95420?style=flat-square)
![Kernel](https://img.shields.io/badge/Kernel-5.10.160%20armv7l-informational?style=flat-square)
![Modules](https://img.shields.io/badge/Modules-10%20built%20(991%20KB)-success?style=flat-square)
![OTA](https://img.shields.io/badge/OTA-GitHub%20Releases-181717?style=flat-square&logo=github)

</div>

---

> [!CAUTION]
> **Hardware Errata — Reference Development Unit (`VCCIO1` / `VDDIO1` Damaged)**
>
> On the reference Luckfox Pico Ultra unit used for bring-up, the **`VCCIO1` / `VDDIO1`** IO bank (`GPIO1_A0..B3`, **3.3V domain**) is **physically damaged / frozen**:
> - **Dead GPIOs:** `GPIO1_A0`, `GPIO1_A1`, `GPIO1_B0`, `GPIO1_B1`, `GPIO1_B2`, `GPIO1_B3` (stuck in hardware; ignore `DR`, `DDR`, and pull registers; 0 edges on Saleae Logic 2).
> - **Non-working peripherals on `VCCIO1`:**
>   - `UART2_M1` (default `FIQtty` debug TX/RX on `GPIO1_B2` / `GPIO1_B3`)
>   - `UART3_M0` (`GPIO1_A0` / `GPIO1_A1`) & `UART4_M0` (`GPIO1_B1` / `GPIO1_B0`)
>   - `I2C2_M0` (`GPIO1_A0` / `GPIO1_A1`)
>   - `PWM7_M0`, `PWM4_M0`, `PWM3_M1`, `PWM7_M1`, `SPI1_CS1_M0`
> - **Voltage-domain warning:** The two free header pins `GPIO4_C0` (`SARADC_IN0`) and `GPIO4_C1` (`SARADC_IN1` / `PWM1_M1`) are **1.8V max** (no hardware UART mux). Do **not** connect 3.3V logic to them.
> - **Workaround:** Use a **USB-to-UART adapter on a shared USB 2.0 hub** (`/dev/ttyDEBUG`, `115200 8N1`) + **Ethernet (`eth0`) SSH** — zero GPIO conflicts with RGB666, touch, or camera. *(Healthy boards with working `VCCIO1` can still use `UART2_M1` normally.)*

---

## Full Plan

See **[`docs/UBUNTU_IMAGE_PLAN.md`](docs/UBUNTU_IMAGE_PLAN.md)** for the complete two-phase build plan:
- **Phase 1 — Customize & Repack `Ubuntu_Luckfox_Pico_Ultra_EMMC_250313`** (fastest bootable custom Ubuntu image with all 10 kernel modules, `rtl8723d_fw.bin`, `/dev/ttyDEBUG`, OTA updater, and `dr_mode = "host"`)
- **Phase 2 — Reproducible Open-Source Ubuntu 22.04 Rootfs from Scratch** (`debootstrap` + `qemu-arm-static` + `LuckfoxTECH/luckfox-pico` kernel `5.10.160` + U-Boot + flashable `boot.img` / `rootfs.img` / `oem.img`)

---

## Architecture

```mermaid
flowchart LR
    PWR["5V on P1.2/P1.4 or PoE"] --> ULTRA["Luckfox Pico Ultra<br/>(RV1106G3 · eMMC · Ubuntu 22.04)"]
    ULTRA -->|"RGB666 (VCCIO6)"| LCD["4-inch IPS Touch LCD<br/>LF40-720720-ARK / LF40-480480-ARK"]
    ULTRA -->|"I2C3M2 (0x14) + GPIO0_A3/A4"| TP["Goodix GT911 Touch"]
    ULTRA -->|"2-lane MIPI CSI + I2C4_M2 (0x30)"| CAM["SC3336 3MP Camera (B)"]
    ULTRA -->|"eth0 (100 Mbps)"| NET["SSH Debug + GitHub Releases OTA"]
    ULTRA -->|"USB-A (J2) · USB-C unplugged"| HUB["USB 2.0 Hub"]
    HUB --> WIFI["RTL8723DU Wi-Fi + BT<br/>(0bda:d723)"]
    HUB --> UART["USB-to-UART Adapter<br/>(/dev/ttyDEBUG · 115200 8N1)"]
```

---

## Hardware & Voltage Domain Summary

| Domain / Interface | Pins / Bus | Voltage | Status & Reference |
|---|---|---|---|
| **`VCCIO1` (`VDDIO1`)** | `GPIO1_A0..B3` | 3.3V only | **Damaged on reference unit** (dead `UART2_M1`/`FIQtty`, `UART3_M0`, `UART4_M0`, `I2C2_M0`, PWM) |
| **`VCCIO6` (RGB666)** | `GPIO1_C0..D3`, `GPIO2_A0..B1` | 3.3V | Working — drives [`LF40-720720-ARK`](https://wiki.luckfox.com/Luckfox-Pico-Ultra/RGB-Screen/) (`30 MHz`, extra 10 MB CMA `0xA00000`, check wiki resistor note) & `LF40-480480-ARK` (`16.5 MHz`) |
| **Touch (`GT911`)** | `I2C3M2` (`GPIO3_D1/D2`, `0x14`), IRQ `GPIO0_A3`, RST `GPIO0_A4` | 3.3V | Disabled by default — enable via [`luckfox-config`](https://wiki.luckfox.com/Luckfox-Pico-RV1106/Peripherals/Luckfox-config/) |
| **Camera (`SC3336 (B)`)** | 2-lane MIPI CSI, `I2C4_M2` (`GPIO3_C7/D0`, `0x30`), RST `GPIO3_C5` | 1.8V/3.3V | [CSI wiki](https://wiki.luckfox.com/Luckfox-Pico-Ultra/CSI-Camera/) · [Waveshare wiki](https://www.waveshare.com/wiki/SC3336_3MP_Camera_(B)) · [Interface PDF](resources/pdfs/SC3336-3MP-Camera-B.pdf) |
| **ADC (`SARADC`)** | `GPIO4_C0` (`IN0`), `GPIO4_C1` (`IN1 / PWM1_M1`) | **1.8V max** | Free — **no UART mux**, never wire 3.3V logic here |
| **USB-A Host (`J2`)** | `U10` USB switch (active when USB-C unplugged) | 5V bus | Shared hub: [`RTL8723DU`](https://github.com/lwfinger/rtl8723du) (`0bda:d723`) + USB-UART (`/dev/ttyDEBUG`) |
| **Ethernet (`eth0`)** | Onboard RJ45 (100 Mbps) | — | Primary SSH debug + GitHub Releases OTA |

---

## Live Verification (`v0.2.1` + `v0.2.2-usbpack`)

- **Simultaneous Wi-Fi + Bluetooth (`0bda:d723` RTL8723DU):** `wlx1cbfceeb05c1` connected over WPA2 with `0%` packet loss (`~4.7 ms` to `google.com`); `hci0` (`1C:BF:CE:EB:05:C2`) `UP RUNNING` (`bluetoothd 5.64`, live BLE scan detected 3 devices down to `-32 dBm`).
- **Universal USB Dongle Pack (`v0.2.2-usbpack`):** `rtl8xxxu.ko`, `mt7601u.ko`, `r8712u.ko`, slim 43 MB Wi-Fi/BT firmware, `usb-modeswitch`, and persistent `luckfox-usb-host.service`.
- **GitHub Releases OTA & Rollback:** `luckfox-ota` verified live end-to-end (`UPDATE_OK` + `ROLLBACK_OK` with SHA256 readback checks against `/dev/mmcblk0p4`).
- **SSH Active by Default:** `ssh.service` enabled with `PermitRootLogin yes` and `PasswordAuthentication yes` (`scripts/stage_v022_all.sh` bakes this into every future build).

![Luckfox Pico Ultra Ubuntu 22.04 SSH + RTL8723DU Wi-Fi Verified](resources/screenshots/luckfox_ubuntu_ssh_wifi_verified.png)

---

## Pre-Built Kernel Modules Status (`v0.1.0`)

Built on Ubuntu 26.04 x86_64 using `arm-rockchip830-linux-uclibcgnueabihf-gcc 8.3.0` + `scripts/build_modules.sh` (`vermagic: 5.10.160 mod_unload ARMv7 thumb2 p2v8 `):
- **Wi-Fi:** `8723du.ko` (`1.8M`)
- **Bluetooth:** `bluetooth.ko` (`312K`), `btusb.ko` (`42K`), `btrtl.ko` (`12K`), `btintel.ko` (`19K`), `btbcm.ko` (`12K`) + [`rtl8723d_fw.bin`](resources/firmware/rtl8723d_fw.bin) (`55K`)
- **USB-to-UART Debug:** `usbserial.ko` (`30K`), `cp210x.ko` (`34K`), `ftdi_sio.ko` (`108K`), `ch341.ko` (`11K`)
- **Packaged tarball:** `luckfox-ultra-ubuntu-modules-v0.1.0.tar.gz` (`991 KB`, SHA256 `2b1b3cde1d40a7daa23403f72099d30c88faeb1f9acabd167d5bebdfa3ae7141`)

---

## Repository Structure

```text
luckfox-pico-ultra-ubuntu/
├── docs/
│   ├── UBUNTU_IMAGE_PLAN.md                   # Phase 1 (repack) + Phase 2 (debootstrap) plan
│   ├── DEBUG_AND_PINMUX_PLAN.md               # Full conflict matrix & VCCIO1 errata
│   ├── HARDWARE_NOTES.md                      # Timings, IQ file, vermagic, driver summary
│   └── Luckfox_Pico_Ultra_Pin_Mux_Verified.xlsx
├── dts/
│   ├── dts_720x720_gt911_sc3336.dtsi
│   └── dts_480x480_gt911_sc3336.dtsi
├── scripts/
│   └── build_modules.sh                       # Verified 5.10.160 module cross-compile script
├── usb_uart_debug/
│   ├── USB_UART_DEBUG_PLAN.md
│   ├── 99-luckfox-usb-debug.rules
│   └── luckfox-usb-debug@.service
├── ota/
│   ├── luckfox-ota-update.sh
│   ├── luckfox-ota.service
│   ├── luckfox-ota.timer
│   └── luckfox-ota.env.example
└── resources/
    ├── pdfs/                                  # Schematic, RV1106 Datasheet V2.2, SC3336 PDF
    ├── screenshots/                           # RGB HSYNC contention photo & Saleae MCP config
    └── firmware/rtl8723d_fw.bin
```

---

## Key References
- Previous bring-up repo: [`hullterminator/luckfox-pico-ultra-bringup`](https://github.com/hullterminator/luckfox-pico-ultra-bringup)
- Official SDK: [`LuckfoxTECH/luckfox-pico`](https://github.com/LuckfoxTECH/luckfox-pico) · [`rv1106-luckfox-pico-ultra-ipc.dtsi`](https://github.com/LuckfoxTECH/luckfox-pico/blob/main/sysdrv/source/kernel/arch/arm/boot/dts/rv1106-luckfox-pico-ultra-ipc.dtsi)
- Official Ubuntu 22.04 eMMC image: [`Ubuntu_Luckfox_Pico_Ultra_EMMC_250313.zip`](https://drive.google.com/drive/folders/14kFWY93MZ4Zga4ke2PVQgUs1y9xcMG0S?usp=sharing) (`674.1 MB`)
- Schematic & Datasheet: [Luckfox-Pico-Ultra-W.pdf](resources/pdfs/Luckfox-Pico-Ultra-W.pdf) · [Rockchip RV1106 Datasheet V2.2](resources/pdfs/Rockchip_RV1106_Datasheet_V2.2.pdf) · [SC3336-3MP-Camera-B.pdf](resources/pdfs/SC3336-3MP-Camera-B.pdf)
