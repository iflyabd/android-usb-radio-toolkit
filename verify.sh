#!/bin/bash
# verify.sh - read-only health check for the USB radio toolkit.
# Loads nothing, changes nothing. Exit 0 = all good.

set -uo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
DESTDIR=${DESTDIR:-}
FAIL=0
P() { printf '%s%s' "$DESTDIR" "$1"; }
ok()   { printf '  [ok]   %s\n' "$*"; }
bad()  { printf '  [FAIL] %s\n' "$*"; FAIL=$((FAIL+1)); }
note() { printf '  [--]   %s\n' "$*"; }

echo "== files =="
for t in usbwlan usbbt 11rwlan 11rbt cellwan cellwan-watch cellwan-repair usbwlan-tray airmon-ng; do
  [ -x "$(P /usr/local/bin)/$t" ] && ok "bin/$t" || bad "missing /usr/local/bin/$t"
done
for m in cfg80211 mac80211 mt7601u 88x2bu; do
  [ -f "$(P /root/wlan/kosN)/$m.ko" ] && ok "kosN/$m.ko" || bad "missing /root/wlan/kosN/$m.ko"
done
for m in bluetooth btusb btrtl ecc ecdh_generic; do
  [ -f "$(P /root/wlan/kosN-bt)/$m.ko" ] && ok "kosN-bt/$m.ko" || bad "missing /root/wlan/kosN-bt/$m.ko"
done
[ -f "$(P /root/wlan/kosN/firmware/mt7601u.bin)" ] && ok "firmware" || bad "missing MT7601U firmware"
[ -f "$(P /etc/udev/rules.d/99-usbbt.rules)" ] && ok "udev rule" || bad "missing udev rule"
[ -x "$(P /usr/local/bin)/usb-radio-boot" ] && ok "boot layer" || bad "missing usb-radio-boot"

echo "== kernel =="
KREL=$(uname -r)
EXPECT=$(modinfo -F vermagic "$(P /root/wlan/kosN)/88x2bu.ko" 2>/dev/null | awk '{print $1}')
if [ "$KREL" = "$EXPECT" ]; then ok "kernel $KREL matches the modules"
else bad "kernel $KREL != module vermagic ${EXPECT:-unknown} (modules will not load)"; fi

echo "== checksums =="
if [ -f "$HERE/drivers/SHA256SUMS" ]; then
  ( cd "$HERE" && sha256sum -c --quiet drivers/SHA256SUMS ) \
    && ok "shipped drivers/firmware match SHA256SUMS" \
    || bad "driver checksum mismatch (corrupted download?)"
else
  note "drivers/SHA256SUMS not present"
fi

if [ -n "$DESTDIR" ]; then
  echo; [ "$FAIL" = 0 ] && { echo "PASS (staged)"; exit 0; } || { echo "FAIL: $FAIL"; exit 1; }
fi

echo "== hardware =="
if lsusb 2>/dev/null | grep -q "148f:7601"; then ok "MT7601U on the bus (148f:7601)"
else note "MT7601U not plugged (wifi1 will be absent)"; fi
if lsusb 2>/dev/null | grep -qi "0bda:b812"; then ok "DWA-185 on the bus (0bda:b812)"
else note "DWA-185 not plugged (wifi2 will be absent)"; fi

echo "== loaded modules =="
for m in cfg80211 mac80211 mt7601u 88x2bu btusb bluetooth; do
  if grep -q "^$m " /proc/modules 2>/dev/null; then
    ok "$m $(awk -v m="$m" '$1==m{print $2" bytes, refcount "$3}' /proc/modules)"
  else
    note "$m not loaded"
  fi
done
if grep -qE "^qca6490 |^qca_cld3" /proc/modules 2>/dev/null; then
  note "builtin Qualcomm Wi-Fi stack loaded (USB stack not swapped in yet)"
fi

echo "== interfaces =="
for i in usbwlan0 usbwlan1; do
  if [ -e "/sys/class/net/$i" ]; then
    drv=$(basename "$(readlink -f "/sys/class/net/$i/device/driver" 2>/dev/null)" 2>/dev/null)
    typ=$(iw dev "$i" info 2>/dev/null | awk '/type/{print $2}')
    ok "$i driver=${drv:-?} type=${typ:-?}"
  else
    note "$i absent"
  fi
done

echo "== network manager =="
if pgrep -x NetworkManager >/dev/null 2>&1; then ok "NetworkManager running"
else note "NetworkManager not running (panel icons/connect need it)"; fi
if pgrep -x wpa_supplicant >/dev/null 2>&1; then ok "wpa_supplicant running"
else note "wpa_supplicant not running (usbwlan managed restarts it)"; fi

echo "== cellular =="
if ip -4 -o addr show 2>/dev/null | grep -q "rmnet_data"; then
  ok "rmnet has an IPv4 address"
else
  note "no IPv4 on rmnet (mobile data off?)"
fi

echo
if [ "$FAIL" = 0 ]; then echo "PASS"; exit 0; else echo "FAIL: $FAIL check(s)"; exit 1; fi
