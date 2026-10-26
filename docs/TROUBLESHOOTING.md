# Troubleshooting

Everything below was hit and fixed on real hardware. Check `dmesg | tail`,
`usbwlan status` and `verify.sh` first.

## The adapter is not there

```sh
lsusb | grep -E "148f:7601|0bda:b812"
usbwlan status
usbwlan speed
```

* Nothing in `lsusb`: OTG/hub problem. Replug, try another port.
* `usbwlan speed` reports **12 Mb/s** for the DWA: USB brownout. RX works but
  monitor TX dies. Use a powered hub and avoid flaky hub ports (on the
  GL850G `05e3:0608` hub used here, port 2-1.2 was bad, 2-1.3 is stable).
* Interface named `wlan0` instead of `usbwlan0/1`: `usbwlan heal-wifi1` or
  `usbwlan heal-wifi2`.

## Drivers

```sh
usbwlan load-wifi2      # driver only: no NM, no wpa, no interface flap
usbwlan unload-wifi2
```

* `insmod: invalid module format` → kernel mismatch. Check
  `modinfo -F vermagic /root/wlan/kosN/88x2bu.ko` against `uname -r`.
* Kernel panic / instant reboot right after loading → the vendor `cfg80211`
  was still resident. Reboot and use `usbwlan load-wifi2` (it checks first).
* `usbwlan on` refuses with "vendor cfg80211 survived the swap": something
  still holds the vendor stack. Reboot; do not force.

## NetworkManager and the panel

* Both adapters `unavailable` in `nmcli`: the NM supplicant is gone.
  `usbwlan managed --wifi1` (and `--wifi2`) restarts it.
* No panel icon: `usbwlan tray`, and make sure `DISPLAY` points at the chroot
  desktop (`:1` here).
* The icon stays broken after an attack: the interface was left in monitor
  mode. `usbwlan managed --wifi1|--wifi2`.

## Connecting

* **The DWA-185 cannot associate to any AP.** `wpa_supplicant` reports
  `CTRL-EVENT-ASSOC-REJECT status_code=1`, hostapd sees only probe requests.
  The `rtl88x2bu` driver drops unicast management TX, and association needs a
  unicast auth frame. Use the MT7601U as the client; the DWA is for AP,
  monitor and broadcast work.
* Saved network connects to the wrong adapter: NetworkManager stores the
  interface name in the connection profile. `usbwlan-tray` rebinds the profile
  before connecting; from the shell use
  `nmcli con up "NAME" ifname usbwlan1`.

## Injection

* `aireplay-ng --test` showing 0/30 proves nothing (it counts probe
  responses). `mdk4 d` showing 0 packets also proves nothing (it only sends
  when it sees client traffic).
* Use `usbwlan verify-tx wifi2 6 10`: it injects beacons on one radio and
  counts them on the other. That is the real test.
* Never create a monitor VIF on the DWA while injecting — it kills injection
  on that phy. Use the adapter's own interface.

## Cellular

* `cellwan on` after every Wi-Fi connect/disconnect: NM rewrites routes and
  `resolv.conf`.
* `cellwan status` shows no address: mobile data is off, or the rmnet iface
  changed. `cellwan-repair` rebuilds the bridge silently.

## Bluetooth

* `usbbt on` fails at `btusb`: check `lsusb`, then
  `dmesg | grep -iE "btusb|hci"`. The UGREEN `33fa:0012` needs the skip-quirk
  build shipped here.
* Builtin Bluetooth never appears as `hci` in the chroot — it is owned by the
  Android HAL. `11rbt status` explains it.

## Firmware

`mt7601u` needs `mt7601u.bin`. The kit installs it to
`/root/wlan/kosN/firmware`, `/lib/firmware` and (if writable)
`/sdcard/ksu11r/kosN/firmware`. If the adapter enumerates but never creates an
interface:

```sh
dmesg | grep -i mt7601u
cat /sys/module/firmware_class/parameters/path
```
