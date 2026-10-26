# Background layer

The always-on part of the toolkit. Installed by `install.sh`:

| File | Installed to | Purpose |
|---|---|---|
| `99-usbbt.rules` | `/etc/udev/rules.d/` | USB Bluetooth: open permissions (`MODE=0666`, `GROUP=plugdev`) and `hciconfig up` when an `hci` appears |
| `usb-radio-boot` | `/usr/local/bin/` | starts `usbwlan watch` (hotplug keeper) and the per-adapter panel icons |

`usb-radio-boot` never loads a driver. The USB stack replaces the vendor
`cfg80211`, and that swap is destructive for the builtin radio, so it is only
ever done by an explicit `usbwlan on` (or `load-wifi1/2` for a driver-only
probe).

Call it from whatever starts the chroot:

```sh
/usr/local/bin/usb-radio-boot &
```

`install.sh` appends exactly that line to `/root/jarvis/start_on_boot.sh` when
the file exists. Logs go to `/tmp/usb-radio-boot.log`.

What `usbwlan watch` does:

* renames a replugged dongle back to `usbwlan0` / `usbwlan1`;
* relaunches the panel icon for that adapter;
* does not touch drivers, NetworkManager profiles or interface modes.
