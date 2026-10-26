# android-usb-radio-toolkit

Everything needed to give a **fresh OnePlus 11R** (Parrot Security aarch64
chroot) working USB Wi-Fi, USB Bluetooth and cellular data — including the
run-matched kernel modules, firmware and the always-on background layer.

Built and verified on a OnePlus 11R (SM8475) running a WildKernels-based
`5.10.236-android12-OP-WILD` kernel with `CONFIG_MODVERSIONS`.

```
usbwlan on            -> both dongles managed, NetworkManager + panel icons
usbwlan monitor wifi2 36 -> ready 5 GHz monitor interface
usbbt on              -> USB Bluetooth stack + hci up
cellwan on            -> cellular default route for the chroot
```

## Documentation

* **[USAGE.md](USAGE.md)** — complete command guide with recipes.
* [docs/DRIVERS.md](docs/DRIVERS.md) — module versions, load order, paths.
* [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) — symptoms and fixes.

## Related repos

* **[wifi-tools-phone-patches](https://github.com/iflyabd/wifi-tools-phone-patches)**
  — wifite, wifiphisher, fluxion, fern, kismet, wash, reaver, bully,
  hcxdumptool, bettercap and mdk4 patched for these two radios.
* **[airgeddon-phone](https://github.com/iflyabd/airgeddon-phone)** — patched
  airgeddon with the same radio rules.

## What you get

| Command | What it does |
|---|---|
| `usbwlan` | dual-adapter manager: load/unload drivers, managed/monitor, dual monitor, injection proof, USB speed, hotplug keeper, panel icons |
| `usbwlan-tray` | one panel Wi-Fi icon per adapter (left-click chooser, right-click menu) |
| `usbwlan-internet-ask` | opt-in prompt: route internet over USB Wi-Fi instead of cellular |
| `usbwlan-proxy` | tiny HTTP/CONNECT proxy on `127.0.0.1:18080` for Termux |
| `usbwlan-socks` | SOCKS5 proxy on `127.0.0.1:1080` (CONNECT + UDP ASSOCIATE) |
| `usbwlan-dnsfwd` | TCP→UDP DNS forwarder on `127.0.0.1:5353` for SocksDroid |
| `usbbt` | USB Bluetooth stack (btusb) + `hci` up/down/status |
| `11rwlan` | builtin Qualcomm Wi-Fi (qca6490) manager: on/off/monitor/status |
| `11rbt` | builtin Bluetooth truth table (it stays Android-owned) |
| `cellwan` | cellular (rmnet) default route + DNS + watchdog |
| `cellwan-watch` / `cellwan-repair` | keep the cellular bridge alive across handovers |
| `wlanpass` | hex → `wlan…` password helper |
| `airmon-ng` | deterministic shim (start/stop in place, correct name on stdout) |

## Supported hardware

| Device | USB ID | Driver | Bands | Notes |
|---|---|---|---|---|
| MT7601U | `148f:7601` | `mt7601u` | 2.4 GHz | full TX, including unicast management |
| D-Link DWA-185 (RTL8812BU) | `0bda:b812` | `88x2bu` | 2.4 + 5 GHz | broadcast TX; **unicast mgmt TX is dropped by the driver** |
| UGREEN BT 6.0 | `33fa:0012` | `btusb` + `btrtl` | — | udev rule opens permissions |
| Builtin Wi-Fi | — | `qca6490` (vendor) | 2.4 + 5 | mutually exclusive with the USB stack |
| Builtin BT | — | Android HAL | — | no BlueZ `hci` in the chroot |

The two radios can run at the same time. The rule that matters for attacks:
**anything that sends unicast management frames must run on the MT7601U.**
See the companion repo `airgeddon-phone`, where airgeddon swaps roles
automatically.

## Requirements

* OnePlus 11R with a kernel that matches the modules (`5.10.236-android12-OP-WILD`,
  `CONFIG_MODVERSIONS`, `CONFIG_CFI_CLANG`).
* Root inside the chroot (Parrot aarch64).
* `modinfo`, `insmod`, `iw`, `nmcli`, `NetworkManager`, `python3-gi`/GTK3 for the tray.
* OTG cable and, for two dongles at once, a **powered** hub.

## Install

```sh
git clone https://github.com/iflyabd/android-usb-radio-toolkit.git
cd android-usb-radio-toolkit
sudo ./install.sh --verify
```

The installer:

1. checks arch and kernel vermagic (refuses mismatched modules unless `--force`);
2. copies the 14 commands to `/usr/local/bin`;
3. copies the Wi-Fi modules to `/root/wlan/kosN` and the Bluetooth modules to
   `/root/wlan/kosN-bt` (the paths `usbwlan`/`usbbt` resolve by design);
4. installs the MT7601U firmware to `/root/wlan/kosN/firmware`, `/lib/firmware`
   and `/sdcard/ksu11r/kosN/firmware` (host-visible for `ueventd`);
5. installs `/etc/udev/rules.d/99-usbbt.rules` and the background layer
   (`/usr/local/bin/usb-radio-boot`);
6. appends the boot hook to `/root/jarvis/start_on_boot.sh` if that file exists.

Staged install (no hardware, useful for testing):

```sh
DESTDIR=/tmp/stage ./install.sh && DESTDIR=/tmp/stage ./verify.sh
```

## First run

```sh
usbwlan status          # what is plugged in, drivers, interfaces, NM state
usbwlan on              # drivers + managed + NetworkManager + one icon per adapter
```

`usbwlan on` asks whether to use USB Wi-Fi or keep cellular for internet. To
skip the question:

```sh
usbwlan on --wifi "MySSID"     # internet over wifi1 (MT7601U)
usbwlan on --wifi2 "MySSID"    # internet over wifi2 (DWA-185)
usbwlan on --cell              # keep cellular
```

Safest first bring-up after a fresh flash (no TX scan, no connect):

```sh
usbwlan on --wifi2 --force --no-scan --no-net
```

## usbwlan commands

| Command | Description |
|---|---|
| `on [--wifi [SSID]\|--wifi2 [SSID]\|--cell] [--force] [--no-scan] [--no-net]` | full bring-up: drivers, managed, NM, icons, internet choice |
| `off [wifi1\|wifi2\|all]` | disconnect + down, driver stays loaded (replug-safe) |
| `monitor [wifi1\|wifi2] [ch]` | monitor mode, NM-unmanaged; no channel = auto (DWA first) |
| `managed [wifi1\|wifi2]` | back to managed + NM + icon |
| `dual [ch1] [ch2]` | both adapters monitor (default 1 / 36) |
| `verify-tx [wifi1\|wifi2] [ch] [secs]` | **real** injection proof: injects on one radio, captures on the other |
| `inject [wifi1\|wifi2]` | `aireplay-ng --test` (probe responses only — can read 0/30 while TX is fine) |
| `speed` | USB link speed per adapter (12 Mb/s = brownout, TX dies) |
| `reload-wifi2` | driver-level DWA reset (rmmod + insmod in the proven order) |
| `cell` | switch the internet source back to cellular |
| `tray` / `icons` | (re)launch the per-adapter tray icons |
| `status` | device/driver/interface/NM/bands/capability report |
| `load-wifi1` / `load-wifi2` | driver-only load (no NM, no wpa, no interface flap) |
| `unload-wifi1` / `unload-wifi2` | unload that driver (cfg80211 kept) |
| `heal-wifi1` / `heal-wifi2` | re-apply the canonical rename and autosuspend pin |
| `watch [--interval N] [--once]` / `watch --stop` | hotplug keeper (runs at boot) |

## Bluetooth

```sh
usbbt on        # ecc -> ecdh_generic -> bluetooth -> btrtl/btintel/btbcm -> btusb -> rfcomm/bnep
usbbt status
usbbt off
```

The builtin controller stays owned by Android; `11rbt status` shows the truth
table. `11rwlan monitor` gives a passive monitor on the builtin radio (no
injection on `qca6490`).

## Cellular

```sh
cellwan on      # default route via the active rmnet, metric 500 (Wi-Fi wins)
cellwan status
cellwan off
```

`cellwan on` starts `cellwan-watch`, which repairs the bridge after handovers.
NetworkManager rewrites routes on connect/disconnect, so re-run `cellwan on`
after switching Wi-Fi.

## Drivers

| File | Module | Size (installed) | Source |
|---|---|---|---|
| `drivers/wifi/88x2bu.ko` | `88x2bu` | 6.4 MB | morrownr/88x2bu-20210702, `v5.13.1-20-gbd7c7eb9d`, built for this kernel |
| `drivers/wifi/cfg80211.ko` | `cfg80211` | 1.9 MB | kernel 5.10.236 tree |
| `drivers/wifi/mac80211.ko` | `mac80211` | 1.9 MB | kernel 5.10.236 tree |
| `drivers/wifi/mt7601u.ko` | `mt7601u` | 266 KB | kernel 5.10.236 tree |
| `drivers/bt/*.ko` | `bluetooth`, `btusb`, `btrtl`, `btintel`, `btbcm`, `rfcomm`, `bnep`, `ecc`, `ecdh_generic` | 1.7 MB total | kernel 5.10.236 tree |
| `firmware/mt7601u.bin` | — | 45 KB | linux-firmware |

All modules carry `vermagic: 5.10.236-android12-OP-WILD SMP preempt mod_unload
modversions aarch64`. Debug sections were stripped (`--strip-debug` only; the
symbol table and `__versions` CRC section are intact), which is why the files
are small enough for git — the originals are 168 MB / 37 MB / 17 MB.

**Load order is not optional:**

```
cfg80211 -> mac80211 -> mt7601u -> 88x2bu
```

Loading an out-of-tree driver against the vendor `cfg80211` trips
`__cfi_check_fail` and panics the phone. `usbwlan` enforces the order and
refuses to continue if the vendor `cfg80211` survived the swap.

Details: [`docs/DRIVERS.md`](docs/DRIVERS.md).

## Background layer

`background/` is the always-on part, installed by `install.sh`:

| File | Installed to | Purpose |
|---|---|---|
| `99-usbbt.rules` | `/etc/udev/rules.d/` | open permissions for USB Bluetooth, auto `hciconfig up` |
| `usb-radio-boot` | `/usr/local/bin/` | starts the hotplug keeper and the panel icons; never loads drivers |

`usb-radio-boot` is intentionally conservative: the USB stack replaces the
vendor `cfg80211`, so that swap only ever happens on an explicit `usbwlan on`.
The background layer just keeps names, icons and hotplug working.

## Troubleshooting

See [`docs/TROUBLESHOOTING.md`](docs/TROUBLESHOOTING.md). The short version:

* **`usbwlan status` says no adapter** — check `lsusb`; replug; `usbwlan speed`
  showing 12 Mb/s means a brownout (move the dongle to another hub port, use a
  powered hub).
* **`wlan0` instead of `usbwlan0/1`** — `usbwlan heal-wifi1` / `heal-wifi2`.
* **nmcli shows `unavailable`** — the NM supplicant died: `usbwlan managed --wifi1`
  restarts it.
* **DWA cannot connect to a network** — expected: the driver drops unicast
  management TX, so it cannot associate. Use the MT7601U as a client.
* **Kernel panic after loading a module** — wrong kernel or wrong order; reboot,
  then use `usbwlan load-wifi2` (driver-only) first.

## Verify / uninstall

```sh
./verify.sh          # read-only: files, vermagic, checksums, hardware, modules, NM
sudo ./uninstall.sh  # removes tools/modules/firmware; loaded modules stay until reboot
```

## Repo layout

```
bin/                    14 commands
drivers/wifi/           cfg80211, mac80211, mt7601u, 88x2bu
drivers/bt/             bluetooth stack modules
drivers/SHA256SUMS      checksums of the shipped binaries
firmware/mt7601u.bin
background/             udev rule + boot/hotplug layer
docs/                   driver notes, troubleshooting
install.sh verify.sh uninstall.sh
```

## License

Kernel modules are GPL-2.0 (they link against the kernel); the Realtek driver is
GPL-2.0/BSD as published by Realtek/morrownr. The helper scripts are released
under GPL-2.0 as well.
