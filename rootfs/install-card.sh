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
#   1  tb371fc-card  exFAT  CARD_SIZE   tb371fc-linux/: boot entries, images, logs
#   2  tb371fc-lvm   LVM    the rest    volume group tb371fc
#        tb371fc/fedora  btrfs  ROOT_SIZE   subvolume `root`; the rest stays free
#
# Environment:
#   CARD_SIZE  size of the exFAT partition (default 32G, 8G on cards below 100 GB)
#   ROOT_SIZE  size of the root volume, in lvcreate's -L or -l form (default 50%FREE).
#              Free space is there to grow a system or to add one; both work while it runs.
#   LVM=0      no LVM: partition 2 is fedora-root itself. For boot menus from before
#              2026-12-30, which do not know LVM
set -euo pipefail
[ $# -eq 2 ] || { sed -n '4p' "$0"; exit 2; }
dev=$1; build=$2
[ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 1; }
[ -b "$dev" ] && [ "$(lsblk -dno TYPE "$dev")" = disk ] || { echo "$dev is not a whole disk" >&2; exit 1; }
[ -f "$build/fedora-root.btrfs.zst" ] && [ -f "$build/fedora.conf" ] || { echo "$build is not a build output" >&2; exit 1; }
( cd "$build" && sha256sum -c --quiet SHA256SUMS )
LVM=${LVM:-1}
case ${ROOT_SIZE:=50%FREE} in *%*) root_size=(-l "$ROOT_SIZE") ;; *) root_size=(-L "$ROOT_SIZE") ;; esac
tools="sgdisk mkfs.exfat zstd btrfs partprobe"
[ "$LVM" = 0 ] || tools="$tools pvcreate vgcreate lvcreate vgchange vgs"
for t in $tools; do command -v $t >/dev/null || { echo "missing $t" >&2; exit 1; }; done
if lsblk -nro MOUNTPOINTS "$dev" | grep -q .; then echo "$dev has mounted partitions; unmount them first" >&2; exit 1; fi

# a volume group of this name in the computer (or of a card left active) would get in the way
if [ "$LVM" != 0 ] && vgs tb371fc >/dev/null 2>&1; then
	echo "a volume group tb371fc exists already; if it is on this card: vgremove tb371fc" >&2; exit 1
fi
if [ -z "${CARD_SIZE:-}" ]; then
	[ "$(blockdev --getsize64 "$dev")" -ge 100000000000 ] && CARD_SIZE=32G || CARD_SIZE=8G
fi

lsblk -o NAME,SIZE,MODEL,FSTYPE,LABEL "$dev"
if [ "${YES:-}" != "$dev" ]; then
	read -r -p "Erase all of $dev? Type its path to continue: " ans
	[ "$ans" = "$dev" ] || { echo "not confirmed"; exit 1; }
fi

case $dev in *[0-9]) p=${dev}p ;; *) p=$dev ;; esac
sgdisk --zap-all "$dev"
if [ "$LVM" = 0 ]; then second=(-t2:8300 -c2:fedora-root); else second=(-t2:8e00 -c2:tb371fc-lvm); fi
sgdisk -n1:0:+"$CARD_SIZE" -t1:0700 -c1:tb371fc-card -n2:0:0 "${second[@]}" "$dev"
partprobe "$dev"; udevadm settle 2>/dev/null || sleep 2

mkfs.exfat -L TB371FC "${p}1"
r=${p}2
if [ "$LVM" != 0 ]; then
	wipefs -aq "$r"
	pvcreate "$r"
	vgcreate tb371fc "$r"
	lvcreate -y -n fedora "${root_size[@]}" tb371fc
	r=/dev/tb371fc/fedora
fi
zstd -dc "$build/fedora-root.btrfs.zst" | dd of="$r" bs=4M conv=fsync status=progress

m=$(mktemp -d)
mount -o subvol=/ "$r" "$m" && btrfs filesystem resize max "$m" && umount "$m"
mount "${p}1" "$m"
mkdir -p "$m/tb371fc-linux/entries" "$m/tb371fc-linux/images"
cp "$build/fedora.conf" "$m/tb371fc-linux/entries/"
umount "$m"; rmdir "$m"; sync
[ "$LVM" = 0 ] || vgchange -an tb371fc   # so that the card can be taken out
echo "card ready: entries/fedora.conf on ${p}1, root on $r"
