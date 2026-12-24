# Toolchain

## What you need

- A Linux host, x86_64 or aarch64, with podman or docker, about 40 GiB free for a kernel build and 20 GiB for a root filesystem. Building on an x86_64 host needs an aarch64 cross toolchain for the kernel, and `qemu-user-static` with binfmt for the root filesystem (or an aarch64 machine or CI runner).
- adb and fastboot (Android platform-tools) and a USB-C cable.
- A tablet with an unlocked bootloader. Magisk root on Android makes reading the device's own firmware and partitions easy, but nothing here requires it except where noted.

## Kernel builds

- The kernel is built in a pinned podman image with gcc 14.2.0 (nolibc, aarch64) and its own binutils. `--network=none`, a fixed `KBUILD_BUILD_*` and a fixed timestamp keep builds reproducible.
- Use `ccache` with `CCACHE_COMPILERCHECK=content`, so a rebuilt container with the same compiler keeps its cache. A config change still rebuilds a lot: PSI alone rebuilt about 9600 objects.
- Modules are signed with the build's key, so every module in an image must come from the same build as the kernel.
- The entry point on the 6.12 line is [`tools/tb371fc-devboot/devbuild.sh`](https://github.com/cyjin-yl/TB371FC-6.12/tree/main/tools/tb371fc-devboot). On a shared build host, run heavy jobs with `nice` and serialize them with a lock (`flock`).
- Each mainline line keeps its own copy of these scripts in its own repository.

## Boot images

- ABL boots AOSP boot image header v2: kernel `Image.gz` (or raw), ramdisk, DTB and cmdline. Use `pack-tb371fc-boot-v2.py`, or `tools/tb371fc-devboot/pack.sh` for the full image with modules.
- Keep the image under 99 MiB. The last 8 KiB of `recovery_a` holds the boot menu's settings block and the AVB footer.
- `dtbswap.py` swaps only the DTB inside an existing image, for DT-only experiments.

## Boot menu

`tb-bootmenu` (Rust, static musl, about 1 MB) is the pre-boot menu in `recovery_a`. It offers Android, card systems, fastboot, stock recovery and any Android boot image on the card (Ventoy-style, kexec).

- Input: volume keys, the keyboard cover and touch. Output: simplefb, or KMS after the display init.
- Build it with `cargo build --release --target aarch64-unknown-linux-musl`.
- **One start without a key press:** the menu reads `tb371fc-linux/bootmenu.once` on the card, deletes it, and starts what it names. [`tb-boot-next`](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/tools/tb-boot-next.sh) checks the name, writes the file and restarts; `-s` only writes it, no argument lists the choices.
  - Fedora: `sudo tb-boot-next android`
  - Android, root shell: `sh /mnt/media_rw/*/tb371fc-linux/tools/tb-boot-next.sh fedora`
- Source: [`tools/tb-bootmenu`](https://github.com/cyjin-yl/tb371fc-mainline/tree/main/tools/tb-bootmenu).

## Root filesystems

- Systems on the card are installed into partitions, not image files, so they can be upgraded in place (`dnf system-upgrade`). See [`rootfs/`](../rootfs/README.md) for the Fedora 45 builder and the card layout the boot menu expects.
- Distribution-independent hardware setup is kept as overlays: udev rules (touch calibration, keyboard hwdb), UCM2 audio profiles, services that mount firmware from the device's own partitions. Every distribution and kernel reuses them ([`rootfs/peripherals-overlay`](https://github.com/cyjin-yl/TB371FC-6.12/tree/main/rootfs/peripherals-overlay) in the 6.12 repository).
