# Driver notes

## Why these modules

The phone's stock (vendor) `cfg80211` is built for the Qualcomm `qca6490` driver
and **cannot** be used by out-of-tree drivers. Loading `88x2bu` or `mt7601u`
against the vendor `cfg80211` trips `__cfi_check_fail` and hard-resets the phone
(seen twice, 2026-10-16). The kit therefore ships a matched set:

```
cfg80211.ko   <- from the same 5.10.236 tree
mac80211.ko   <- from the same tree
mt7601u.ko    <- from the same tree
88x2bu.ko     <- out-of-tree Realtek driver, built against that tree
```

The USB stack and the vendor stack are mutually exclusive: `usbwlan on` swaps
the vendor stack out (builtin Wi-Fi is then down until reboot) and refuses to
continue if a vendor `cfg80211` is still resident.

## Versions

| Module | Version / srcversion | Built for |
|---|---|---|
| `88x2bu` | `v5.13.1-20-gbd7c7eb9d.20210702_COEX20210316-18317b7b`, srcversion `439C10527692D9CC374440F` | 5.10.236-android12-OP-WILD |
| `cfg80211` / `mac80211` / `mt7601u` | kernel 5.10.236 | 5.10.236-android12-OP-WILD |
| `bluetooth` stack | kernel 5.10.236 | 5.10.236-android12-OP-WILD |

`88x2bu` source: <https://github.com/morrownr/88x2bu-20210702> at commit
`d31ffa8` ("remove depreciated CLEAN capability"), built with the phone's
kernel config. The `btusb.ko` in this kit carries the skip-quirk patch for the
UGREEN `33fa:0012` adapter.

Vermagic of every shipped module:

```
5.10.236-android12-OP-WILD SMP preempt mod_unload modversions aarch64
```

`install.sh` compares this with `uname -r` and refuses to install on a
different kernel unless `--force` is given. On a different kernel the modules
will not load at all — rebuild them instead.

## Sizes and stripping

The original modules are built with debug info: `88x2bu.ko` is 168 MB,
`mac80211.ko` 37 MB, `cfg80211.ko` 17 MB. They were stripped with
`aarch64-linux-gnu-strip --strip-debug`, which removes only DWARF sections.
The symbol table and the `__versions` CRC section (needed for
`CONFIG_MODVERSIONS`) are untouched, so the modules load exactly like the
originals. Verified section by section: every allocated section
(`.text`, `.rodata`, `.data`, `__bug_table`, `__jump_table`, `.altinstructions`,
`.plt`) is byte-identical to the unstripped originals. `drivers/SHA256SUMS`
covers the shipped files.

## Load order

```
cfg80211 -> mac80211 -> mt7601u -> 88x2bu
```

`88x2bu` last, always. `usbwlan load-wifi1|load-wifi2` implement this and skip
anything already loaded; `usbwlan reload-wifi2` does a full rmmod/insmod cycle
in the same order.

## Why `/root/wlan/kosN`

`usbwlan` resolves modules from (in order):

```
/root/wlan/kosN
~/Desktop/androfiles/ksu11r/kosN
/sdcard/ksu11r/kosN
/proc/1/root/data/media/0/ksu11r/kosN
```

The first is chroot-local and always present, which avoids FUSE/exec problems
when `insmod` reads from `/sdcard`. `install.sh` populates it, so the other
paths are only used when the kit was copied from a previous install.

Firmware is resolved separately: `ueventd` runs on the host, so a
host-visible copy under `/sdcard/ksu11r/kosN/firmware` is preferred, with
`/root/wlan/kosN/firmware` as the fallback. `usbwlan` points the kernel's
`firmware_class.path` at whichever exists.

## Bluetooth

`usbbt on` loads:

```
ecc -> ecdh_generic -> bluetooth -> btrtl / btintel / btbcm -> btusb -> rfcomm -> bnep
```

`rfcomm`/`bnep` are best-effort (OBEX file push and PAN). The builtin
controller is owned by the Android HAL and has no BlueZ `hci` in the chroot;
`11rbt status` prints that truth table.
