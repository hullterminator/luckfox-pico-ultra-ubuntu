#!/usr/bin/env bash
set -euo pipefail

BUILD_ROOT="$HOME/luckfox_build"
SDK="$BUILD_ROOT/repos/luckfox-pico-main"
KDIR="$SDK/sysdrv/source/kernel"
CROSS_COMPILE="$SDK/tools/linux/toolchain/arm-rockchip830-linux-uclibcgnueabihf/bin/arm-rockchip830-linux-uclibcgnueabihf-"
OUT="$BUILD_ROOT/out_modules"

mkdir -p "$OUT" "$BUILD_ROOT/bin"
ln -sf "$(command -v python3)" "$BUILD_ROOT/bin/python"
export PATH="$BUILD_ROOT/bin:$PATH"
export ARCH=arm
export CROSS_COMPILE
export LOCALVERSION=""

echo "=== [1/4] Configuring kernel 5.10.160 ==="
cd "$KDIR"
make luckfox_rv1106_linux_defconfig

# Enable Bluetooth & USB-to-UART debug modules
./scripts/config --module CONFIG_BT
./scripts/config --enable CONFIG_BT_BREDR
./scripts/config --enable CONFIG_BT_HS
./scripts/config --enable CONFIG_BT_LE
./scripts/config --module CONFIG_BT_HCIUART
./scripts/config --module CONFIG_BT_HCIBTUSB
./scripts/config --enable CONFIG_BT_HCIBTUSB_RTL
./scripts/config --module CONFIG_BT_RTL
./scripts/config --module CONFIG_USB_SERIAL
./scripts/config --module CONFIG_USB_SERIAL_CP210X
./scripts/config --module CONFIG_USB_SERIAL_FTDI_SIO
./scripts/config --module CONFIG_USB_SERIAL_CH341

make -j"$(nproc)" olddefconfig
echo "=== [2/4] modules_prepare ==="
make -j"$(nproc)" modules_prepare

echo "=== [3/4] Building BT & USB-serial modules ==="
make -j"$(nproc)" M=net/bluetooth modules || true
make -j"$(nproc)" M=drivers/bluetooth modules || true
make -j"$(nproc)" M=drivers/usb/serial modules || true

echo "=== [4/4] Building out-of-tree 8723du.ko ==="
RTL_DIR="$(ls -d "$BUILD_ROOT"/drivers/rtl8723du-* | head -n 1)"
cd "$RTL_DIR"
make -j"$(nproc)" ARCH=arm CROSS_COMPILE="$CROSS_COMPILE" KSRC="$KDIR" modules || true

echo "=== Staging built .ko files into $OUT ==="
for f in \
  "$KDIR/net/bluetooth/bluetooth.ko" \
  "$KDIR/drivers/bluetooth/btrtl.ko" \
  "$KDIR/drivers/bluetooth/btusb.ko" \
  "$KDIR/drivers/usb/serial/usbserial.ko" \
  "$KDIR/drivers/usb/serial/cp210x.ko" \
  "$KDIR/drivers/usb/serial/ftdi_sio.ko" \
  "$KDIR/drivers/usb/serial/ch341.ko" \
  "$RTL_DIR/8723du.ko"; do
  if [[ -f "$f" ]]; then
    cp -v "$f" "$OUT/"
  else
    echo "MISSING: $f"
  fi
done

echo "=== VERMAGIC CHECK ==="
for ko in "$OUT"/*.ko; do
  if [[ -f "$ko" ]]; then
    echo "--- $(basename "$ko") ---"
    /sbin/modinfo "$ko" 2>/dev/null | grep -E 'vermagic|depends' || strings "$ko" | grep '^vermagic=' | head -n 1
  fi
done

echo "=== BUILD_MODULES_COMPLETE ==="
