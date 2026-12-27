# Option 2 Plan: USB-A Hub Serial Debug Console + RTL8723DU (Zero GPIO Conflicts)

Target: **Luckfox Pico Ultra** (RV1106G3, eMMC, kernel `5.10.160 armv7l`, dead `VCCIO1`)

## 1. Hardware Topology
- **Power:** External 5V on `P1.2`/`P1.4` (or PoE). **Keep USB-C unplugged** so onboard switch `U10` routes USB to **USB-A (`J2`)**.
- **USB-A (`J2`) → compact USB 2.0 hub** (powered hub recommended if running camera + display + Wi-Fi together):
  - Port 1: **RTL8723DU** USB Wi-Fi + Bluetooth adapter (`0bda:d723`)
  - Port 2: **USB-to-UART adapter** (CP2102/CP210x `10c4:ea60`, FT232 `0403:6001`, or CH340 `1a86:7523`) → PC serial port (`115200 8N1`)
- **Disconnect old `P1.13` / `P1.15` jumpers** and disable `luckfox-uart3.service` so RGB `DEN` / `HSYNC` are 100% clean.

## 2. Peripheral Conflict Check
- **RGB666 Display (`LF40-720720-ARK` or `LF40-480480-ARK`):** Zero conflicts
- **GT911 Touch (`I2C3M2` + `GPIO0_A3/A4`):** Zero conflicts
- **SC3336 3MP Camera (B) (`CSI` + `I2C4_M2` + `GPIO3_C4/C5`):** Zero conflicts
- **Ethernet (`eth0`):** Zero conflicts (remains active for SSH + GitHub Releases OTA)
- **TF Card (`SDMMC`):** Zero conflicts
- **USB Wi-Fi + BT (`0bda:d723`):** Zero conflicts (shares USB 2.0 hub)

## 3. Required Kernel Modules (Cross-Compile in `~/luckfox_build/`)
All matching vermagic `5.10.160 mod_unload ARMv7 thumb2 p2v8 `:
- **USB Wi-Fi + BT:** `8723du.ko`, `bluetooth.ko`, `btrtl.ko`, `btusb.ko` (+ `firmware/rtl8723d_fw.bin`)
- **USB-to-UART Debug:** `usbserial.ko`, `cp210x.ko` (plus optional `ftdi_sio.ko`, `ch341.ko`)

## 4. Board Setup Steps (Once Modules Are Built)
1. Disable old `UART3_M1` workaround:
   ```bash
   systemctl disable luckfox-uart3.service
   ```
2. Copy modules to `/lib/modules/5.10.160/extra/` and run `depmod -a`.
3. Install udev rule & systemd service from this folder:
   - `99-luckfox-usb-debug.rules` → `/etc/udev/rules.d/`
   - `luckfox-usb-debug@.service` → `/etc/systemd/system/`
   - Reload: `udevadm control --reload-rules && systemctl daemon-reload`
4. Ensure USB host mode (`dr_mode = "host"`) is active via RAM overlay (or make persistent only after confirming boot behavior).
5. Plug in the USB hub with RTL8723DU + USB-to-UART adapter:
   - `/dev/ttyDEBUG` appears automatically.
   - `luckfox-usb-debug@ttyDEBUG.service` starts `agetty` at `115200 8N1`.
   - Connect PC terminal (`COM11` or coworking serial) at `115200 8N1`.

## 5. Limitation Reminder
Because `VCCIO1` (`UART2_M1` / `FIQtty`) is dead on this chip, this console activates once Linux boots and loads USB host + `cp210x.ko`. Use `eth0` SSH + `dmesg` for post-boot diagnostics.
