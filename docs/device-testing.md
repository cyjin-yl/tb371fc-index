# Testing on the real tablet

## Access

- **adb over USB** from Android. If your user's adb reports "no permissions" for the device, add a udev rule for the USB ID (the usual Android rule set) rather than running adb as root. If you must use root adb, start it on a separate port so it doesn't fight your user's server: `sudo env ANDROID_ADB_SERVER_PORT=5038 HOME=/root adb …`.
- **Root on Android** (Magisk): `adb shell su -c …` works once the shell user is allowed in Magisk's superuser list. A terminal app with root works too.
- **USB serial root shell** (CDC-ACM, `ttyGS0` on the tablet, `/dev/ttyACM*` on the host) from the devboot initramfs while a test image runs.

## Rules for flashing

Only `recovery_a` is ever written. Never write or erase `abl`, `xbl`, `tz`, `hyp`, `devcfg`, `modem`, `boot`, `super`, `misc` or `userdata`. Never run `flashing unlock_critical`, and never change the active slot. One exception, allowed by the owner on 2026-12-23: clearing a bare `boot-recovery` request in the first 32 bytes of `misc` ([how and why](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/debugging.md#choosing-android-comes-back-to-the-boot-menu)).

Every flash follows the same steps:
1. Resolve `/dev/block/by-name/recovery_a`. Check the device node and that the size is 104857600.
2. Back up the current contents and check the backup's sha256.
3. `dd … conv=fsync` the new image.
4. Read back the image length and compare the sha256.
5. Check that the AVB footer (`AVBf`) at the end is intact.

Keep the stock `recovery_a` backup in two places, on and off the device.

## Getting in and out

- **Into the test image:** `adb reboot recovery` (or `reboot recovery` as root). The boot menu in `recovery_a` then takes over.
- **Force reboot:** Power + Volume Down, held for about 12 s.
- **Fastboot:** Power + Volume Up.
- **Waiting for the device:** use `adb wait-for-device` and `getprop sys.boot_completed`, not fixed sleeps.

## Collecting evidence without someone at the device

- The devboot `init` copies `/run/*.log` and `dmesg` to the card's `logs/` directory periodically and before every reboot choice. Read them back from Android afterwards.
- A hard hang leaves nothing on the card. 7.3 images send the kernel console to a second USB ACM port (`console=ttyGS1`): log the host's `/dev/serial/by-id/*TB371FC*-if02` with timestamps. See tb371fc-mainline `docs/debugging.md`.
- Logs from the card contain the bootloader cmdline, and with it the serial number. Keep raw dmesg on the card. Commit only filtered excerpts.

## Before a run on the tablet

There is one tablet, and every run costs its user a reboot. So:
1. Answer what source, disassembly, the device trees and static checkers can answer.
2. Rehearse the same path on [qemu-tb371fc](https://github.com/cyjin-yl/qemu-tb371fc), including the failure and the way back.
3. Use the tablet for what only hardware shows: cache behaviour, the hypervisor's limits, real timing, power.
4. Test a driver as a module first. A module built from the same tree and signed with the same key loads into the running kernel, so a change takes about a minute and no flash. The steps are in [npu.md](https://github.com/cyjin-yl/tb371fc-mainline/blob/main/docs/npu.md).

Write the log line and `sync` before each risky step. After a hang, the last line names the step.

## Safety while testing

- Speakers: low volume and short tones only. Flash LED: lowest current first.
- Warn whoever is using the tablet before display experiments; flashes and black screens are disruptive.
- Never write SoC registers through `/dev/mem`. Never fill the tablet's `/tmp`.
- Stop only the processes you started, by PID.
- Wiping or repartitioning the SD card destroys whatever Android keeps there (adopted storage, apps moved to the card): move or archive it first.
