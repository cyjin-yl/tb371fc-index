#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
# Partition a microSD card for the TB371FC boot menu and install a built root.
#
#   install-card.sh DEVICE BUILD_DIR
#
# DEVICE is the whole card (/dev/sdX in a USB reader, /dev/mmcblkN on a Linux
# that runs on the tablet). BUILD_DIR is build.sh's output. EVERYTHING ON THE
# CARD IS ERASED. Set YES=DEVICE to skip the typed confirmation.
#
# Layout (GPT):
#   1  tb371fc-card  exFAT  8 GiB   tb371fc-linux/: boot entries, images, logs
#   2  fedora-root   btrfs  rest    subvolume `root`
set -euo pipefail
[ $# -eq 2 ] || { sed -n '4p' "$0"; exit 2; }
dev=$1; build=$2
[ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 1; }
[ -b "$dev" ] && [ "$(lsblk -dno TYPE "$dev")" = disk ] || { echo "$dev is not a whole disk" >&2; exit 1; }
[ -f "$build/fedora-root.btrfs.zst" ] && [ -f "$build/fedora.conf" ] || { echo "$build is not a build output" >&2; exit 1; }
( cd "$build" && sha256sum -c --quiet SHA256SUMS )
for t in sgdisk mkfs.exfat zstd btrfs partprobe; do command -v $t >/dev/null || { echo "missing $t" >&2; exit 1; }; done
if lsblk -nro MOUNTPOINTS "$dev" | grep -q .; then echo "$dev has mounted partitions; unmount them first" >&2; exit 1; fi

lsblk -o NAME,SIZE,MODEL,FSTYPE,LABEL "$dev"
if [ "${YES:-}" != "$dev" ]; then
	read -r -p "Erase all of $dev? Type its path to continue: " ans
	[ "$ans" = "$dev" ] || { echo "not confirmed"; exit 1; }
fi

case $dev in *[0-9]) p=${dev}p ;; *) p=$dev ;; esac
sgdisk --zap-all "$dev"
sgdisk -n1:0:+8G -t1:0700 -c1:tb371fc-card -n2:0:0 -t2:8300 -c2:fedora-root "$dev"
partprobe "$dev"; udevadm settle 2>/dev/null || sleep 2

mkfs.exfat -L TB371FC "${p}1"
zstd -dc "$build/fedora-root.btrfs.zst" | dd of="${p}2" bs=4M conv=fsync status=progress

m=$(mktemp -d)
mount -o subvol=/ "${p}2" "$m" && btrfs filesystem resize max "$m" && umount "$m"
mount "${p}1" "$m"
mkdir -p "$m/tb371fc-linux/entries" "$m/tb371fc-linux/images"
cp "$build/fedora.conf" "$m/tb371fc-linux/entries/"
umount "$m"; rmdir "$m"; sync
echo "card ready: entries/fedora.conf on ${p}1, root on ${p}2"
