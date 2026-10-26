#!/bin/bash
# install.sh - USB radio toolkit for a fresh OnePlus 11R (Parrot aarch64 chroot)
#
# Installs: usbwlan / usbbt / 11rwlan / 11rbt / cellwan (+ helpers), the
# run-matched kernel modules, the MT7601U firmware, the udev rule and the
# background (boot / hotplug) layer.
#
# Usage:
#   sudo ./install.sh [--force] [--no-boot-hook] [--verify]
#
#   --force         install even if the running kernel does not match the
#                   modules' vermagic (they will NOT load on another kernel)
#   --no-boot-hook  do not touch an existing /root/jarvis/start_on_boot.sh
#   --verify        run a read-only hardware check at the end
#
# DESTDIR=/tmp/x ./install.sh   stage into a directory instead of /

set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
DESTDIR=${DESTDIR:-}
FORCE=0
BOOT_HOOK=1
VERIFY=0
for a in "$@"; do
  case "$a" in
    --force) FORCE=1 ;;
    --no-boot-hook) BOOT_HOOK=0 ;;
    --verify) VERIFY=1 ;;
    -h|--help) sed -n '2,18p' "$0"; exit 0 ;;
    *) echo "[!] unknown option: $a" >&2; exit 2 ;;
  esac
done

say()  { printf '%s\n' "$*"; }
ok()   { printf '[+] %s\n' "$*"; }
warn() { printf '[!] %s\n' "$*" >&2; }
die()  { printf '[x] %s\n' "$*" >&2; exit 1; }

P() { printf '%s%s' "$DESTDIR" "$1"; }

# ---------------------------------------------------------------- preflight
[ "$(id -u)" = 0 ] || die "run as root"
[ "$(uname -m)" = aarch64 ] || die "this toolkit is built for aarch64"

KREL=$(uname -r)
EXPECT=$(modinfo -F vermagic "$HERE/drivers/wifi/88x2bu.ko" 2>/dev/null | awk '{print $1}')
[ -n "$EXPECT" ] || die "cannot read the module vermagic (is modinfo installed?)"
if [ "$KREL" != "$EXPECT" ]; then
  warn "running kernel : $KREL"
  warn "module vermagic: $EXPECT"
  warn "Out-of-tree modules only load on the exact kernel they were built for."
  [ "$FORCE" = 1 ] || die "refusing to install mismatched modules (use --force to override)"
fi

# The two stacks share cfg80211: the USB stack and the vendor (builtin Wi-Fi)
# stack are mutually exclusive. Warn, do not act.
if grep -qE "^qca6490 |^qca_cld3" /proc/modules 2>/dev/null; then
  warn "builtin Qualcomm Wi-Fi stack is loaded."
  warn "The first 'usbwlan on' will swap it out (builtin Wi-Fi down until reboot)."
fi

# ---------------------------------------------------------------- install
say ""
say "installing into ${DESTDIR:-/}"
say ""

install -d "$(P /usr/local/bin)"
install -d "$(P /root/wlan/kosN/firmware)"
install -d "$(P /root/wlan/kosN-bt)"
install -d "$(P /etc/udev/rules.d)"
install -d "$(P /lib/firmware)"
install -d "$(P /usr/local/share/usb-radio-toolkit)"

# tools
for f in "$HERE"/bin/*; do
  install -m 755 "$f" "$(P /usr/local/bin)/$(basename "$f")"
done
ok "tools -> /usr/local/bin ($(ls "$HERE/bin" | wc -l) commands)"

# kernel modules (paths are hardcoded in usbwlan/usbbt by design: chroot-local)
install -m 644 "$HERE"/drivers/wifi/*.ko "$(P /root/wlan/kosN)/"
ok "Wi-Fi modules -> /root/wlan/kosN (cfg80211, mac80211, mt7601u, 88x2bu)"
install -m 644 "$HERE"/drivers/bt/*.ko "$(P /root/wlan/kosN-bt)/"
ok "BT modules -> /root/wlan/kosN-bt ($(ls "$HERE/drivers/bt" | wc -l) modules)"

# firmware: chroot-local copy + host-visible copy (ueventd runs on the host)
install -m 644 "$HERE/firmware/mt7601u.bin" "$(P /root/wlan/kosN/firmware)/"
install -m 644 "$HERE/firmware/mt7601u.bin" "$(P /lib/firmware)/"
if [ -d "$(P /sdcard)" ] && [ -z "$DESTDIR" ]; then
  mkdir -p /sdcard/ksu11r/kosN/firmware 2>/dev/null || true
  install -m 644 "$HERE/firmware/mt7601u.bin" /sdcard/ksu11r/kosN/firmware/ 2>/dev/null \
    && ok "firmware -> /sdcard/ksu11r/kosN/firmware (host-visible)" \
    || warn "could not write /sdcard/ksu11r/kosN/firmware (chroot-local copy still works)"
fi
ok "firmware -> /root/wlan/kosN/firmware + /lib/firmware"

# udev: USB Bluetooth open permissions + auto hci up
install -m 644 "$HERE/background/99-usbbt.rules" "$(P /etc/udev/rules.d)/"
ok "udev rule -> /etc/udev/rules.d/99-usbbt.rules"

# background layer: boot hook + hotplug keeper
install -m 755 "$HERE/background/usb-radio-boot" "$(P /usr/local/bin)/"
ok "background -> /usr/local/bin/usb-radio-boot"

install -m 644 "$HERE/README.md" "$(P /usr/local/share/usb-radio-toolkit)/README.md" 2>/dev/null || true
install -m 644 "$HERE/docs/TROUBLESHOOTING.md" "$(P /usr/local/share/usb-radio-toolkit)/TROUBLESHOOTING.md" 2>/dev/null || true

# optional: hook the existing jarvis boot script (idempotent)
if [ "$BOOT_HOOK" = 1 ] && [ -z "$DESTDIR" ] && [ -f /root/jarvis/start_on_boot.sh ]; then
  if grep -q "usb-radio-boot" /root/jarvis/start_on_boot.sh 2>/dev/null; then
    ok "boot hook already present in /root/jarvis/start_on_boot.sh"
  else
    printf '\n# usb-radio-toolkit: hotplug keeper + panel icons\n[ -x /usr/local/bin/usb-radio-boot ] && /usr/local/bin/usb-radio-boot >/dev/null 2>&1 &\n' \
      >> /root/jarvis/start_on_boot.sh
    ok "boot hook appended to /root/jarvis/start_on_boot.sh"
  fi
elif [ "$BOOT_HOOK" = 1 ]; then
  say ""
  say "No /root/jarvis/start_on_boot.sh found. To start the background layer at boot,"
  say "add this line to whatever launches your chroot:"
  say "    /usr/local/bin/usb-radio-boot &"
fi

# ---------------------------------------------------------------- done
say ""
ok "install complete"
say ""
say "next:"
say "  usbwlan status                 # what is plugged in, driver/iface state"
say "  usbwlan on                     # drivers + managed + NetworkManager + icons"
say "  usbwlan monitor wifi2 36       # ready monitor interface (5 GHz example)"
say "  usbbt on                       # USB Bluetooth stack + hci up"
say "  cellwan status                 # cellular data bridge"
say ""

if [ "$VERIFY" = 1 ] && [ -z "$DESTDIR" ]; then
  say "--- verification ---"
  "$HERE/verify.sh" || true
fi
