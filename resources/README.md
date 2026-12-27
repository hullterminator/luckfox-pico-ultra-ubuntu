# Resources

Collected reference PDFs, hardware debug screenshots, and small firmware binaries used during Luckfox Pico Ultra bring-up.

## `pdfs/`
- `Luckfox-Pico-Ultra-W.pdf` — Official Luckfox Pico Ultra W schematic (also referenced by Waveshare)
- `Rockchip_RV1106_Datasheet_V2.2.pdf` — Rockchip RV1106 datasheet V2.2 (pin-mux & voltage domains)
- `SC3336-3MP-Camera-B.pdf` — SC3336 3MP Camera Module (B) interface definition PDF

## `screenshots/`
- `rgb_720x720_hsync_contention.jpg` — Live 720×720 RGB test showing vertical center wrap-around caused by CP210x TX contending with `P1.15` (`VO_LCDC_HSYNC` / `UART3_M1_RX`)
- `saleae_logic2_mcp_config.png` — Saleae Logic 2 Automation/MCP server configuration used to confirm `VCCIO1` failure

## `firmware/`
- `rtl8723d_fw.bin` — Realtek RTL8723D Bluetooth firmware (from `linux-firmware`) for USB adapter `0bda:d723`
