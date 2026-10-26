# Complete usage guide — USB radio toolkit

How to drive the two USB radios, Bluetooth and cellular on a OnePlus 11R
(Parrot aarch64 chroot).

> Test only on networks and devices you own or are authorized to test.

## 1. Mental model

```
usbwlan1  mt7601u    MT7601U    2.4 GHz   client, AP, monitor, full unicast TX
usbwlan0  rtl88x2bu  DWA-185    2.4+5 GHz AP, monitor, broadcast TX only
rmnet_data1          cellular   internet fallback
```

Two stacks exist and they are **mutually exclusive**:

* **vendor stack** — Qualcomm `qca6490`, the phone's builtin Wi-Fi;
* **USB stack** — `cfg80211` + `mac80211` + `mt7601u` + `88x2bu` from `/root/wlan/kosN`.

`usbwlan on` swaps the vendor stack out. That is destructive for the builtin
radio (it stays down until reboot), so it is always explicit and guarded.

Module order is fixed:

```
cfg80211 -> mac80211 -> mt7601u -> 88x2bu
```

`88x2bu` last, always. Loading an out-of-tree driver against the vendor
`cfg80211` panics the phone (`__cfi_check_fail`).

## 2. Install and verify

```sh
git clone https://github.com/iflyabd/android-usb-radio-toolkit.git
cd android-usb-radio-toolkit
sudo ./install.sh --verify
```

`verify.sh` is read-only: files, kernel vermagic, checksums, hardware on the
bus, loaded modules, interface names, NetworkManager, cellular.

Staged install without hardware:

```sh
DESTDIR=/tmp/stage ./install.sh --no-boot-hook
DESTDIR=/tmp/stage ./verify.sh
```

## 3. `usbwlan` — the main command

### 3.1 First bring-up

```sh
usbwlan status
usbwlan on
```

`on` asks one question: route internet over USB Wi-Fi, or keep cellular.
Non-interactive variants:

```sh
usbwlan on --wifi "MySSID"    # wifi1 (MT7601U) as client
usbwlan on --wifi2 "MySSID"   # wifi2 (DWA-185) as client — FAILS on this
                              # hardware (driver drops unicast mgmt TX)
usbwlan on --cell             # keep cellular
usbwlan on --force            # allow the vendor-stack swap without asking
usbwlan on --no-scan          # zero-TX bring-up (no radio scan)
usbwlan on --no-net           # UP + managed + icons, no connection attempt
```

Safest first test after a fresh flash:

```sh
usbwlan on --wifi2 --force --no-scan --no-net
usbwlan load-wifi2
```

### 3.2 Turn off

```sh
usbwlan off              # both
usbwlan off wifi1
usbwlan off wifi2
```

Disconnects and downs the interface; the driver stays loaded, so a replug does
not need a full bring-up.

### 3.3 Monitor mode (for airgeddon and tools)

```sh
usbwlan monitor wifi2 36     # DWA on 5 GHz ch36
usbwlan monitor wifi1 6      # MT on 2.4 GHz ch6
usbwlan monitor              # auto: DWA first, channel 1
usbwlan dual 1 36            # both in monitor at once
```

Monitor mode sets the interface NM-unmanaged. Airgeddon wants the interface
**managed** and does its own switch, so use `airgeddon-phone` for airgeddon and
`usbwlan monitor` for tools that expect a ready monitor interface (bettercap,
hcxdumptool, mdk4, aircrack-ng, wash).

### 3.4 Back to managed

```sh
usbwlan managed            # auto
usbwlan managed --wifi1
usbwlan managed --wifi2
```

This also restarts the NetworkManager supplicant if it died, and relaunches the
panel icon.

### 3.5 Injection proof — `verify-tx`

```sh
usbwlan verify-tx wifi2 6 10     # inject on DWA, capture on MT
usbwlan verify-tx wifi1 1 10     # inject on MT, capture on DWA
```

It injects beacons with a locally-administered source MAC and counts them on
the other radio. This is the only test that proves TX on this hardware.

Do **not** use `aireplay-ng --test` (counts probe responses only) or `mdk4 d`
packet counters (it sends nothing until it sees client traffic).

### 3.6 USB link speed

```sh
usbwlan speed
```

`12 Mb/s` means the dongle enumerated at full speed: RX may work, monitor TX
will be unreliable. Move it to another hub port or replug. `480 Mb/s` is what
you want.

### 3.7 Recover a dead DWA

```sh
usbwlan reload-wifi2
```

Driver-level reset: `rmmod` + `insmod` in the proven order, renames the
interface back to `usbwlan0`, restores monitor mode and channel if it was in
monitor.

```sh
usbwlan heal-wifi1
usbwlan heal-wifi2
```

Re-applies the canonical name (`usbwlan0/1`) and the autosuspend pin without
touching the driver.

### 3.8 Hotplug keeper

```sh
usbwlan watch              # foreground
usbwlan watch --once       # one pass
usbwlan watch --stop
```

Renames a replugged dongle back to `usbwlan0/1` and relaunches its panel icon.
It runs at boot from `usb-radio-boot`.

### 3.9 Driver-only load / unload

```sh
usbwlan load-wifi1     # cfg80211 + mac80211 + mt7601u
usbwlan load-wifi2     # cfg80211 + 88x2bu
usbwlan unload-wifi1
usbwlan unload-wifi2
```

`load-*` does not touch NetworkManager, wpa_supplicant or interface modes — the
safest way to test a driver after a reboot.

### 3.10 Internet source

```sh
usbwlan cell           # switch back to cellular
cellwan status
```

### 3.11 Tray icons

```sh
usbwlan tray
```

