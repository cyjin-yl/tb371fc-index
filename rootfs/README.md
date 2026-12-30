# Root filesystems for the TB371FC boot menu

The boot menu in `recovery_a` ([tb-bootmenu](https://github.com/cyjin-yl/tb371fc-mainline/tree/main/tools/tb-bootmenu)) starts systems that live on the microSD card. The card works like a cartridge: swap the card and you swap the systems on offer, while the tablet's own settings stay in `recovery_a`. This folder builds such a system and lays out a card for it. Fedora 45 is the first; the same contract fits any distribution.

## What the boot menu expects

| Item | Requirement |
|---|---|
| Card partition | exFAT, any number and size (menus before 2026-12-30: partition 1), holding `tb371fc-linux/entries/*.conf` (one file per system), `tb371fc-linux/images/` (any Android boot or recovery image) and `tb371fc-linux/logs/` (written by the menu) |
| Root partition | found by its entry's `root` line (`LABEL=`, `UUID=`, `PARTLABEL=` or a device such as `/dev/VG/LV`): a logical volume, which we recommend, or a partition; `rootfstype` and `rootflags` are passed to `mount` |
| `/sbin/init` | must exist in the root |
| Kernel | none in the root. The menu's kernel keeps running, and its signed modules are mounted read-only at `/usr/lib/modules/<release>` from RAM, so a module on the card can never mismatch the kernel |
| Firmware | the initramfs lends its device firmware read-only at `/usr/lib/firmware/updates/<release>`, the kernel's first search path. Everything else comes from the distribution's `linux-firmware` |
| `/mnt/sd` | if it exists, the card's exFAT partition is moved there, so the running system can edit entries |

An entry for the Fedora root (`fedora/fedora.conf`):

```text
title       Fedora Linux 45
sub         SD 卡 · btrfs
kind        sd
sort-key    10
root        LABEL=fedora-root
rootfstype  btrfs
rootflags   subvol=root,compress=zstd:1
```

## Recommended layout: LVM

Put the systems on logical volumes, and only the card partition outside:

| Partition | Content |
|---|---|
| 1 `tb371fc-card` | exFAT, 32 GiB by default: entries, boot images, disk images (a macOS root for UniXNU is such a file), logs |
| 2 `tb371fc-lvm` | volume group `tb371fc`: one volume per system, and free space |

- **Why.** With fixed partitions every byte is given away on the first day, and the exFAT partition cannot grow, because the root starts right behind it. Free space in a volume group goes to whoever needs it later, while the system runs.
- **Grow a system:** `sudo lvextend -L +20G tb371fc/fedora && sudo btrfs filesystem resize max /` (ext4: `lvextend -r`).
- **Add a system:** `sudo lvcreate -n debian -L 40G tb371fc`, fill it, and add an entry with `root /dev/tb371fc/debian`.
- **For your root:** install `lvm2` (its udev rules are needed), and name the root by `LABEL=` or `UUID=` in the entry and in `fstab`. Then the same image works on a volume and on a partition.
- Use plain (linear) volumes. The boot menu cannot start a root on a thin pool, a cache or RAID.
- **Requires a boot menu from 2026-12-30 or later** whose ramdisk was made with `LVM=` ([mkramdisk.sh](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/tools/mkramdisk.sh)). With an older one use `LVM=0`.

A card with the older layout keeps working; nothing has to be converted.

## Building

Run from this folder. `fedora/build.sh` runs as root in a Fedora 45 aarch64 environment and writes a compressed btrfs image, the entry, and the package list:

```sh
# hardware overlay: the udev rules, UCM2 profiles and services every system shares
read -r repo sha < <(grep -v '^#' fedora/OVERLAY_PIN)
git init -q overlay-src && git -C overlay-src fetch --depth 1 "$repo" "$sha" &&
  git -C overlay-src checkout FETCH_HEAD -- rootfs/peripherals-overlay

# on an aarch64 Linux host
podman run --rm -v "$PWD:/w:z" -w /w registry.fedoraproject.org/fedora:45 bash -c \
  'dnf5 -y install btrfs-progs zstd && fedora/build.sh overlay-src/rootfs/peripherals-overlay out'

# on x86_64: the same with --arch arm64, after installing qemu-user-static (binfmt); much slower
```

Without a suitable host, use the prebuilt image: the `rootfs-fedora` workflow builds every change on main on a native arm64 runner (about 10 minutes) and publishes `out/` as the [`fedora-45-latest` release](https://github.com/cyjin-yl/tb371fc-index/releases/tag/fedora-45-latest), downloadable without a GitHub login. It contains no device firmware and no credentials.

What goes in: `@core`, NetworkManager with Wi-Fi and Bluetooth, PipeWire with ALSA UCM, the Qualcomm remote-processor helpers (`qrtr`, `tqftpserv`; the protection-domain mapper is in the kernel), Mesa (freedreno and turnip), libcamera, CJK fonts, and a minimal GNOME (GNOME Shell has the on-screen keyboard built in) with Firefox. Edit `fedora/packages-*.txt` to change it. Names that the repositories don't have are listed in `out/missing.txt` rather than failing the build.

The root is configured with: no kernel package, and dnf told never to install one (`excludepkgs` in `/etc/dnf/dnf.conf`); SELinux disabled, because the kernels in the releases are built without it (how to switch it on with a newer kernel: [selinux.md](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/selinux.md)); the overlay's `tb-*` services enabled; SSH installed but disabled; the graphical target, with GNOME Initial Setup creating the first user on first boot.

`build.sh OVERLAY OUT LOCAL_DIR` copies `LOCAL_DIR` over the root last, for things that must not be in a public image: your SSH key, a Wi-Fi profile, firmware extracted from your tablet. Don't publish an image built with it.

## Boot reports and unattended tests

`common/` holds what every system built here gets. `tb-bootreport.service` writes a short report 90 s after the desktop starts to the card's exFAT partition, `tb371fc-linux/logs/boot-<os>-<time>.txt`: failed units, sessions, display and input devices, network, sound cards, remote processors and the boot's warnings. The kernel log goes to `logs/dmesg-last.txt`. It contains the bootloader's command line, which includes device identifiers, so it stays on the card. Android can read both files.

For a test boot without anyone at the tablet, create `tb371fc-linux/autotest` and set `tb371fc-linux/bootmenu.once` to the entry id (`fedora`). The menu starts Fedora once. The report deletes `autotest` and reboots, and the tablet goes back to Android.

To debug a boot without changing the root, put files under `tb371fc-linux/run/` on the card. The boot menu (from r52) copies them into `/run` and hands `/run` to the system, so systemd reads drop-ins from `run/systemd/system/` for as long as they stay on the card. For example, `run/systemd/system/tb-bootreport.service.d/journal.conf` with `ExecStartPre=-/bin/sh -c "journalctl -b --no-pager > /mnt/sd/tb371fc-linux/logs/journal-last.txt"` keeps the whole journal next to the report. The journal holds the bootloader's command line with device identifiers, so it stays on the card like `dmesg-last.txt`.

## Installing on a card

`install-card.sh DEVICE OUT` erases the card, creates the layout above, writes the image, grows it to its volume and puts the entry in place. `CARD_SIZE=64G` changes the size of the exFAT partition, `ROOT_SIZE=200G` that of the root (default: half of the volume group), and `LVM=0` makes partition 2 the root itself, for an older boot menu. Run it on any Linux with the card in a USB reader, or on Linux running on the tablet (the card is then `/dev/mmcblk0`).

From the tablet's Android instead (root needed; this also erases the card):

1. If Android uses the card as adopted storage or for apps, move everything off it first: Settings, Storage, the card, Format as portable; or `sm partition disk:179,0 public`.
2. Partition with Android's own `sgdisk`, an exFAT partition `tb371fc-card` of the size you want and a second one `fedora-root` for the rest (Android has no LVM tools, so this way gives the layout without LVM). Unmount the card first (`sm unmount`).
3. Stream the image from a computer: `zstd -dc fedora-root.btrfs.zst | adb exec-in su -c 'dd of=/dev/block/mmcblk0p2 bs=4M'`.
4. Format partition 1 as exFAT, and copy `fedora.conf` to `tb371fc-linux/entries/`. The first boot grows the btrfs filesystem to the partition (`x-systemd.growfs`).

## First boot and updates

- Choose Fedora in the boot menu. GNOME Initial Setup asks for language, Wi-Fi and the first user.
- `sudo dnf upgrade` and `sudo dnf system-upgrade` update the whole userspace. The kernel is updated by flashing a new `recovery_a`, never by dnf.
- Device firmware that is not in the initramfs comes from the tablet's own partitions at run time: the overlay's `tb-venus` mounts `modem_a` read-only for the video codec. Don't copy vendor firmware into a published image.

## Kernel requirements

A kernel that starts these roots needs `CONFIG_BTRFS_FS` (a module is fine: the initramfs loads it), and, to load Fedora's compressed `linux-firmware`, `CONFIG_FW_LOADER_COMPRESS` with `_XZ` and `_ZSTD`. The 6.12 r50 configuration has btrfs as a module but no firmware decompression yet: until it has, only the firmware in the initramfs is loadable.
