# TB371FC index

This is the entry point for the Lenovo **TB371FC** port (Xiaoxin Pad Pro 12.7, 2023; Qualcomm **SM8250 / Snapdragon 870**). It points to every repository of the port and holds what they share: hardware facts, the toolchain, the way we test on the real device, and the pitfalls we have hit.

## Repositories

| Repository | What it is |
|---|---|
| [tb371fc-mainline](https://github.com/cyjin-yl/tb371fc-mainline) | **Current line.** The port on the newest mainline LTS kernel (7.3.y now, rebased to the 2026 LTS when it is named). Everything 6.12 does, plus the NPU. |
| [TB371FC-6.12](https://github.com/cyjin-yl/TB371FC-6.12) | The Linux 6.12 port: working baseline, history and research notes, and the boot tooling until it moves. Kept as reference and is not deleted. |
| [UniXNU-tb371fc](https://github.com/cyjin-yl/UniXNU-tb371fc) | UniXNU (XNU-based) device port. |
| [qemu-tb371fc](https://github.com/cyjin-yl/qemu-tb371fc) | QEMU machine model of the board, backed by real-device evidence. |
| tb371fc-index (this one) | Shared knowledge: [hardware](docs/hardware.md), [toolchain](docs/toolchain.md), [device testing](docs/device-testing.md), [pitfalls](docs/pitfalls.md), [root filesystems for the boot menu](rootfs/README.md) (Fedora 45 builder and card installer). |

## Where knowledge goes

- Knowledge that is true for **every** kernel or OS (a chip's behaviour, a stock-Android fact, a safety rule, a build or test method) goes here.
- Knowledge about **one** code base (a patch, a driver's state, a build log) stays in that repository and is linked from here.
- Nothing device-unique is committed anywhere. That means no serial numbers, Wi-Fi or Bluetooth addresses, credentials, firmware blobs or images built from stock partitions. See [pitfalls](docs/pitfalls.md#privacy-and-licensing).

Links into TB371FC-6.12 point at `main`. Notes written since 2026-12-16 are on the branch `claude/loving-albattani-29n7oo` (PR #174) until it merges.
