# Luckfox Pico Ultra Build Workspace Notes

Target Board: Luckfox Pico Ultra (RV1106G3, eMMC, Ubuntu 22.04.3 LTS, kernel 5.10.160 armv7l)

## Peripherals

1. **LF40-720720-ARK** (4-inch 720x720 IPS RGB666 Touch LCD)
   - Native default in `rv1106-luckfox-pico-ultra-ipc.dtsi`
   - Timings: `clock-frequency = <30000000>`, `hactive = <720>`, `vactive = <720>`, `hback-porch = <44>`, `hfront-porch = <46>`, `vback-porch = <18>`, `vfront-porch = <16>`, `hsync-len = <2>`, `vsync-len = <2>`, `pixelclk-active = <0>`
   - Touch: `goodix,gt911` on `i2c3@0x14` (`gpio0 RK_PA3` IRQ, `gpio0 RK_PA4` RST)

2. **LF40-480480-ARK** (4-inch 480x480 IPS RGB666 Touch LCD)
   - Same RGB666 interface & GT911 touch IC as LF40-720720-ARK
   - Timings: `clock-frequency = <16500000>`, `hactive = <480>`, `vactive = <480>`, `hback-porch = <10>`, `hfront-porch = <50>`, `vback-porch = <8>`, `vfront-porch = <8>`, `hsync-len = <4>`, `vsync-len = <10>`, `pixelclk-active = <1>`
   - Stock images can switch 720x720 <-> 480x480 via short press of BOOT button

3. **SC3336 3MP Camera Module (B)** (2-lane MIPI CSI)
   - Native in `rv1106-luckfox-pico-ultra-ipc.dtsi` (`smartsens,sc3336`, `i2c4@0x30`, `csi2_dphy0`)
   - Module/Lens: `CMK-OT2119-PC1` / `30IRC-F16`
   - IQ file: `sc3336_CMK-OT2119-PC1_30IRC-F16.json` (deployed to `/etc/iqfiles/` or `/oem/usr/share/iqfiles/`)

4. **USB Wi-Fi + Bluetooth Adapter (0bda:d723, Realtek RTL8723DU)**
   - Driver source: `~/luckfox_build/drivers/rtl8723du.tar.gz`
   - BT firmware: `~/luckfox_build/firmware/rtl8723d_fw.bin`
   - Needs cross-compiled `8723du.ko`, `bluetooth.ko`, `btrtl.ko`, `btusb.ko` matching vermagic `5.10.160 mod_unload ARMv7 thumb2 p2v8 `
