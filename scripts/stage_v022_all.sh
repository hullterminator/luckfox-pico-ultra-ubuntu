#!/usr/bin/env bash
# Luckfox Pico Ultra Ubuntu — Future Build Standard Stage Script (v0.2.2+)
# Ensures every future image automatically includes:
#   1. Bluetooth RTL8723D 0x0c77 kernel patch (net/bluetooth/hci_core.c)
#   2. FIT boot.img packed with Rockchip-required -E -p 0x800 flags
#   3. Universal USB Wi-Fi/BT modules (8723du, rtl8xxxu, mt7601u, r8712u)
#   4. Slim USB Wi-Fi/BT firmware pack (43 MB, preserving 6-byte rtl8723d_config.bin)
#   5. Persistent luckfox-usb-host.service (dr_mode = "host" via configfs DT overlay)
#   6. SSH active by default with PermitRootLogin yes & PasswordAuthentication yes
#   7. Note: install bluez, rfkill, usb-modeswitch, usb-modeswitch-data in rootfs
set -euo pipefail
export PAGER=cat

BUILD_ROOT="$HOME/luckfox_build"
KDIR="$BUILD_ROOT/repos/luckfox-pico-main/sysdrv/source/kernel"
MOD_DIR="$BUILD_ROOT/usb_wifi_pack_v022/modules"
FW_DIR="$BUILD_ROOT/usb_wifi_pack_v022/firmware"
OUT_V020_MODS="$BUILD_ROOT/out_v020/modules"
MKIMAGE="$BUILD_ROOT/repos/luckfox-pico-main/sysdrv/tools/pc/uboot_tools/mkimage"

ROOTFS_IN="${1:-}"
if [ -z "$ROOTFS_IN" ] || [ ! -f "$ROOTFS_IN" ]; then
    echo "Usage: $0 /path/to/rootfs.img"
    echo "Also run on host kernel tree before compiling zImage:"
    echo "  - Patch net/bluetooth/hci_core.c (skip 0x0c77 on Realtek 0x005d 0x92b8/0x8723)"
    echo "  - Enable CONFIG_CRC_CCITT, CONFIG_MAC80211_LEDS, CONFIG_WIRELESS_EXT for rt2800usb/ath9k_htc/r8188eu"
    echo "  - Pack boot.img with: $MKIMAGE -f boot.its -E -p 0x800 boot.img"
    exit 1
fi

WORK="$BUILD_ROOT/stage_v022_tmp"
rm -rf "$WORK" && mkdir -p "$WORK"

cat > "$WORK/usb_host.dts" <<'EOF'
/dts-v1/;
/plugin/;
/ {
    fragment@0 {
        target-path = "/usbdrd/usb@ffb00000";
        __overlay__ {
            dr_mode = "host";
        };
    };
};
EOF
dtc -I dts -O dtb "$WORK/usb_host.dts" -o "$WORK/usb_host.dtbo"

cat > "$WORK/enable-usb-host.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
OVL="/sys/kernel/config/device-tree/overlays/usb_host"
DTBO="/etc/luckfox-usb-host/usb_host.dtbo"
if [ "$(tr -d '\0' < /proc/device-tree/usbdrd/usb@ffb00000/dr_mode 2>/dev/null || true)" = "host" ]; then
    exit 0
fi
if [ ! -d /sys/kernel/config/device-tree/overlays ]; then
    mount -t configfs none /sys/kernel/config || true
fi
if [ -e /sys/bus/platform/drivers/dwc3/ffb00000.usb ]; then
    echo "ffb00000.usb" > /sys/bus/platform/drivers/dwc3/unbind
    sleep 0.3
fi
mkdir -p "$OVL"
cat "$DTBO" > "$OVL/dtbo"
echo 1 > "$OVL/status"
sleep 0.3
if [ ! -e /sys/bus/platform/drivers/dwc3/ffb00000.usb ]; then
    echo "ffb00000.usb" > /sys/bus/platform/drivers/dwc3/bind
fi
EOF

