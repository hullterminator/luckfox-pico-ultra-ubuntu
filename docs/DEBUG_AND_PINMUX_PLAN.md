# Luckfox Pico Ultra — Conflict-Free Debug & Pin-Mux Plan

Verified against:
- `Luckfox_Pico_Ultra_Pin_Mux_Verified.xlsx` (Pico Ultra sheet)
- `Luckfox-Pico-Ultra-W.pdf` (official schematic)
- `rv1106-luckfox-pico-ultra-ipc.dtsi` (official SDK DTSI)
- Live hardware tests on this specific board (`VCCIO1` dead)

## 1. Why Every Header UART Is Blocked on THIS Board

| Header UART | TX / RX | Header Location | Status on THIS Board |
|---|---|---|---|
| `UART2_M1` (default FIQtty) | `GPIO1_B2` / `GPIO1_B3` | P1 row 4R / 5R | **DEAD** (`VCCIO1` bank frozen on this chip) |
| `UART3_M0` | `GPIO1_A0` / `GPIO1_A1` | P1 row 2L / 3L | **DEAD** (`VCCIO1` bank frozen on this chip) |
| `UART4_M0` | `GPIO1_B1` / `GPIO1_B0` | P1 row 6L / 4L | **DEAD** (`VCCIO1` bank frozen on this chip) |
| `UART3_M1` *(old fix)* | `GPIO1_D0` / `GPIO1_D1` | P1 row 7L / 8L | **CONFLICTS WITH RGB**: `VO_LCDC_DEN` & `VO_LCDC_HSYNC` |
| `UART5_M1` | `GPIO1_D3` / `GPIO1_D2` | P1 row 11R / 13R | **CONFLICTS WITH RGB**: `VO_LCDC_CLK` & `VO_LCDC_VSYNC` |
| `UART4_M1` | `GPIO1_C5` / `GPIO1_C4` | P2 row 6L / 5L | **CONFLICTS WITH RGB**: `VO_LCDC_D2` & `VO_LCDC_D3` |
| `UART1_M1` | `GPIO2_A4` / `GPIO2_A5` | P2 row 10L / 9L | **CONFLICTS WITH RGB**: `VO_LCDC_D12` & `VO_LCDC_D13` |
| `UART0_M1` | `GPIO2_B1` / `GPIO2_B0` | P2 row 12R / 11R | **CONFLICTS WITH RGB**: `VO_LCDC_D17` & `VO_LCDC_D16` |

**Conclusion:** When **RGB666 (`LF40-480480-ARK` or `LF40-720720-ARK`)** is connected, all 22 pins of `GPIO1_C0..D3` and `GPIO2_A0..B1` belong to `VO_LCDC_*`. Since `VCCIO1` (`GPIO1_A0..B3`) is dead on this board, **no conflict-free hardware UART exists on P1/P2**.

> **Important:** The only two unused header pins are `GPIO4_C0` (P2 row 3R) and `GPIO4_C1` (P2 row 4R), which are **1.8V SARADC** pins (`SARADC_IN0`/`IN1`) with **no hardware UART mux**. Do **not** attach a 3.3V USB-UART adapter to them.

## 2. Recommended Debug Architecture (Zero Peripheral Conflicts)

1. **Primary Runtime Debug Console — Network SSH over `eth0` or `wlan0`**
   - **Zero pin conflicts** with RGB666 (`DEN`/`HSYNC`/`VSYNC`/`CLK`/`D0..D17`), GT911 touch (`I2C3M2`), SC3336 camera (`CSI` + `I2C4`), or USB-A Wi-Fi/BT (`0bda:d723`).
   - Disable `luckfox-uart3.service` before connecting either RGB display:
     ```bash
     systemctl disable luckfox-uart3.service
     reboot
     ```
2. **Bench Debug (no USB-A Wi-Fi/BT attached) — USB-C ADB / RNDIS**
   - Unplugging USB-C switches `U10` to USB-A (`J2`); plugging USB-C switches `U10` back to USB-C. So USB-C ADB and USB-A Wi-Fi/BT cannot run simultaneously.
3. **Optional Emergency Headless Serial (ONLY when RGB LCD is unplugged)**
   - Re-enable `luckfox-uart3.service` (`P1.13` TX / `P1.15` RX) only for headless recovery. Remember to disconnect the CP210x TX jumper before testing RGB displays.

## 3. Peripheral Checklist

### Display: `LF40-720720-ARK` (720x720) & `LF40-480480-ARK` (480x480)
- Both use **RGB666 (`MEDIA_BUS_FMT_RGB666_1X18`)** on `GPIO1_C0..D3` + `GPIO2_A0..B1`.
- Ensure **`luckfox-uart3.service` is disabled** and no USB-UART adapter is connected to `P1.13` / `P1.15` (`DEN` / `HSYNC`).
- **`LF40-720720-ARK` hardware check:** Verify the resistor noted on `https://wiki.luckfox.com/Luckfox-Pico-Ultra/RGB-Screen/` and remove it if soldered. Requires extra 10 MB CMA (`0xA00000`).
- **`LF40-480480-ARK`:** No resistor removal needed. On stock images, short-press **BOOT** after boot to switch between `720x720` and `480x480` (`luckfox_switch_rgb_resolution`).

### Touch: Goodix `GT911` (both panels)
- **Disabled by default.**
- Enable in `luckfox-config` -> `Compatible Devices -> TouchScreen -> enable` -> select I2C address **`0x14`** -> reboot.
- Uses **`I2C3M2` (`100 kHz`)**, IRQ = `GPIO0_A3` (falling edge), Reset = `GPIO0_A4` (active low).
- **Conflict note:** Do not repurpose `I2C3M2` for anything else.
- Verify on board:
  - `i2cdetect -y 3` (address `0x14` should show `UU`)
  - `ls -l /dev/input/event*`
  - `hexdump /dev/input/event0` (or `evtest` on Buildroot)

### Camera: `SC3336 3MP Camera Module (B)`
- Uses 2-lane **MIPI CSI (`csi2_dphy0`)**, **`I2C4` (`0x30`, 400 kHz)**, Reset = `GPIO3_C5`, Clock = `MCLK_REF_MIPI0`.
- Ribbon cable metal contacts face the **RV1106 chip side**.
- **Conflict note:** Do not repurpose `I2C4`.
- **OS support note:** Official Luckfox Ultra CSI Camera wiki states **Buildroot only** for official camera pipeline (`rkipc` / `rkaiq`). IQ files in SDK: `sc3336_CMK-OT2119-PC1_30IRC-F16.{json,bin}` + `CAC_sc3336_CMK-OT2119-PC1_30IRC-F16`.

### USB Wi-Fi + BT: `0bda:d723` (Realtek RTL8723DU)
- Needs board powered externally (5V on `P1.2`/`P1.4` or PoE) with USB-C unplugged so `U10` routes USB to the USB-A port (`J2`).
- Requires out-of-tree `8723du.ko` + `bluetooth.ko`, `btrtl.ko`, `btusb.ko` built against kernel `5.10.160 armv7l` + `rtl8723d_fw.bin`.
