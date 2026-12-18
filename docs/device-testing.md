# Testing on the real tablet

## Access

- **Termux relay**: commands run on the tablet as Termux, with root through `su -c`. The relay drops for about 30–60 s after every Android boot, and dies if Android's framework restarts.
- **adb over USB** from the workstation. If the workstation's adb lacks USB permission ("not in plugdev group"), run a separate root adb server on another port:
  ```sh
  sudo env ANDROID_ADB_SERVER_PORT=5038 HOME=/root adb -s <serial> …
  ```
  `adb shell su` is denied by Magisk policy; use the relay for root.
- **USB CDC-ACM root shell** (`ttyGS0`) from the devboot initramfs while a test image runs.

## Rules for flashing

Only `recovery_a` is ever written. Never write or erase `abl`, `xbl`, `tz`, `hyp`, `devcfg`, `modem`, `boot`, `super`, `misc` or `userdata`. Never run `flashing unlock_critical`, and never change the active slot.

Every flash follows the same steps:
1. Resolve `/dev/block/by-name/recovery_a`. Check the device node and that the size is 104857600.
2. Back up the current contents and check the backup's sha256.
3. `dd … conv=fsync` the new image.
4. Read back the image length and compare the sha256.
5. Check that the AVB footer (`AVBf`) at the end is intact.

Keep the stock `recovery_a` backup on the device and in the archive. Restore it only when asked.

## Getting in and out

- **Into the test image:** run `rb-recovery` (a root helper in `/data/local/tmp`) from Android. The boot menu in `recovery_a` then takes over.
- **Force reboot:** Power + Volume Down, held for about 12 s.
- **Fastboot:** Power + Volume Up.
- **Waiting for the device:** use `adb wait-for-device` and `getprop sys.boot_completed`, not fixed sleeps.

## Collecting evidence without the owner

- The devboot `init` copies `/run/*.log` and `dmesg` to the card's `logs/` directory periodically and before every reboot choice. Read them back from Android afterwards.
- Logs from the card contain the bootloader cmdline, and with it the serial number. Keep raw dmesg on the card. Commit only filtered excerpts.

## Safety while testing

- Speakers: low volume and short tones only. Flash LED: lowest current first.
- Warn the owner before display experiments; flashes and black screens are disruptive.
- Never write SoC registers through `/dev/mem`. Never fill the tablet's `/tmp`.
- Stop only the processes you started, by PID.
- Wiping or repartitioning the SD card needs the owner's explicit yes.