One icon per adapter. Left-click: chooser (scan, pick, connect). Right-click:
saved networks, rescan, disconnect, editor, connection info. The tray reuses a
saved NetworkManager profile when the SSID matches and rebinds it to the right
interface.

## 4. `cellwan` — cellular internet

```sh
cellwan on        # default route via active rmnet, metric 500 (Wi-Fi wins)
cellwan status
cellwan off
```

`cellwan on` starts `cellwan-watch`, a watchdog that repairs the bridge after
handovers and data toggles. `cellwan-repair` is the silent helper it calls.

NetworkManager rewrites routes when Wi-Fi connects or disconnects, so re-run
`cellwan on` afterwards if internet disappears.

## 5. Proxies for Termux / Android apps

When the chroot has internet over USB Wi-Fi, Termux and Android's `netd` still
do not know about that interface. These three daemons bridge that gap:

```sh
usbwlan-proxy  start | stop | restart | status | run    # HTTP/CONNECT 127.0.0.1:18080
usbwlan-socks  start | stop | restart | status | run    # SOCKS5 127.0.0.1:1080 (TCP + UDP ASSOCIATE)
usbwlan-dnsfwd start | stop | restart | status | run    # TCP->UDP DNS 127.0.0.1:5353
```

Typical setup: a VPN app (SocksDroid, v2rayNG, NekoBox) forwards system traffic
to `127.0.0.1:1080`; SocksDroid's TCP DNS goes to `127.0.0.1:5353` because the
hotspot gateway refuses TCP/53.

## 6. `usbbt` — USB Bluetooth

```sh
usbbt on
usbbt status
usbbt off
```

Loads `ecc → ecdh_generic → bluetooth → btrtl/btintel/btbcm → btusb → rfcomm →
bnep`, then brings the USB `hci` up. `rfcomm`/`bnep` are best-effort (OBEX file
push, PAN).

The builtin controller is owned by the Android HAL; there is no BlueZ `hci` for
it in the chroot.

## 7. `11rwlan` / `11rbt` — builtin radios

```sh
11rwlan status
11rwlan off          # builtin interfaces down
11rwlan monitor      # passive monitor on the builtin radio (no injection)
11rbt status         # rfkill + Android HAL + hci truth table
11rbt off            # request builtin BT off (rfkill)
```

`11rwlan on` needs the vendor stack; after `usbwlan on` swapped it out, the
builtin radio only comes back after a reboot.

## 8. Background layer

Installed by `install.sh`:

| Piece | Path | What it does |
|---|---|---|
| udev rule | `/etc/udev/rules.d/99-usbbt.rules` | USB Bluetooth permissions + auto `hciconfig up` |
| boot helper | `/usr/local/bin/usb-radio-boot` | starts `usbwlan watch` and the panel icons |

Call it at boot from whatever starts the chroot:

```sh
/usr/local/bin/usb-radio-boot &
```

It never loads drivers — the vendor-stack swap only happens on an explicit
`usbwlan on`.

## 9. Driver safety

* Never load `88x2bu` or `mt7601u` while the vendor `cfg80211` is loaded.
* Never `rmmod cfg80211` while any interface is up.
* Prefer `usbwlan load-wifi2` (driver only) when testing after a reboot.
* After a kernel change, the modules will not load at all: rebuild them or
  restore the matching kernel.
* `usbwlan speed` is your brownout warning; `dmesg | tail` is your friend.

## 10. Recipes

### Ready for airgeddon

```sh
usbwlan managed --wifi1
usbwlan managed --wifi2
DISPLAY=:1 airgeddon-phone twin2
```

### Capture with hcxdumptool

```sh
usbwlan monitor wifi2 6
hcxdumptool -i usbwlan0 -o /root/pmkid.pcapng --enable_status=1
hcxpcapngtool -o /root/pmkid.22000 /root/pmkid.pcapng
hashcat -m 22000 -D 1 /root/pmkid.22000 /tmp/rockyou.txt
```

### bettercap on the DWA

```sh
usbwlan monitor wifi2 6
bettercap -iface usbwlan0
```

### mdk4 beacon flood test

```sh
usbwlan monitor wifi1 6
mdk4 usbwlan1 b -c 6 -s 200
# watch it from the other radio: usbwlan monitor wifi2 6 + tshark -i usbwlan0
```

### Wireshark/tshark on the MT

```sh
usbwlan monitor wifi1 6
tshark -i usbwlan1 -Y "wlan.fc.type_subtype == 0x08"
```

## 11. Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `usbwlan status` shows no adapter | not enumerated | `lsusb`, replug, other hub port |
| `usbwlan speed` = 12 Mb/s | brownout | powered hub, different port |
| interface named `wlan0` | rename race | `usbwlan heal-wifi1` |
| `insmod: invalid module format` | kernel mismatch | check `modinfo -F vermagic`, rebuild |
| instant reboot after loading | vendor cfg80211 resident | reboot, `usbwlan load-wifi2` |
| `usbwlan on` refuses "vendor cfg80211 survived" | something holds the vendor stack | reboot, do not force |
| nmcli shows `unavailable` | NM supplicant died | `usbwlan managed --wifi1` |
| DWA cannot connect to an AP | unicast mgmt TX is dropped by the driver | use the MT7601U as client |
| no panel icon | tray not running / no DISPLAY | `DISPLAY=:1 usbwlan tray` |
| portal/attack leaves monitor mode | airgeddon not stopped cleanly | `usbwlan managed --wifi1|--wifi2` |
| no internet after Wi-Fi change | NM rewrote routes | `cellwan on` |

## 12. Uninstall

```sh
sudo ./uninstall.sh
```

Removes tools, modules, firmware, udev rule and the boot hook. Loaded modules
stay until reboot on purpose.