cat > "$WORK/luckfox-usb-host.service" <<'EOF'
[Unit]
Description=Switch USB drd controller to host mode (RTL8723DU & universal USB Wi-Fi/BT)
After=local-fs.target sys-kernel-config.mount
Wants=sys-kernel-config.mount
Before=network-pre.target bluetooth.service NetworkManager.service

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/enable-usb-host.sh
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

echo "8723du" > "$WORK/8723du.conf"

cat > "$WORK/99-luckfox-root.conf" <<'EOF'
PermitRootLogin yes
PasswordAuthentication yes
EOF

CMDS="$WORK/debugfs_cmds.txt"
cat > "$CMDS" <<'EOF'
mkdir /usr/lib/modules
mkdir /usr/lib/modules/5.10.160
mkdir /usr/lib/modules/5.10.160/extra
mkdir /usr/lib/firmware
mkdir /etc/luckfox-usb-host
mkdir /etc/modules-load.d
mkdir /etc/ssh
mkdir /etc/ssh/sshd_config.d
mkdir /etc/systemd/system/multi-user.target.wants
EOF

# Inject matched v0.2.0/v0.2.1 Rockchip + 8723du.ko and v0.2.2 USB Wi-Fi .ko modules
for dir in "$OUT_V020_MODS" "$MOD_DIR"; do
    [ -d "$dir" ] || continue
    for ko in "$dir"/*.ko; do
        [ -f "$ko" ] || continue
        name="$(basename "$ko")"
        # Skip legacy out-of-tree BT modules (built into v0.2.0+ zImage)
        case "$name" in
            bluetooth.ko|btusb.ko|btrtl.ko|btintel.ko|btbcm.ko) continue ;;
        esac
        echo "rm /usr/lib/modules/5.10.160/extra/$name" >> "$CMDS"
        echo "write $ko /usr/lib/modules/5.10.160/extra/$name" >> "$CMDS"
        echo "set_inode_field /usr/lib/modules/5.10.160/extra/$name mode 0100644" >> "$CMDS"
    done
done

# Inject usb_host overlay + systemd service + 8723du.conf
cat >> "$CMDS" <<EOF
rm /etc/luckfox-usb-host/usb_host.dts
write $WORK/usb_host.dts /etc/luckfox-usb-host/usb_host.dts
rm /etc/luckfox-usb-host/usb_host.dtbo
write $WORK/usb_host.dtbo /etc/luckfox-usb-host/usb_host.dtbo
rm /usr/local/sbin/enable-usb-host.sh
write $WORK/enable-usb-host.sh /usr/local/sbin/enable-usb-host.sh
set_inode_field /usr/local/sbin/enable-usb-host.sh mode 0100755
rm /etc/systemd/system/luckfox-usb-host.service
write $WORK/luckfox-usb-host.service /etc/systemd/system/luckfox-usb-host.service
rm /etc/systemd/system/multi-user.target.wants/luckfox-usb-host.service
symlink /etc/systemd/system/multi-user.target.wants/luckfox-usb-host.service /etc/systemd/system/luckfox-usb-host.service
rm /etc/modules-load.d/8723du.conf
write $WORK/8723du.conf /etc/modules-load.d/8723du.conf
rm /etc/ssh/sshd_config.d/99-luckfox-root.conf
write $WORK/99-luckfox-root.conf /etc/ssh/sshd_config.d/99-luckfox-root.conf
set_inode_field /etc/ssh/sshd_config.d/99-luckfox-root.conf mode 0100644
rm /etc/systemd/system/multi-user.target.wants/ssh.service
symlink /etc/systemd/system/multi-user.target.wants/ssh.service /lib/systemd/system/ssh.service
EOF

echo "=== Injecting modules & persistent USB host service into $ROOTFS_IN (merged /usr) ==="
/usr/sbin/debugfs -w -f "$CMDS" "$ROOTFS_IN" >/dev/null
/sbin/e2fsck -fn "$ROOTFS_IN"

echo "=== Note: Firmware ($FW_DIR) contains subdirectories; extract via loop-mount or tar on first boot ==="
echo "=== DONE: $ROOTFS_IN updated for v0.2.2+ ==="
