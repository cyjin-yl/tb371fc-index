# TB371FC fidelity matrix and Issue #1 handoff

Snapshot through 2026-12-30 for QEMU `-M tb371fc`, Windows on Arm and UniXNU.
Each row links the merged PR and its merge commit. Dates are UTC. Runtime
observations come from the linked PRs and issue. No new guest or tablet run
was performed for this update.

## QEMU board and Adreno 650

| Area | Merged PR | Date (UTC) | Merge SHA | Coverage and limits |
| --- | --- | --- | --- | --- |
| CPU model | [QEMU #305](https://github.com/cyjin-yl/qemu-tb371fc/pull/305) | 2026-12-30 | [`18dc809bc563`](https://github.com/cyjin-yl/qemu-tb371fc/commit/18dc809bc5634aa842a00d72264fdc9a6e982144) | Sets `MPIDR_EL1.MT` on Cortex-A55, Kryo 585 Silver and Cortex-A77. DT and PSCI keep the bare affinity. Per-core EL1 values on CPUs 1–7 and physical cache geometry remain unmeasured. |
| Device tree audit | [QEMU #306](https://github.com/cyjin-yl/qemu-tb371fc/pull/306) | 2026-12-30 | [`71a951fa78ee`](https://github.com/cyjin-yl/qemu-tb371fc/commit/71a951fa78ee8b285f2e4ca2a027fee2a25f7fdd) | The [stock Android comparison](https://github.com/cyjin-yl/qemu-tb371fc/blob/71a951fa78ee8b285f2e4ca2a027fee2a25f7fdd/tb371fc/docs/generated-dt-gaps.md) at `e12448851f83` found 12 default and five opt-in counterparts among 464 direct `/soc` children. The 447 remaining paths count missing descriptions, some sharing addresses. They do not measure device functionality. |
| TLMM | [QEMU #309](https://github.com/cyjin-yl/qemu-tb371fc/pull/309) | 2026-12-30 | [`0f0abfd75211`](https://github.com/cyjin-yl/qemu-tb371fc/commit/0f0abfd75211b219be379e3fc7b451e36469c46f) | The pin-map audit matched 180 pin offsets and mux positions against kernel sources. Model behavior is unchanged. Reset values, PDC wake routing and 29 of 47 GPIO consumers, including SDCC2 power GPIO 75, remain gaps. |
| SPMI / PMIC / ADC5 | [QEMU #307](https://github.com/cyjin-yl/qemu-tb371fc/pull/307) | 2026-12-30 | [`8c74388c33ef`](https://github.com/cyjin-yl/qemu-tb371fc/commit/8c74388c33ef427eb7a812f661a5b5c78a4360d0) | Opt-in `spmi-captured-slice-reference` covers five measured PON, GPIO6 and ADC5 endpoints and two ADC channels. The default reference profile is unchanged. Full PMIC emulation and native APID table loading remain open. |
| WCD938x audio | [QEMU #308](https://github.com/cyjin-yl/qemu-tb371fc/pull/308) | 2026-12-30 | [`8bfe64837e8f`](https://github.com/cyjin-yl/qemu-tb371fc/commit/8bfe64837e8fe2871ab7fe371a1bce43374c23d2) | Opt-in `wcd938x-reference` declares DT nodes and read-only QOM objects only. Audio MMIO still aborts. There are no codec interrupts or audio streams. |
| SDCC2 / microSD root | [QEMU #312](https://github.com/cyjin-yl/qemu-tb371fc/pull/312) | 2026-12-30 | [`d95f276bd240`](https://github.com/cyjin-yl/qemu-tb371fc/commit/d95f276bd2406096d854d11e7c3870f1c1d0d22e) | Adds IRQs, clocks and card detect to the opt-in Linux DT path. With external UEFI, Linux mounted `/dev/mmcblk0p2` read-only as ext4 at EL1 and EL2 in TCG. This covers the emulated slot. |
| A650 compute | [QEMU #310](https://github.com/cyjin-yl/qemu-tb371fc/pull/310) | 2026-12-30 | [`f3a14f697745`](https://github.com/cyjin-yl/qemu-tb371fc/commit/f3a14f697745f3fddb380cbec92e50ed2e2cfffd) | Dispatch tests cover partial shader preload, bindless prefetch validation and shared push constants. Guest compositor blur remains unverified. |
| A650 raster and faults | [QEMU #311](https://github.com/cyjin-yl/qemu-tb371fc/pull/311) | 2026-12-30 | [`ee5e618c0698`](https://github.com/cyjin-yl/qemu-tb371fc/commit/ee5e618c0698f14dab0cff1b805764c6f73ae235) | Supports tiled R16F render targets, blending and fast clears. A raster fault at `PC_DRAW_CMD` preserves the original interrupt without a second microcode error. The SQE still halts on failure. |
| A650 fragment sampling | [QEMU #313](https://github.com/cyjin-yl/qemu-tb371fc/pull/313) | 2026-12-30 | [`a89a64fc1294`](https://github.com/cyjin-yl/qemu-tb371fc/commit/a89a64fc1294ae3e8a9723d952e22567f0203a65) | Reads single-level R16F textures with tiled addressing and UBWC clear flags. R16F mip chains and sRGB descriptors remain rejected. See the [login replay](#issue-1-handoff) below. |

Audio enumeration still needs the chain from ADSP PAS/GLINK/APR through
`q6afecc`, the LPASS macro and the SoundWire master to the slave protocol.
The WCD938x declarations alone cannot enumerate the codec in a guest.

## Windows on Arm

| Area | Merged PR | Date (UTC) | Merge SHA | Coverage and limits |
| --- | --- | --- | --- | --- |
| Firmware handoff | [Windows #1](https://github.com/cyjin-yl/tb371fc-windows/pull/1) | 2026-12-28 | [`9edb0584fc09`](https://github.com/cyjin-yl/tb371fc-windows/commit/9edb0584fc090722bf02bad95a6c967488c1ce1a) | PR head `e8aba54a` adds a source-built ACPI/SMBIOS profile and an independent EFI probe. The probe checked signed handoff, GOP and runtime variables. UFS coverage ends at link startup and ACPI. There is no UEFI UFS filesystem driver. |
| Windows storage | [Windows #4](https://github.com/cyjin-yl/tb371fc-windows/pull/4) | 2026-12-28 | [`834f388dc846`](https://github.com/cyjin-yl/tb371fc-windows/commit/834f388dc8460f4f9d3b5411ea64ae4d9e081b0a) | Protected SDCC2 ESP and six isolated 4Kn UFS disks. TCG checks covered SD write rejection, LUN 0 writes and LUNs 1–5 write protection. Windows StorUFS binding, installation and cold reboot persistence remain unverified. |

Windows Boot Manager, WinPE, OOBE and a working desktop remain unverified on
`-M tb371fc`. Open device work includes in-guest A650 WDDM, QCA6390 Wi-Fi,
a working guest NIC, audio enumeration and TPM support.

## Issue 1 handoff

[Issue #1](https://github.com/cyjin-yl/tb371fc-index/issues/1) tracks the macOS
login path in QEMU. The [r16 capture](https://github.com/cyjin-yl/tb371fc-index/issues/1#issuecomment-8089180578)
showed the 1024×768 login screen with 8/8 swaps. The next check after the
R16F fixes is to replay draw 32 and subsequent draws without GPU faults,
then capture the menu bar, Dock and blur together in one stable frame.
Password authentication and a persistent Finder/Dock session remain open.

| Area | Merged PR | Date (UTC) | Merge SHA | Coverage and limits |
| --- | --- | --- | --- | --- |
| Tablet first light | [UniXNU #232](https://github.com/cyjin-yl/UniXNU-tb371fc/pull/232) | 2026-12-30 | [`fd73ab9f7288`](https://github.com/cyjin-yl/UniXNU-tb371fc/commit/fd73ab9f7288d74f7b87debef5b5e0534475eba3) | Documentation only. The 2026-12-26 tablet run is **reported, unverified**. The [first-light checklist](https://github.com/cyjin-yl/UniXNU-tb371fc/blob/fd73ab9f7288d74f7b87debef5b5e0534475eba3/docs/ROUTE_A_TB371FC_FIRST_LIGHT.md) still needs SD logs, the `recovery_a` hash and bootloader control block state. |
