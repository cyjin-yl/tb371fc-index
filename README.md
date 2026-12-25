# TB371FC index

This is the entry point for the Lenovo **TB371FC** port (Xiaoxin Pad Pro 12.7, 2023; Qualcomm **SM8250 / Snapdragon 870**). It points to every repository of the port and holds what they share: hardware facts, the toolchain, the way we test on the real device, and the pitfalls we have hit.

## Repositories

| Repository | What it is |
|---|---|
| [tb371fc-mainline](https://github.com/cyjin-yl/tb371fc-mainline) | **Current line.** The port on the newest mainline LTS kernel (7.3.y now, rebased to the 2026 LTS when it is named). Everything 6.12 does, plus the NPU. |
| [TB371FC-6.12](https://github.com/cyjin-yl/TB371FC-6.12) | The Linux 6.12 port: working baseline, history and research notes, and the boot tooling until it moves. Kept as reference and is not deleted. |
| [UniXNU-tb371fc](https://github.com/cyjin-yl/UniXNU-tb371fc) | UniXNU: macOS on XNU for this board, with Metal driving the Adreno 650 directly. |
| [sosetta](https://github.com/cyjin-yl/sosetta) | Standalone pure-Rust A64 static/runtime translator, `dyld_shared_cache` trimmer/sealer (`cache-cut`/`cache-seal`) and decision-table builder for Snapdragon 870 (SM8250). |
| [qemu-tb371fc](https://github.com/cyjin-yl/qemu-tb371fc) | QEMU machine model of the board, backed by real-device evidence. |
| tb371fc-index (this one) | Shared knowledge: [hardware](docs/hardware.md), [toolchain](docs/toolchain.md), [device testing](docs/device-testing.md), [pitfalls](docs/pitfalls.md), [root filesystems for the boot menu](rootfs/README.md) (Fedora 45 builder and card installer), [guide for authors of root filesystems](docs/rootfs-guide.md). |

## Where things stand (2026-12-24)

**Downloads:** the kernel with its modules, the boot menu and the changed Fedora packages are in the [releases of tb371fc-mainline](https://github.com/cyjin-yl/tb371fc-mainline/releases); a Fedora root is in the [releases here](https://github.com/cyjin-yl/tb371fc-index/releases). A finished boot image is not offered, because it holds the firmware of a tablet.

**Help wanted:** open work is sorted by area in the [issues of tb371fc-mainline](https://github.com/cyjin-yl/tb371fc-mainline/issues) (tablet, SELinux, charging and USB, stock differences, NPU, upstream) and in [issue 1 here](https://github.com/cyjin-yl/tb371fc-index/issues/1) (macOS).

| Area | State | Read |
|---|---|---|
| Linux on the tablet | Fedora/GNOME on 7.3.10. Display 144 Hz, touch, pen, cover, audio, Bluetooth, Wi-Fi, both cameras, 3 A charging and suspend work, and the sensor hub delivers values (automatic brightness, rotation with the keyboard off, the cover as a lid switch; waking untested). The vibration motor works. The fingerprint reader recognises the enrolled finger and refuses another one through our `libfprint` driver; it unlocks the lock screen. CPU 7 reaches 3.19 GHz, and a kernel clamp on the GNOME shell doubles the 1 % low of the desktop (12 to 25 fps, [frame pacing](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/frame-pacing.md)). | [mainline status](https://github.com/cyjin-yl/tb371fc-mainline#status), [handoff](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/handoff.md) |
| NPU | The DRM accel driver works on the tablet: `/dev/accel/accel0`, buffers, start, stop, recovery and loading at boot. **It runs networks** (2026-12-23): four networks compiled by the stock Android library and recorded there give the same bytes on Linux. Power levels 1 to 4 work (730 MHz at level 4, about twice as fast as before, 0 wrong bytes in 10,000 runs in a row). The [network format](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/npu-network-format.md) is described from inputs and outputs only; an [open compiler](https://github.com/cyjin-yl/tb371fc-mainline/tree/main/npu/compiler) written from it gives the stock compiler's bytes for 722 of 723 samples; a complete MobileNet v1 (0.25, 128x128) compiled by it runs on the NPU in 1.7 ms, and it and 25 smaller networks match the software reference in every byte. | [npu.md](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/npu.md) |
| Applications | Docker and Podman work, Flathub works, speech recognition runs 10 to 20 times faster than real time on the CPU; Cohere Transcribe 2.0 (2B) is an optional, more exact and slower second model. ggml on Vulkan hangs the GPU with Mesa 26.3 until MR 45517 is in ([measurements](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/asr-gpu.md)). | [containers.md](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/containers.md), [asr](https://github.com/cyjin-yl/tb371fc-mainline/tree/main/tools/asr) |
| QEMU | EL1 entry, Linux 7.3 GPU and display clock controllers and USB reset timing are merged. The Adreno 650 model runs the unchanged public firmware and now enough of the 3D, 2D and compute state for a complete Metal driver (#263 to #266 merged, the last with half float and R8 targets, derivatives and the shader instructions of the macOS compositor). | [qemu-tb371fc](https://github.com/cyjin-yl/qemu-tb371fc) |
| macOS (UniXNU) | On QEMU, launchd, Apple's daemons and a shell run, and **WindowServer shows the window of an application on the screen**, with the pointer of macOS (2026-12-25). loginwindow now runs from a RAM root of 2.1 GB and takes the normal login path, but there is no login screen yet: authd accepts SecurityAgent, which starts, draws the system symbols and builds the windows of the login screen, passes the storage service `storagekitd`, and has begun to draw its text; a finished picture has not been seen yet (help wanted: [issue 1](https://github.com/cyjin-yl/tb371fc-index/issues/1)). Passwords cannot be checked yet either. Nothing beyond the entry probe has run on the tablet. A first-light image can be started from the boot menu without flashing; the full path passes on QEMU twice, and the first try on the tablet is next ([runbook](https://github.com/cyjin-yl/UniXNU-tb371fc/blob/main/docs/ROUTE_A_TB371FC_FIRST_LIGHT.md)). | [UniXNU #171](https://github.com/cyjin-yl/UniXNU-tb371fc/pull/171), [#182](https://github.com/cyjin-yl/UniXNU-tb371fc/pull/182), [#184](https://github.com/cyjin-yl/UniXNU-tb371fc/pull/184), [#185](https://github.com/cyjin-yl/UniXNU-tb371fc/pull/185), [#186](https://github.com/cyjin-yl/UniXNU-tb371fc/pull/186), [what loginwindow needed](https://github.com/cyjin-yl/UniXNU-tb371fc/blob/main/docs/ROUTE_A_MACOS_METAL_BUNDLE.md) |
| Metal | **In a macOS guest on QEMU, Metal copies, clears, runs three compute kernels and draws a triangle with 0 wrong words and 0 wrong pixels** (2026-12-24). It is a native driver without Vulkan in between. Apple's system shaders compile offline (290 of 427 entry points). WindowServer composes a window with it, with the right colours. Nothing has run on the real GPU. | [state and next steps](https://github.com/cyjin-yl/UniXNU-tb371fc/blob/main/docs/ROUTE_A_MACOS_METAL_BUNDLE.md) |

This table is a summary; the linked page is right when they differ.

## Where knowledge goes

- Knowledge that is true for **every** kernel or OS (a chip's behaviour, a stock-Android fact, a safety rule, a build or test method) goes here.
- Knowledge about **one** code base (a patch, a driver's state, a build log) stays in that repository and is linked from here.
- Nothing device-unique is committed anywhere. That means no serial numbers, Wi-Fi or Bluetooth addresses, credentials, firmware blobs or images built from stock partitions. See [pitfalls](docs/pitfalls.md#privacy-and-licensing).

Links into TB371FC-6.12 point at `main`.

## Licence

Everything in this repository is our own work and is **AGPL-3.0-only**, see [LICENSE](LICENSE). There is no kernel code here: kernel patches, drivers and device trees are in the kernel repositories and stay under the GPL-2.0. The packages that `rootfs/fedora/build.sh` installs, and the hardware overlay from TB371FC-6.12, keep their own licences.
