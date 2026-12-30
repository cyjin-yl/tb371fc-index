#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
# Build a Fedora root filesystem for the TB371FC boot menu.
#
#   build.sh OVERLAY_DIR OUT_DIR [LOCAL_DIR]
#
# Runs as root (it uses chroot) inside a Fedora 45 aarch64 environment: an aarch64 machine, a
# `fedora:45` container on one, or the same container under qemu-user on x86_64.
# OVERLAY_DIR is the shared hardware overlay (see OVERLAY_PIN). LOCAL_DIR, if
# given, is copied over the root last: put your own additions there (SSH keys,
# Wi-Fi profiles, firmware you extracted). Never publish an image built with it.
#
# OUT_DIR gets: fedora-root.btrfs.zst (a btrfs filesystem image whose subvolume
# `root` is the system), fedora.conf (the boot menu entry), packages.txt (what
# was installed), missing.txt (requested names the repositories did not have).
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
[ $# -ge 2 ] || { sed -n '4p' "$0"; exit 2; }
overlay=$(realpath "$1")
out=$(realpath -m "$2")
local_dir=${3:+$(realpath "$3")}
releasever=${RELEASEVER:-45}

[ "$(uname -m)" = aarch64 ] || { echo "needs an aarch64 environment (native or qemu-user)" >&2; exit 1; }
[ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 1; }
[ -d "$overlay/etc" ] || { echo "$overlay is not the overlay" >&2; exit 1; }
[ ! -e "$out" ] || { echo "$out exists" >&2; exit 1; }

stage=$out.tmp
rm -rf "$stage"
root=$stage/root
mkdir -p "$root"

# --- packages ---------------------------------------------------------------
mapfile -t pkgs < <(sed -e 's/#.*//' -e '/^\s*$/d' "$here"/packages-*.txt)
# No kernel or bootloader: the menu's kernel and its modules are lent to the
# root at boot.
exclude='kernel,kernel-core,kernel-modules*,kernel-uki*,grub2*,shim*'
dnf5 -y --installroot="$root" --use-host-config --releasever="$releasever" \
	--setopt=install_weak_deps=False --setopt=skip_unavailable=True \
	--exclude="$exclude" install "${pkgs[@]}" 2>&1 | tee "$stage/dnf.log"
grep -oP '(?<=No match for argument: )\S+' "$stage/dnf.log" | sort -u > "$stage/missing.txt" || true

# Weak dependencies are skipped, so a package that is only recommended can go
# missing without an error. These files must exist for a graphical login.
for f in usr/lib64/security/pam_systemd.so usr/lib/systemd/user/dbus.socket usr/libexec/gdm-wayland-session; do
	[ -e "$root/$f" ] || { echo "root lacks /$f (a weak dependency? list its package in packages-*.txt)" >&2; exit 1; }
done

# keep dnf from ever pulling a kernel into this root
# and nothing for GPUs this tablet does not have (Adreno only). dnf keeps
# Fedora's default of installing weak dependencies in the booted system: the
# GDM black screen (missing systemd-pam) showed what skipping them costs. But a
# recommendation for AMD/NVIDIA/Intel GPU tools (btop recommends rocm-smi) is
# never useful here, and an excluded weak dependency is simply skipped.
printf '\n# TB371FC: the kernel comes from the boot menu (recovery_a); no AMD/NVIDIA/Intel GPU stacks\nexcludepkgs=%s rocm* hip-* nvidia-* xorg-x11-drv-nvidia* intel-gpu-tools intel-compute-runtime\n' "$exclude" >> "$root/etc/dnf/dnf.conf"

# --- hardware overlay -------------------------------------------------------
# Fedora merged sbin into bin (/usr/local/sbin is a symlink): merge through
# directory symlinks instead of replacing them
merge() { tar -C "$1" -cf - . | tar -C "$root" -xf - --keep-directory-symlink --no-same-owner; }
merge "$overlay"
# The overlay is older than this kernel. These parts of it have a standard
# replacement: Fedora's zram-generator, the address in the device tree, GNOME.
for f in tb-zram tb-bt-address tb-powerkey; do
	find "$root/etc/systemd" "$root/usr/local/bin" "$root/usr/local/sbin/" \( -name "$f" -o -name "$f.service" \) -delete
done
# distribution-independent pieces of this folder (boot report)
merge "$here/../common"
# the overlay's Firefox defaults are written for Debian's firefox-esr path
if [ -d "$root/usr/lib/firefox-esr" ]; then
	mkdir -p "$root/usr/lib64/firefox/browser/defaults/preferences"
	cp -a "$root/usr/lib/firefox-esr/browser/defaults/preferences/." "$root/usr/lib64/firefox/browser/defaults/preferences/"
	rm -rf "$root/usr/lib/firefox-esr"
fi

# --- system configuration ---------------------------------------------------
cat > "$root/etc/fstab" <<'F'
# The boot menu mounts / before switch_root; this line lets systemd remount and grow it.
# LABEL is the file system's own, so it holds for an LVM volume and for a partition.
LABEL=fedora-root  /  btrfs  subvol=root,noatime,compress=zstd:1,x-systemd.growfs  0 0
# The card's exFAT partition (tb371fc-linux/: boot entries, logs) is moved to /mnt/sd by the boot menu.
F
mkdir -p "$root/mnt/sd"
echo tb371fc > "$root/etc/hostname"
# the kernels in the releases are built without SELinux; with a newer one see docs/selinux.md in tb371fc-mainline
sed -i 's/^SELINUX=.*/SELINUX=disabled/' "$root/etc/selinux/config" 2>/dev/null || true

enable=(NetworkManager bluetooth chronyd tqftpserv gdm)
for u in "$root"/etc/systemd/system/tb-*.service; do
	grep -q '^\[Install\]' "$u" && enable+=("$(basename "$u")")
done
for u in "${enable[@]}"; do
	[ -e "$root/usr/lib/systemd/system/${u%.service}.service" ] || [ -e "$root/etc/systemd/system/${u%.service}.service" ] || { echo "skip $u (not installed)"; continue; }
	chroot "$root" systemctl enable "$u"
done
chroot "$root" systemctl set-default graphical.target
chroot "$root" systemctl disable sshd 2>/dev/null || true   # opt in with LOCAL_DIR

[ -z "$local_dir" ] || merge "$local_dir"
# the overlay adds hwdb entries (pen, keyboard cover)
chroot "$root" systemd-hwdb update || echo "hwdb not built here; systemd-hwdb-update.service builds it on first boot"

rpm --root="$root" -qa --qf '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}\n' | sort > "$stage/packages.txt"
dnf5 --installroot="$root" --use-host-config --releasever="$releasever" clean all >/dev/null
rm -rf "$root"/var/cache/dnf/* "$root"/var/log/dnf*

# --- filesystem image -------------------------------------------------------
# btrfs-progs builds the filesystem straight from the directory, with `root`
# as a subvolume, then shrinks the file to fit. The installer grows it to the
# partition, and x-systemd.growfs keeps it grown.
img=$stage/fedora-root.btrfs
rm -f "$img"; truncate -s 32G "$img"
mkdir -p "$stage/top"; mv "$root" "$stage/top/root"
mkfs.btrfs -q -f -L fedora-root --rootdir "$stage/top" --subvol root --compress zstd:3 --shrink "$img"
zstd -q -T0 -10 --rm "$img"

mkdir -p "$out"
mv "$img.zst" "$stage/packages.txt" "$stage/missing.txt" "$out/"
cp "$here/fedora.conf" "$out/"
( cd "$out" && sha256sum fedora-root.btrfs.zst > SHA256SUMS )
rm -rf "$stage"
echo "done: $out"; [ -s "$out/missing.txt" ] && { echo "not in the repositories:"; cat "$out/missing.txt"; } || true
