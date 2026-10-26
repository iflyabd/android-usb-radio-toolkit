#!/bin/bash
# uninstall.sh - remove the USB radio toolkit from the chroot.
# Loaded kernel modules stay loaded until the next reboot (by design: unloading
# the Wi-Fi stack mid-session is how this phone used to panic).

set -uo pipefail
DESTDIR=${DESTDIR:-}
P() { printf '%s%s' "$DESTDIR" "$1"; }
say() { printf '%s\n' "$*"; }

for t in usbwlan usbwlan-tray usbwlan-internet-ask usbwlan-proxy usbwlan-socks \
         usbwlan-dnsfwd wlanpass usbbt 11rwlan 11rbt cellwan cellwan-watch \
         cellwan-repair airmon-ng usb-radio-boot; do
  rm -f "$(P /usr/local/bin)/$t"
done
rm -rf "$(P /usr/local/share/usb-radio-toolkit)"
rm -f "$(P /etc/udev/rules.d)/99-usbbt.rules"

# modules + firmware
rm -f "$(P /root/wlan/kosN)"/{cfg80211,mac80211,mt7601u,88x2bu}.ko
rm -f "$(P /root/wlan/kosN/firmware)/mt7601u.bin"
rm -f "$(P /root/wlan/kosN-bt)"/*.ko
rmdir "$(P /root/wlan/kosN/firmware)" "$(P /root/wlan/kosN)" "$(P /root/wlan/kosN-bt)" 2>/dev/null || true

# boot hook line
if [ -z "$DESTDIR" ] && [ -f /root/jarvis/start_on_boot.sh ]; then
  sed -i '/usb-radio-boot/d' /root/jarvis/start_on_boot.sh 2>/dev/null || true
  say "[+] removed the boot hook from /root/jarvis/start_on_boot.sh"
fi

# stop background helpers (they are ours, so exact names are safe)
pkill -f "usbwlan watch" 2>/dev/null || true
pkill -f "usbwlan-tray" 2>/dev/null || true
pkill -f "cellwan-watch" 2>/dev/null || true

say "[+] uninstalled. Loaded modules remain until reboot."
