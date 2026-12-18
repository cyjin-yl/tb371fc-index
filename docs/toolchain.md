# Toolchain

## Machines

| Machine | Role |
|---|---|
| Build workstation (`doesworkstation`) | All heavy builds and image packing, under `/tank/hot/tb371fc-work`. It has the pinned build container, the shared ccache and root adb for the tablet on USB. |
| PVE host (`doesvm`) | Hosts the VMs and `/tank` storage. **No builds or heavy jobs there.** Archives live in `/tank/archive` (shared with the workstation over virtiofs). |
| The tablet | Stock Android with Magisk root and Termux. It runs the remote-control relay, and also boots test images from `recovery_a`. |

## Kernel builds

- The kernel is built in a pinned podman image with gcc 14.2.0 (nolibc, aarch64) and its own binutils. `--network=none`, a fixed `KBUILD_BUILD_*` and a fixed timestamp keep builds reproducible.
- `ccache` is shared across builds (`/tank/hot/tb371fc-work/.ccache-gcc14-aarch64`, with `CCACHE_COMPILERCHECK=content`). A config change still rebuilds a lot: PSI alone rebuilt about 9600 objects.
- Modules are signed with the build's key, so every module in an image must come from the same build as the kernel.
- The entry point on the 6.12 line is [`tools/tb371fc-devboot/devbuild.sh`](https://github.com/cyjin-yl/TB371FC-6.12/tree/main/tools/tb371fc-devboot). The workstation is shared, so heavy jobs run with `nice` and take the build lock (`flock`).
- Each mainline line keeps its own copy of these scripts in its own repository.

## Boot images

- ABL boots AOSP boot image header v2: kernel `Image.gz` (or raw), ramdisk, DTB and cmdline. Use `pack-tb371fc-boot-v2.py`, or `tools/tb371fc-devboot/pack.sh` for the full image with modules.
- Keep the image under 99 MiB. The last 8 KiB of `recovery_a` holds the boot menu's settings block and the AVB footer.
- `dtbswap.py` swaps only the DTB inside an existing image, for DT-only experiments.

## Boot menu

`tb-bootmenu` (Rust, static musl, about 1 MB) is the pre-boot menu in `recovery_a`. It offers Android, card systems, fastboot, stock recovery and any Android boot image on the card (Ventoy-style, kexec).

- Input: volume keys, the keyboard cover and touch. Output: simplefb, or KMS after the display init.
- Build it with `cargo build --release --target aarch64-unknown-linux-musl`.
- Source: [`tools/tb-bootmenu`](https://github.com/cyjin-yl/TB371FC-6.12/tree/main/tools/tb-bootmenu) (on the 6.12 work branch until merged).

## Root filesystems

- The current daily test system is Debian with GNOME, as an image file on the card.
- Planned: Fedora 45 aarch64 installed directly on SD partitions, so it can be upgraded with `dnf system-upgrade`. Boot it via a BLS entry with `root=PARTLABEL=…`.
- Distribution-independent hardware setup is kept as overlays: udev rules (touch calibration, keyboard hwdb), UCM2 audio profiles and firmware paths. Every distribution and kernel reuses them.
